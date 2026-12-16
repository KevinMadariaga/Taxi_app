import 'package:flutter/material.dart';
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
  });

  final CompletedTripsViewModel vm;
  final Widget child;
  final Widget loading;

  /// Se muestra en vez de [child].
  final Widget? empty;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 700),
      child: vm.failed
          ? _centered(
              LoadError(
                title: 'No se pudo cargar',
                loading: false,
                onRetry: vm.retry,
              ),
            )
          : vm.trips == null
          ? loading
          : empty != null
          ? _centered(empty!)
          : child,
    ),
  );

  static Widget _centered(Widget child) =>
      Center(child: SingleChildScrollView(child: child));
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
