import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/completed_trips_view_model.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'load_error.dart';

/// Cuerpo de las pantallas de viajes completados: carga, error con Reintentar,
/// aviso de que no hay nada o el contenido, centrado en pantallas anchas.
class CompletedTripsBody extends StatelessWidget {
  const CompletedTripsBody({
    super.key,
    required this.vm,
    required this.child,
    this.loading = const Center(child: CircularProgressIndicator()),
    this.empty,
    this.errorHeader,
  });

  final CompletedTripsViewModel vm;
  final Widget child;
  final Widget loading;

  /// Se muestra en vez de [child].
  final Widget? empty;

  /// Encima del error: con qué salir de él, como otro filtro.
  final Widget? errorHeader;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 700),
      child: vm.failed
          ? Column(
              children: [
                ?errorHeader,
                Expanded(
                  child: _centered(
                    LoadError(
                      title: 'No se pudo cargar',
                      loading: false,
                      onRetry: vm.retry,
                    ),
                  ),
                ),
              ],
            )
          : vm.trips == null
          ? loading
          : Column(
              children: [
                if (vm.isPartial) const _PartialNotice(),
                // Con llave: al quitar el aviso, la lista no pierde dónde iba.
                Expanded(
                  key: const ValueKey('viajes'),
                  child: empty != null ? _centered(empty!) : child,
                ),
              ],
            ),
    ),
  );

  static Widget _centered(Widget child) =>
      Center(child: SingleChildScrollView(child: child));
}

class _PartialNotice extends StatelessWidget {
  const _PartialNotice();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.sync_rounded,
          size: 16,
          color: context.palette.textSecondary,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            'Actualizando: pueden faltar viajes',
            style: TextStyle(
              fontSize: 13,
              color: context.palette.textSecondary,
            ),
          ),
        ),
      ],
    ),
  );
}

/// No hay nada que mostrar todavía.
class EmptyTrips extends StatelessWidget {
  const EmptyTrips({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: EncabezadoIcono(icono: icon, titulo: title, descripcion: message),
  );
}
