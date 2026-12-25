import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/managed_user.dart' show ManagedUser;
import 'package:taxi_app/ui/admin_identity/view_models/admin_identity_view_model.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart'
    show StatusTag;
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/visor_foto_pantalla_completa.dart';

import 'admin_vehicle_review_screen.dart';

/// Comparar las capturas con la foto de perfil y decidir; si está bloqueado,
/// desbloquearlo (RF-16 a RF-19, RF-22, RF-24).
class AdminIdentityReviewScreen extends StatefulWidget {
  const AdminIdentityReviewScreen({super.key, required this.driverId});

  final String driverId;

  @override
  State<AdminIdentityReviewScreen> createState() =>
      _AdminIdentityReviewScreenState();
}

class _AdminIdentityReviewScreenState extends State<AdminIdentityReviewScreen> {
  late final _vm = AdminIdentityReviewViewModel(
    driverId: widget.driverId,
    identity: context.read(),
    users: context.read(),
    statuses: context.read(),
  );
  final _reason = TextEditingController();
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_closeWhenDone);
  }

  @override
  void dispose() {
    _vm.removeListener(_closeWhenDone);
    _vm.dispose();
    _reason.dispose();
    super.dispose();
  }

  /// Decidida aquí o por otro administrador: de vuelta a la lista con el
  /// aviso.
  void _closeWhenDone() {
    final outcome = _vm.outcome;
    if (outcome == null || _closed || !mounted) return;
    _closed = true;
    FocusManager.instance.primaryFocus?.unfocus();
    if (outcome.ok) {
      mostrarAvisoExito(
        context,
        titulo: outcome.title,
        mensaje: outcome.message,
      );
    } else {
      mostrarAvisoAdvertencia(
        context,
        titulo: outcome.title,
        mensaje: outcome.message,
      );
    }
    if (_vm.opensRegistration) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AdminVehicleReviewScreen(driverId: widget.driverId),
        ),
      );
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _run(
    Command<void> command,
    Future<void> Function() execute,
  ) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await execute();
    if (!mounted || _vm.outcome != null) return;
    if (command.result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se aplicó',
        mensaje: '$error',
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Revisar identidad'),
    body: ListenableBuilder(listenable: _vm, builder: (context, _) => _body()),
    // Con el teclado abierto se continúa con "Listo".
    bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
        ? null
        : ListenableBuilder(
            listenable: _vm,
            builder: (context, _) =>
                _footer(context) ?? const SizedBox.shrink(),
          ),
  );

  Widget _body() {
    if (_vm.failed) {
      return Align(
        alignment: Alignment.topCenter,
        child: LoadError(
          title: 'No se pudo cargar la revisión',
          loading: false,
          onRetry: _vm.retry,
        ),
      );
    }
    if (_vm.isLoading) return const Center(child: CircularProgressIndicator());
    final review = _vm.review;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18,
              children: [
                _Who(driver: _vm.driver, review: review, status: _vm.status),
                if (review != null) ...[
                  _Photos(review: review, vm: _vm),
                  if (_vm.showsRegistration)
                    Text(
                      'También envió su registro de conductor. Al aprobar la '
                      'identidad se abre para revisar la tarjeta y el '
                      'vehículo.',
                      style: TextStyle(
                        fontSize: 14,
                        color: context.palette.textSecondary,
                      ),
                    ),
                ] else
                  _StateNote(_vm.status, commissionMode: _vm.commissionMode),
                PersonData(_vm.driver),
                _History(
                  attemptsUsed: (review?.status ?? _vm.status).attemptsUsed,
                  decisions: _vm.decisions,
                ),
                if (review != null) _rejectForm(review),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _rejectForm(IdentityReview review) {
    final palette = context.palette;
    final left = review.status.attemptsLeft;
    final hint = switch (_vm.byPhotos) {
      null => 'Elige qué no coincide.',
      true when _vm.blocksDriver =>
        'Es su último intento: quedará bloqueado hasta que hable con soporte.',
      true => 'Gasta 1 intento: le quedarán ${left - 1}.',
      false => 'No gasta intento: corrige y envía de nuevo.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const _Question('¿Algo no coincide?'),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            ChipSeleccion(
              texto: 'Las fotos',
              seleccionado: _vm.byPhotos == true,
              onSeleccionar: () => _vm.chooseByPhotos(true),
            ),
            // Con registro, los datos y el vehículo se deciden después.
            if (!_vm.showsRegistration)
              ChipSeleccion(
                texto: 'Los datos',
                seleccionado: _vm.byPhotos == false,
                onSeleccionar: () => _vm.chooseByPhotos(false),
              ),
          ],
        ),
        Text(
          hint,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: palette.textSecondary),
        ),
        Text(
          'Motivo',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
        TextField(
          controller: _reason,
          minLines: 1,
          maxLines: 4,
          maxLength: 300,
          // "Listo" cierra el teclado en vez de saltar de línea.
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          onChanged: _vm.writeReason,
          decoration: InputDecoration(
            hintText:
                'Lo verá ${_vm.status.accountRole == AccountRole.client ? 'el cliente' : 'el conductor'}. '
                'Ej.: no se ve bien la cara',
          ),
        ),
      ],
    );
  }

  Widget? _footer(BuildContext context) {
    if (_vm.isLoading || _vm.failed) return null;
    final List<Widget> buttons;
    if (_vm.review != null) {
      final busy = _vm.approve.running || _vm.reject.running;
      buttons = [
        Expanded(
          child: RejectButton(
            loading: _vm.reject.running,
            onPressed: _vm.canReject && !busy
                ? () => _run(_vm.reject, _vm.reject.execute)
                : null,
          ),
        ),
        Expanded(
          child: AppButton(
            label: _vm.showsRegistration ? 'Aprobar identidad' : 'Aprobar',
            leading: Icons.check_rounded,
            loading: _vm.approve.running,
            onPressed: busy
                ? null
                : () => _run(_vm.approve, _vm.approve.execute),
          ),
        ),
      ];
    } else if (_vm.isBlocked) {
      buttons = [
        Expanded(
          child: AppButton(
            label: 'Desbloquear',
            leading: Icons.lock_open_rounded,
            loading: _vm.unlock.running,
            onPressed: () => _run(_vm.unlock, _vm.unlock.execute),
          ),
        ),
      ];
    } else {
      return null;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.palette.surface,
        border: Border(top: BorderSide(color: context.palette.borderSubtle)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Row(spacing: 10, children: buttons),
          ),
        ),
      ),
    );
  }
}

