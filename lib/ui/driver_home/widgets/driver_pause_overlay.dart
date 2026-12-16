import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';
import 'package:taxi_app/ui/driver_home/view_models/driver_pause_view_model.dart';

/// Aviso que no se puede cerrar mientras el conductor está en pausa, por
/// cancelaciones o de un administrador: tapa el inicio y bloquea los toques. Sin pausa no pinta nada
/// ni los intercepta. Se quita solo al llegar a 0.
class DriverPauseOverlay extends StatefulWidget {
  const DriverPauseOverlay({super.key});

  @override
  State<DriverPauseOverlay> createState() => _DriverPauseOverlayState();
}

class _DriverPauseOverlayState extends State<DriverPauseOverlay> {
  late final DriverPauseViewModel _vm;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _vm = DriverPauseViewModel(pauses: context.read(), auth: context.read());
    _lifecycle = AppLifecycleListener(onResume: _vm.refresh);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) {
      if (!_vm.isPaused) return const SizedBox.shrink();
      final palette = context.palette;
      return Stack(
        children: [
          const ModalBarrier(dismissible: false, color: Colors.black54),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Material(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(24),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: palette.errorText.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.timer_outlined,
                            color: palette.errorText,
                            size: 28,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _vm.isByAdmin
                              ? 'Estás en pausa'
                              : 'Pausa por cancelaciones',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Podrás recibir solicitudes en',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _vm.remainingText,
                            semanticsLabel: _vm.remaining.inHours > 0
                                ? _vm.remainingText
                                : '${_vm.remaining.inMinutes} minutos restantes',
                            style: TextStyle(
                              fontSize: 44,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${_vm.isByAdmin ? 'Un administrador pausó tu servicio.' : 'Cancelaste más de ${DriverPause.maxCancellations} viajes en 24 horas.'} '
                          'Mientras dure la pausa no te llegarán solicitudes '
                          'nuevas; al terminar vuelves a recibirlas '
                          'automáticamente.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.4,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
