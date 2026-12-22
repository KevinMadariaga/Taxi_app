import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/ui/core/widgets/trip_details_sheet.dart';
import 'package:taxi_app/ui/trip_summary/view_models/trip_summary_view_model.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

import 'app_feedback_sheet.dart';
import 'star_rating.dart';
import 'trip_summary_header.dart';

/// Fin del viaje: cuánto se paga y la calificación, para el cliente y para el
/// conductor.
class TripSummaryScreen extends StatefulWidget {
  const TripSummaryScreen({
    super.key,
    required this.tripId,
    required this.asDriver,
    this.pending = false,
  });

  final String tripId;
  final bool asDriver;

  /// Viene de "No olvides calificar", no del viaje que acaba de terminar.
  final bool pending;

  @override
  State<TripSummaryScreen> createState() => _TripSummaryScreenState();
}

class _TripSummaryScreenState extends State<TripSummaryScreen> {
  late final _vm = TripSummaryViewModel(
    tripId: widget.tripId,
    asDriver: widget.asDriver,
    pending: widget.pending,
    trips: context.read(),
    alerts: context.read(),
    feedback: context.read(),
    auth: context.read(),
    wallet: context.read(),
  );

  /// Desde que se toca el botón hasta salir: un segundo toque repetía el
  /// guardado y la salida.
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _vm.start();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_leaving) return;
    FocusScope.of(context).unfocus();
    if (!_vm.validate()) return;
    _leaving = true;

    await _vm.submit.execute();
    if (!mounted) return;
    if (_vm.submit.error) {
      final retry = await _askRetry();
      if (!mounted) return;
      _leaving = false;
      return retry ? _finish() : _goHome();
    }

    final ask = await _vm.shouldAskFeedback();
    if (!mounted) return;
    if (ask) await showAppFeedbackSheet(context, _vm.sendFeedback);
    if (mounted) _goHome(rated: true);
  }

  Future<bool> _askRetry() async =>
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text(
            'No se guardó tu calificación',
            textAlign: TextAlign.center,
          ),
          content: Text(
            'Revisa tu conexión e inténtalo de nuevo. Si sales, te la '
            'pediremos después.',
            textAlign: TextAlign.center,
          ),
          actions: [
            DialogActions(
              action: 'Reintentar',
              cancel: 'Ir al inicio',
              onAction: () => Navigator.of(ctx).pop(true),
              onCancel: () => Navigator.of(ctx).pop(false),
            ),
          ],
        ),
      ) ??
      false;

  /// Sin calificar y abierto desde el inicio, se vuelve a ese mismo: uno nuevo
  /// pediría otra vez la calificación y no habría cómo salir.
  void _goHome({bool rated = false}) {
    final navigator = Navigator.of(context);
    if (!rated && navigator.canPop()) return navigator.pop();
    navigator.pushNamedAndRemoveUntil(
      widget.asDriver ? RutasApp.conductorInicio : RutasApp.clienteInicio,
      (_) => false,
    );
  }

  void _openDetails() => showTripDetailsSheet(
    context,
    listenable: _vm,
    builder: (_) =>
        TripDetailsSheet(trip: _vm.trip, forDriver: widget.asDriver),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) {
      final palette = context.palette;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final loaded = _vm.trip != null;
      return AnnotatedRegion<SystemUiOverlayStyle>(
        // Con el panel negro arriba la hora va siempre en claro.
        value:
            (loaded || isDark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .copyWith(statusBarColor: Colors.transparent),
        // "Atrás" no se salta la calificación.
        child: PopScope(
          canPop: !loaded || _vm.alreadyRated,
          child: Scaffold(
            backgroundColor: palette.background,
            body: loaded
                ? _buildSummary(context)
                : Center(
                    child: _vm.loadFailed
                        ? const _LoadFailed()
                        : const CircularProgressIndicator(),
                  ),
            bottomNavigationBar: _buildBottomBar(context),
          ),
        ),
      );
    },
  );

  Widget _buildSummary(BuildContext context) {
    final palette = context.palette;
    final name = _vm.otherParty.name;
    return Column(
      children: [
        // Fija: al desplazar, la hora sigue sobre negro.
        Container(
          height: MediaQuery.viewPaddingOf(context).top,
          color: AppColores.ink900,
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              children: [
                TripSummaryHeader(trip: _vm.trip!, asDriver: widget.asDriver),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          name.isNotEmpty
                              ? name
                              : (widget.asDriver ? 'Cliente' : 'Conductor'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        if (_vm.commission case final commission?) ...[
                          const SizedBox(height: 12),
                          _CommissionNote(movement: commission),
                        ],
                        if (!_vm.alreadyRated) ..._buildRating(context),
                        const SizedBox(height: 20),
                        _DetailsButton(onTap: _openDetails),
                      ],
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

  List<Widget> _buildRating(BuildContext context) {
    final palette = context.palette;
    return [
      const SizedBox(height: 4),
      Text(
        widget.asDriver ? '¿Cómo fue el pasajero?' : '¿Cómo estuvo tu viaje?',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary,
        ),
      ),
      const SizedBox(height: 12),
      Center(
        child: StarRating(stars: _vm.stars, onChanged: _vm.setStars),
      ),
      if (_vm.needsComment) ...[
        const SizedBox(height: 16),
        Text(
          '¿Qué pasó?',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          initialValue: _vm.comment,
          onChanged: _vm.setComment,
          minLines: 2,
          maxLines: 8,
          maxLength: 240,
          // Que quepa también el contador.
          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 60),
          // "Listo" cierra el teclado en vez de saltar de línea.
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: 'Cuéntanos qué pasó',
            errorText: _vm.commentMissing
                ? 'Escribe qué pasó para enviar la calificación'
                : null,
          ),
        ),
      ],
    ];
  }

  Widget? _buildBottomBar(BuildContext context) {
    final List<Widget> buttons;
    if (_vm.trip != null) {
      // Con el teclado abierto se continúa con "Listo".
      if (MediaQuery.viewInsetsOf(context).bottom > 0) return null;
      buttons = [
        AppButton(
          label: _vm.alreadyRated ? 'Volver al inicio' : 'Enviar calificación',
          loading: _vm.submit.running,
          onPressed: _vm.canSubmit ? _finish : null,
        ),
      ];
    } else if (_vm.loadFailed) {
      buttons = [
        AppButton(label: 'Reintentar', onPressed: _vm.load),
        const SizedBox(height: 10),
        AppButton(label: 'Ir al inicio', secondary: true, onPressed: _goHome),
      ];
    } else {
      return null;
    }
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.borderSubtle)),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(mainAxisSize: MainAxisSize.min, children: buttons),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: const EncabezadoIcono(
        icono: Icons.warning_amber_rounded,
        titulo: 'No pudimos cargar el resumen',
        descripcion:
            'El viaje terminó bien. Revisa tu conexión e inténtalo de nuevo; '
            'puedes calificarlo después.',
      ),
    ),
  );
}

/// Comisión que se descontó del saldo por este viaje (RF-15).
class _CommissionNote extends StatelessWidget {
  const _CommissionNote({required this.movement});

  final WalletMovement movement;

  String get _text {
    final m = movement;
    final after = m.balanceAfter;
    final balance = after == null ? '' : ' Saldo: ${pesos(after)}';
    if (m.type == WalletMovementType.firstTrip) {
      return 'Primera carrera: sin comisión.$balance';
    }
    final fare = m.tripFare == null ? '' : ' de ${pesos(m.tripFare!)}';
    final absorbed = m.absorbedByRide > 0
        ? ' (Ride asumió ${pesos(m.absorbedByRide)})'
        : '';
    return 'Comisión ${m.percentage ?? DriverStatus.commissionPercent} %'
        '$fare: ${pesos(-m.amount)}$absorbed.$balance';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Row(
        spacing: 10,
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            color: AppColores.primary,
          ),
          Expanded(
            child: Text(
              _text,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailsButton extends StatelessWidget {
  const _DetailsButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.list_rounded, color: palette.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Ver detalles del viaje',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