class _Question extends StatelessWidget {
  const _Question(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w800,
      color: context.palette.textPrimary,
    ),
  );
}

class _Who extends StatelessWidget {
  const _Who({
    required this.driver,
    required this.review,
    required this.status,
  });

  final ManagedUser? driver;
  final IdentityReview? review;
  final DriverStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final name = driver?.name ?? 'Conductor';
    final at = review?.submittedAt;
    return Row(
      spacing: 14,
      children: [
        PartyAvatar(
          name: name,
          photoUrl: driver?.profile.photoUrl ?? '',
          radius: 32,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              if (at != null)
                Text(
                  'Envió sus fotos ${agoText(at, DateTime.now())}',
                  style: TextStyle(fontSize: 14, color: palette.textSecondary),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  // El rol actual de la cuenta, en vivo (RF-15).
                  StatusTag(roleLabel(status.accountRole)),
                  _stateTag(
                    review != null ? IdentityState.inReview : status.identity,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static Widget _stateTag(IdentityState state) => switch (state) {
    IdentityState.inReview => const StatusTag('En revisión'),
    IdentityState.blocked => const StatusTag('Bloqueado'),
    IdentityState.rejected => const StatusTag('Rechazada'),
    IdentityState.verified => const StatusTag('Validada'),
    IdentityState.unverified => const StatusTag('Sin validar'),
  };
}

/// La foto propuesta junto a la aprobada antes (RF-17) y las 3 capturas.
class _Photos extends StatelessWidget {
  const _Photos({required this.review, required this.vm});

  final IdentityReview review;
  final AdminIdentityReviewViewModel vm;

  @override
  Widget build(BuildContext context) {
    final previous = review.status.approvedPhotoUrl;
    final urls = vm.captureUrls;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const _Question('¿Es la misma persona?'),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: ReviewPhoto(
                url: vm.proposedPhotoUrl,
                loading: vm.photos.result == null,
                label: 'Foto propuesta',
              ),
            ),
            if (previous != null)
              Expanded(
                child: ReviewPhoto(url: previous, label: 'Aprobada antes'),
              )
            else
              const Spacer(),
          ],
        ),
        if (previous == null)
          Text(
            'Es su primera validación: no tiene una foto aprobada antes.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: context.palette.textSecondary,
            ),
          ),
        Text(
          'Fotos tomadas con la app',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: context.palette.textPrimary,
          ),
        ),
        if (vm.photos.error)
          LoadError(
            title: 'No se pudieron cargar las fotos',
            loading: vm.photos.running,
            onRetry: vm.photos.execute,
          )
        else
          Row(
            spacing: 8,
            children: [
              for (
                var i = 0;
                i < (review.submission?.capturePaths.length ?? 0);
                i++
              )
                Expanded(
                  child: ReviewPhoto(
                    url: urls == null || i >= urls.length ? null : urls[i],
                    loading: urls == null,
                    label: '${i + 1}',
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class ReviewPhoto extends StatefulWidget {
  const ReviewPhoto({
    super.key,
    required this.url,
    required this.label,
    this.loading = false,
    this.aspectRatio = 3 / 4,
  });

  final String? url;
  final String label;
  final bool loading;

  /// 3:4 para caras; la tarjeta de propiedad es apaisada.
  final double aspectRatio;

  @override
  State<ReviewPhoto> createState() => _ReviewPhotoState();
}

class _ReviewPhotoState extends State<ReviewPhoto> {
  /// Otra clave vuelve a pedir la imagen: la que falló ya salió del caché.
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final url = widget.url;
    final loading = widget.loading;
    final label = widget.label;
    Widget placeholder(Widget child) => ColoredBox(
      color: palette.surface,
      child: Center(child: child),
    );
    return Column(
      spacing: 6,
      children: [
        AspectRatio(
          aspectRatio: widget.aspectRatio,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: url == null
                ? placeholder(
                    loading
                        ? const CircularProgressIndicator()
                        : Icon(
                            Icons.no_photography_outlined,
                            color: palette.textSecondary,
                          ),
                  )
                : Semantics(
                    button: true,
                    label: 'Ampliar: $label',
                    child: InkWell(
                      onTap: () => mostrarFotoPantallaCompleta(context, url),
                      // Las capturas son de 1280 px: se decodifican al
                      // tamaño del recuadro, no completas.
                      child: LayoutBuilder(
                        builder: (context, box) => Image.network(
                          url,
                          key: ValueKey(_attempt),
                          fit: BoxFit.cover,
                          cacheWidth:
                              (box.maxWidth *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                          loadingBuilder: (_, child, progress) =>
                              progress == null
                              ? child
                              : placeholder(const CircularProgressIndicator()),
                          errorBuilder: (_, _, _) => Semantics(
                            button: true,
                            label: 'Reintentar: $label',
                            excludeSemantics: true,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() => _attempt++),
                              child: placeholder(
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    spacing: 4,
                                    children: [
                                      Icon(
                                        Icons.refresh_rounded,
                                        color: palette.textSecondary,
                                      ),
                                      Text(
                                        'Reintentar',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Sin envío en revisión: en qué va.
class _StateNote extends StatelessWidget {
  const _StateNote(this.status, {required this.commissionMode});

  final DriverStatus status;
  final bool commissionMode;

  @override
  Widget build(BuildContext context) => EncabezadoIcono(
    icono: status.identity == IdentityState.blocked
        ? Icons.lock_outline_rounded
        : Icons.verified_user_outlined,
    titulo: switch (status.identity) {
      IdentityState.blocked => 'Usó sus ${DriverStatus.maxAttempts} intentos',
      IdentityState.verified => 'Identidad validada',
      IdentityState.rejected => 'Esperando fotos nuevas',
      _ => 'Sin fotos por revisar',
    },
    descripcion: switch (status.identity) {
      IdentityState.blocked =>
        'Si ya habló con soporte, desbloquéalo para que envíe fotos nuevas '
            'con ${DriverStatus.maxAttempts} intentos. Desbloquear no lo '
            'aprueba.',
      IdentityState.verified when status.accountRole == AccountRole.client =>
        'Ya puede pedir viajes.',
      IdentityState.verified =>
        commissionMode
            ? 'Ya puede recibir solicitudes.'
            : 'Ya puede aceptar solicitudes.',
      IdentityState.rejected =>
        'Se le rechazó el último envío. Aparece aquí cuando envíe de nuevo.',
      _ => 'Todavía no ha enviado sus fotos.',
    },
  );
}

/// Nombre y celular. El vehículo solo se muestra con un registro en
/// revisión (RF-14), en [VehicleCardSection].
class PersonData extends StatelessWidget {
  const PersonData(this.driver, {super.key});

  final ManagedUser? driver;

  @override
  Widget build(BuildContext context) {
    final phone = driver?.profile.phone ?? '';
    return SeccionAgrupada(
      titulo: 'Datos',
      children: [
        FilaDato(
          icono: Icons.person_outline_rounded,
          etiqueta: 'Nombre',
          valor: driver?.name ?? 'Sin datos',
        ),
        FilaDato(
          icono: Icons.phone_outlined,
          etiqueta: 'Celular',
          valor: phone.isEmpty ? 'Sin celular' : phone,
        ),
      ],
    );
  }
}

/// Intentos usados y lo que se decidió antes, con su motivo (RF-16).
class _History extends StatelessWidget {
  const _History({required this.attemptsUsed, required this.decisions});

  final int attemptsUsed;
  final List<IdentityDecision> decisions;

  @override
  Widget build(BuildContext context) => SeccionAgrupada(
    titulo: 'Intentos y motivos anteriores',
    children: [
      FilaDato(
        icono: Icons.replay_rounded,
        etiqueta: 'Rechazos por las fotos',
        valor: '$attemptsUsed de ${DriverStatus.maxAttempts}',
      ),
      if (decisions.isEmpty)
        const FilaDato(
          icono: Icons.history_rounded,
          etiqueta: 'Decisiones anteriores',
          valor: 'Ninguna',
        ),
      for (final decision in decisions)
        FilaDato(
          icono: switch (decision.type) {
            IdentityDecisionType.approved => Icons.check_circle_outline,
            IdentityDecisionType.unlocked => Icons.lock_open_rounded,
            _ => Icons.block_outlined,
          },
          etiqueta: [
            switch (decision.type) {
              IdentityDecisionType.approved => 'Aprobada',
              IdentityDecisionType.rejectedPhotos => 'Rechazada por las fotos',
              IdentityDecisionType.rejectedData =>
                'Rechazada por datos, vehículo o placa',
              IdentityDecisionType.unlocked => 'Desbloqueado',
            },
            if (decision.at case final at?) dateText(at),
          ].join(' · '),
          valor: (decision.reason ?? '').trim().isEmpty
              ? '—'
              : decision.reason!.trim(),
        ),
    ],
  );
}
