import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/ui/admin_identity/view_models/admin_identity_view_model.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'admin_identity_review_screen.dart';

/// Conductores que enviaron sus fotos, del que más lleva esperando al que
/// menos (RF-15).
class AdminIdentityListView extends StatefulWidget {
  const AdminIdentityListView({super.key});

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
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Validar identidad'),
    body: ListenableBuilder(listenable: _vm, builder: (context, _) => _body()),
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
    final reviews = _vm.reviews;
    if (reviews.isEmpty) {
      return const Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.all(24),
          child: EncabezadoIcono(
            icono: Icons.verified_user_outlined,
            titulo: 'Nadie por validar',
            descripcion:
                'Aquí aparecen los conductores que envían sus fotos para '
                'validar su identidad.',
          ),
        ),
      );
    }
    final now = DateTime.now();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SeccionAgrupada(
              titulo: '${reviews.length} por revisar',
              children: [
                for (final review in reviews)
                  FilaOpcion(
                    icono: Icons.badge_outlined,
                    titulo: _vm.driverOf(review.driverId)?.name ?? 'Conductor',
                    subtitulo: _subtitle(review, now),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AdminIdentityReviewScreen(
                          driverId: review.driverId,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// "Intento 2 de 3 · envió sus fotos hace 2 h".
  static String _subtitle(IdentityReview review, DateTime now) => [
    'Intento ${review.status.attemptsUsed + 1} de ${DriverStatus.maxAttempts}',
    if (review.submission.submittedAt case final at?)
      'envió sus fotos ${agoText(at, now)}',
  ].join(' · ');
}
