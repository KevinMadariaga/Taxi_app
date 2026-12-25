import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/ui/admin_identity/view_models/admin_identity_view_model.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/ui/core/widgets/paged_list.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'admin_identity_review_screen.dart';
import 'admin_vehicle_review_screen.dart';

/// "Por validar": conductores (fotos, registro y tarjeta) y clientes (fotos),
/// del que más lleva esperando al que menos (RF-17). Al aprobarlos salen de
/// aquí.
class AdminIdentityListView extends StatefulWidget {
  const AdminIdentityListView({super.key, this.showClients = false});

  /// Abre en la pestaña Clientes.
  final bool showClients;

  @override
  State<AdminIdentityListView> createState() => _AdminIdentityListViewState();
}

class _AdminIdentityListViewState extends State<AdminIdentityListView> {
  late final _vm = AdminIdentityListViewModel(
    identity: context.read(),
    users: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    initialIndex: widget.showClients ? 1 : 0,
    child: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => Scaffold(
        backgroundColor: context.palette.background,
        appBar: appBarNeutra(
          context,
          titulo: 'Por validar',
          bottom: tabBarNeutra(
            context,
            tabs: [
              for (final (name, filter) in const [
                ('Conductores', ReviewFilter.drivers),
                ('Clientes', ReviewFilter.clients),
              ])
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('$name ${_vm.countOf(filter)}'),
                  ),
                ),
            ],
          ),
        ),
        body: _body(),
      ),
    ),
  );

  void _open(IdentityReview review) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => review.submission != null
          ? AdminIdentityReviewScreen(driverId: review.driverId)
          : AdminVehicleReviewScreen(
              driverId: review.driverId,
              cardType: review.isCard ? review.card!.type : null,
            ),
    ),
  );

  Widget _body() {
    if (_vm.failed) {
      return Align(
        alignment: Alignment.topCenter,
        child: LoadError(
          title: 'No se pudieron cargar las revisiones',
          loading: false,
          onRetry: _vm.retry,
        ),
      );
    }
    if (_vm.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return TabBarView(
      children: [_list(ReviewFilter.drivers), _list(ReviewFilter.clients)],
    );
  }

  Widget _list(ReviewFilter filter) {
    final drivers = filter == ReviewFilter.drivers;
    final reviews = _vm.reviewsOf(filter);
    final now = DateTime.now();
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          children: [
            if (drivers && _vm.countOf(filter) > 0)
              Wrap(
                spacing: 8,
                children: [
                  for (final (step, label) in [
                    (null, 'Todos'),
                    for (final step in ValidationStep.values)
                      (step, _stepText(step)),
                  ])
                    ChipSeleccion(
                      texto: label,
                      seleccionado: _vm.step == step,
                      onSeleccionar: () => _vm.setStep(step),
                    ),
                ],
              ),
            if (reviews.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: EncabezadoIcono(
                  icono: Icons.verified_user_outlined,
                  titulo: 'Nada por validar',
                  descripcion: drivers
                      ? 'Aquí aparecen los conductores que envían sus fotos, '
                            'su registro o su tarjeta de propiedad.'
                      : 'Aquí aparecen los clientes que envían sus fotos.',
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 12),
                child: Text(
                  'Primero el que más lleva esperando. Al aprobar '
                  '${drivers ? 'los tres pasos' : 'sus fotos'} sale de aquí.',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: context.palette.textSecondary,
                  ),
                ),
              ),
              PagedList(
                count: reviews.length,
                filter: _vm.step,
                builder: (context, i) {
                  final review = reviews[i];
                  return ManagedUserTile(
                    name: _vm.nameOf(review.driverId),
                    photoUrl:
                        _vm.driverOf(review.driverId)?.profile.photoUrl ?? '',
                    detail: drivers
                        ? _driverDetail(review, now)
                        : _clientDetail(review, now),
                    tag: drivers ? _stepTag(review.step) : _attemptTag(review),
                    onTap: () => _open(review),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _stepText(ValidationStep step) => switch (step) {
    ValidationStep.identity => 'Identidad',
    ValidationStep.registration => 'Registro',
    ValidationStep.card => 'Tarjeta',
  };

  static Widget _stepTag(ValidationStep step) => StatusTag(
    '${step.index + 1} de ${ValidationStep.values.length} · ${_stepText(step)}',
    color: AppColores.primary,
  );

  static Widget _attemptTag(IdentityReview review) {
    final attempt = review.status.attemptsUsed + 1;
    return StatusTag(
      'Intento $attempt de ${DriverStatus.maxAttempts}',
      color: attempt > 1 ? AppColores.primary : null,
    );
  }

  static String? _ago(IdentityReview review, DateTime now) =>
      switch (review.submittedAt) {
        final at? => agoText(at, now),
        null => null,
      };

  /// "Moto · hace 3 h"; con un rechazo antes, también el intento.
  String _driverDetail(IdentityReview review, DateTime now) {
    final vehicle = _vm.vehicleText(review);
    final attempts = review.status.attemptsUsed;
    return [
      if (vehicle.isNotEmpty) vehicle,
      ?_ago(review, now),
      if (review.step == ValidationStep.identity && attempts > 0)
        'intento ${attempts + 1} de ${DriverStatus.maxAttempts}',
    ].join(' · ');
  }

  /// "Envió sus fotos hace 3 h"; también si quiere conducir.
  static String _clientDetail(IdentityReview review, DateTime now) => [
    ['Envió sus fotos', ?_ago(review, now)].join(' '),
    if (review.card != null) 'también su registro de conductor',
  ].join(' · ');
}
