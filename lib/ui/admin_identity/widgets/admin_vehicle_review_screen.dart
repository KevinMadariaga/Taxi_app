import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/admin_identity/view_models/admin_identity_view_model.dart';
import 'package:taxi_app/ui/admin_users/widgets/managed_user_tile.dart'
    show StatusTag;
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'admin_identity_review_screen.dart' show PersonData, ReviewPhoto;

/// Revisar un registro de conductor sin fotos ([cardType] `null`) o una
/// tarjeta de propiedad suelta: la tarjeta junto al vehículo y al conductor
/// (RF-33, RF-39 a RF-41).
class AdminVehicleReviewScreen extends StatefulWidget {
  const AdminVehicleReviewScreen({
    super.key,
    required this.driverId,
    this.cardType,
  });

  final String driverId;
  final String? cardType;

  @override
  State<AdminVehicleReviewScreen> createState() =>
      _AdminVehicleReviewScreenState();
}

class _AdminVehicleReviewScreenState extends State<AdminVehicleReviewScreen> {
  late final _vm = AdminVehicleReviewViewModel(
    driverId: widget.driverId,
    cardType: widget.cardType,
    identity: context.read(),
    users: context.read(),
    statuses: context.read(),
  );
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
    super.dispose();
  }

  /// Decidida aquí o por otro administrador: de vuelta a la lista.
  void _closeWhenDone() {
    final outcome = _vm.outcome;
    if (outcome == null || _closed || !mounted) return;
    _closed = true;
    (outcome.ok ? mostrarAvisoExito : mostrarAvisoAdvertencia)(
      context,
      titulo: outcome.title,
      mensaje: outcome.message,
    );
    Navigator.of(context).pop();
  }

  void _toldIfFailed(Result<void>? result) {
    if (!mounted || _vm.outcome != null) return;
    if (result case Error(:final error)) {
      mostrarAvisoAdvertencia(
        context,
        titulo: 'No se aplicó',
        mensaje: '$error',
      );
    }
  }

  Future<void> _approve() async {
    await _vm.approve.execute();
    _toldIfFailed(_vm.approve.result);
  }

  Future<void> _reject() async {
    final rejection = await showDialog<({String reason, RejectedPart? part})>(
      context: context,
      builder: (_) => _ReasonDialog(registration: _vm.isRegistration),
    );
    if (rejection == null || !mounted) return;
    _vm.rejectedPart = rejection.part;
    await _vm.reject.execute(rejection.reason);
    _toldIfFailed(_vm.reject.result);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(
      context,
      titulo: _vm.isRegistration ? 'Revisar registro' : 'Revisar tarjeta',
    ),
    body: ListenableBuilder(listenable: _vm, builder: (context, _) => _body()),
    bottomNavigationBar: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => _footer() ?? const SizedBox.shrink(),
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
    if (_vm.isLoading || _vm.outcome != null) {
      return const Center(child: CircularProgressIndicator());
    }
    final driver = _vm.driver;
    final name = driver?.name ?? 'Conductor';
    final palette = context.palette;
    return ListView(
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
                Row(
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
                          if (_vm.submittedAt case final at?)
                            Text(
                              '${_vm.isRegistration
                                  ? 'Envió su registro'
                                  : _vm.card?.vehicleChanged == true
                                  ? 'Cambió su vehículo'
                                  : 'Envió la tarjeta'} '
                              '${agoText(at, DateTime.now())}',
                              style: TextStyle(
                                fontSize: 14,
                                color: palette.textSecondary,
                              ),
                            ),
                          StatusTag(
                            _vm.isRegistration
                                ? 'Registro de conductor'
                                : 'Tarjeta de propiedad',
                          ),
                          // El registro solo llega aquí con ella validada.
                          if (_vm.isRegistration)
                            const StatusTag('Identidad validada'),
                        ],
                      ),
                    ),
                  ],
                ),
                VehicleCardSection(
                  card: _vm.card,
                  photos: _vm.cardPhotos,
                  vehicle: _vm.vehicle,
                  type: widget.cardType,
                ),
                PersonData(driver),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget? _footer() {
    if (_vm.isLoading || _vm.failed || _vm.outcome != null) return null;
    final busy = _vm.approve.running || _vm.reject.running;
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
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: RejectButton(
                    loading: _vm.reject.running,
                    onPressed: busy ? null : _reject,
                  ),
                ),
                Expanded(
                  child: AppButton(
                    label: 'Aprobar',
                    leading: Icons.check_rounded,
                    loading: _vm.approve.running,
                    onPressed: busy || !_vm.canApprove ? null : _approve,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Rechazar" en peligro secundario (Estándar visual): abre el motivo o va
/// junto a "Aprobar".
class RejectButton extends StatelessWidget {
  const RejectButton({
    super.key,
    required this.onPressed,
    this.loading = false,
  });

  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 54,
    child: OutlinedButton(
      style: dangerOutlinedStyle(context),
      onPressed: loading ? null : onPressed,
      child: loading
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            )
          : const FittedBox(fit: BoxFit.scaleDown, child: Text('Rechazar')),
    ),
  );
}

/// La tarjeta (frente y reverso, ampliables) junto a la placa, el vehículo y
/// su foto (RF-39). Sin [card]: el registro llegó sin tarjeta (1.0.13).
class VehicleCardSection extends StatelessWidget {
  const VehicleCardSection({
    super.key,
    required this.card,
    required this.photos,
    required this.vehicle,
    this.type,
  });

