import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/client_trip/view_models/client_trip_view_model.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

typedef _Step = ({String status, String title, String text, IconData icon});

const List<_Step> _steps = [
  (
    status: SolicitudEstado.buscando,
    title: 'Buscando conductor',
    text: 'Enviamos tu solicitud a los conductores cercanos.',
    icon: Icons.search_rounded,
  ),
  (
    status: SolicitudEstado.asignado,
    title: 'Conductor asignado',
    text: 'Va hacia tu punto de recogida.',
    icon: Icons.person_pin_circle_rounded,
  ),
  (
    status: SolicitudEstado.enEspera,
    title: 'Tu conductor llegó',
    text: 'Te espera en el punto de recogida.',
    icon: Icons.hourglass_top_rounded,
  ),
  (
    status: SolicitudEstado.enCamino,
    title: 'Vas hacia el vehículo',
    text: 'Dile tu código al conductor para empezar el viaje.',
    icon: Icons.directions_walk_rounded,
  ),
  (
    status: SolicitudEstado.enRuta,
    title: 'En ruta al destino',
    text: 'Vas en camino hacia tu destino.',
    icon: Icons.navigation_rounded,
  ),
  (
    status: SolicitudEstado.completado,
    title: 'Completado',
    text: 'Llegaste a tu destino.',
    icon: Icons.flag_rounded,
  ),
];

/// En qué paso va el viaje, en vivo. Si se cancela o termina, la pantalla del
/// viaje ya se encarga de salir.
class TripStatusScreen extends StatelessWidget {
  const TripStatusScreen({super.key, required this.vm});

  final ClientTripViewModel vm;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: appBarNeutra(context, titulo: 'Estado de mi solicitud'),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListenableBuilder(
            listenable: vm,
            builder: (context, _) {
              final current = _steps.indexWhere((s) => s.status == vm.status);
              return ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  20 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                children: [
                  for (final (i, step) in _steps.indexed)
                    _StepTile(
                      step: step,
                      done: i < current,
                      current: i == current,
                      last: i == _steps.length - 1,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.step,
    required this.done,
    required this.current,
    required this.last,
  });

  final _Step step;
  final bool done;
  final bool current;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final active = done || current;
    final border = current
        ? AppColores.primary
        : (done ? palette.successText : palette.grey400);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: current ? AppColores.primary : palette.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: border, width: 2),
                ),
                child: Icon(
                  done ? Icons.check_rounded : step.icon,
                  size: 20,
                  color: current
                      ? AppColores.ink900
                      : (done ? palette.successText : palette.textSecondary),
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2.5,
                    color: done ? palette.successText : palette.grey300,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.title,
                    semanticsLabel: current
                        ? '${step.title}, estado actual'
                        : null,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                      color: active
                          ? palette.textPrimary
                          : palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    step.text,
                    style: TextStyle(
                      fontSize: 14,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