  final VehicleCard? card;
  final Command0<CardPhotoUrls> photos;
  final Vehicle? vehicle;

  /// El de la tarjeta suelta; si no, el de [card] o [vehicle].
  final String? type;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final card = this.card;
    final urls = switch (photos.result) {
      Ok(:final value) => value,
      _ => null,
    };
    final kind = type ?? card?.type ?? vehicle?.type ?? '';
    final isMoto = kind == 'moto';
    final plate =
        ((card?.plate ?? '').isNotEmpty ? card!.plate : vehicle?.plate ?? '')
            .toUpperCase();
    final model = '${vehicle?.model ?? ''} ${vehicle?.color ?? ''}'.trim();
    final vehiclePhoto = vehicle?.photoUrl ?? '';
    TextStyle heading() => TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      color: palette.textPrimary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text('Tarjeta de propiedad', style: heading()),
        if (card?.state == CardState.approved)
          Text(
            'Ya aprobada: la reutilizó al reenviar el registro.',
            style: TextStyle(fontSize: 14, color: palette.textSecondary),
          ),
        if (card?.state == CardState.inReview && card!.vehicleChanged)
          Text(
            'Ya la habías aprobado: cambió la foto o el modelo del vehículo.',
            style: TextStyle(fontSize: 14, color: palette.textSecondary),
          ),
        if (card == null)
          Text(
            'Sin tarjeta de propiedad: la enviará después.',
            style: TextStyle(fontSize: 14, color: palette.textSecondary),
          )
        else if (photos.error)
          LoadError(
            title: 'No se pudieron cargar las fotos de la tarjeta',
            loading: photos.running,
            onRetry: photos.execute,
          )
        else
          Row(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, url) in [
                ('Frente', urls?.front),
                ('Reverso', urls?.back),
              ])
                Expanded(
                  child: ReviewPhoto(
                    url: url,
                    loading: urls == null,
                    label: label,
                    // Tamaño de la licencia de tránsito (85,6 × 54 mm).
                    aspectRatio: 1.585,
                  ),
                ),
            ],
          ),
        SeccionAgrupada(
          titulo: 'Vehículo',
          children: [
            FilaDato(
              icono: isMoto
                  ? Icons.two_wheeler_rounded
                  : Icons.directions_car_outlined,
              etiqueta: isMoto ? 'Moto' : 'Carro',
              valor: model.isEmpty ? 'Sin modelo ni color' : model,
            ),
            FilaDato(
              icono: Icons.pin_outlined,
              etiqueta: 'Placa',
              valor: plate.isEmpty ? 'Sin placa' : plate,
            ),
          ],
        ),
        if (vehiclePhoto.isEmpty)
          Text(
            'Sin foto del vehículo.',
            style: TextStyle(fontSize: 14, color: palette.textSecondary),
          )
        else
          Align(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: ReviewPhoto(
                url: vehiclePhoto,
                label: 'Foto del vehículo',
                aspectRatio: 4 / 3,
              ),
            ),
          ),
      ],
    );
  }
}

String rejectedPartLabel(RejectedPart part) => switch (part) {
  RejectedPart.card => 'La tarjeta o la placa',
  RejectedPart.vehicle => 'El vehículo',
};

/// Qué pasa al rechazar por [part]; en un registro la tarjeta se conserva.
String rejectedPartHint(RejectedPart part, {required bool registration}) =>
    switch (part) {
      RejectedPart.card =>
        'Se borran las fotos de la tarjeta y envía la correcta.',
      RejectedPart.vehicle when registration =>
        'Se borran la foto, el modelo y el color del vehículo y los pone '
            'de nuevo.',
      RejectedPart.vehicle =>
        'Se borran la foto, el modelo y el color de este vehículo y las '
            'fotos de su tarjeta. Los envía de nuevo.',
    };

/// Qué no coincide y "Motivo", obligatorios; Cancelar ·
/// Rechazar (RF-25).
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.registration});

  final bool registration;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();
  bool _missing = false;
  RejectedPart? _part;
  bool _missingPart = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _reason.text.trim();
    final noPart = _part == null;
    if (text.isEmpty || noPart) {
      setState(() {
        _missing = text.isEmpty;
        _missingPart = noPart;
      });
      return;
    }
    Navigator.of(context).pop((reason: text, part: _part));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        widget.registration ? 'Rechazar el registro' : 'Rechazar la tarjeta',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: palette.textPrimary,
        ),
      ),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              ...[
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final part in RejectedPart.values)
                      ChipSeleccion(
                        texto: rejectedPartLabel(part),
                        seleccionado: _part == part,
                        onSeleccionar: () => setState(() {
                          _part = part;
                          _missingPart = false;
                        }),
                      ),
                  ],
                ),
                Text(
                  switch (_part) {
                    null => 'Elige qué no coincide.',
                    final part => rejectedPartHint(
                      part,
                      registration: widget.registration,
                    ),
                  },
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: _missingPart
                        ? Theme.of(context).colorScheme.error
                        : palette.textSecondary,
                  ),
                ),
              ],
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
                autofocus: true,
                minLines: 1,
                maxLines: 4,
                maxLength: 300,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) {
                  if (_missing) setState(() => _missing = false);
                },
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: 'Lo verá el conductor. Ej.: no se lee la placa',
                  errorText: _missing ? 'Escribe el motivo.' : null,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        DialogActions(
          action: 'Rechazar',
          danger: true,
          onCancel: () => Navigator.of(context).pop(),
          onAction: _submit,
        ),
      ],
    );
  }
}
