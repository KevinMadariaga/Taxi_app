import 'dart:async';

import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/screens/usuario_conductor/presentacion/viewmodels/historial_conductor_viewmodel.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/historial/historial_widgets.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'historial_detalle_conductor.dart';

class HistorialConductor extends StatefulWidget {
  const HistorialConductor({super.key});

  @override
  HistorialConductorState createState() => HistorialConductorState();
}

class HistorialConductorState extends State<HistorialConductor> {
  final _vm = HistorialConductorViewModel();

  // Una sola consulta por pantalla: con `_vm.cargarHistorial()` dentro de
  // `build()`, cada cambio de filtro (`setState`) volvía a leer Firestore.
  late final Future<List<Map<String, dynamic>>> _historial = _vm
      .cargarHistorial();
  FiltroHistorial _filtro = FiltroHistorial.hoy;

  double? _lastSyncedAverageRating;
  int? _lastSyncedRatingsCount;
  bool _isSyncingConductorRating = false;

  void _scheduleConductorRatingSync({
    required double averageRating,
    required int ratingsCount,
  }) {
    final uid = _vm.conductorId;
    if (uid.isEmpty) return;
    if (_isSyncingConductorRating) return;

    final avgRounded = double.parse(averageRating.toStringAsFixed(2));
    if (_lastSyncedAverageRating == avgRounded &&
        _lastSyncedRatingsCount == ratingsCount) {
      return;
    }

    _isSyncingConductorRating = true;
    unawaited(
      _vm
          .sincronizarCalificacion(
            uid: uid,
            averageRating: avgRounded,
            ratingsCount: ratingsCount,
          )
          .then((_) {
            _lastSyncedAverageRating = avgRounded;
            _lastSyncedRatingsCount = ratingsCount;
          })
          .catchError((_) {})
          .whenComplete(() => _isSyncingConductorRating = false),
    );
  }

  void _mostrarDetalle(BuildContext context, Map<String, dynamic> data) async {
    final destinoRaw = data['destino'] ?? 'Destino no disponible';
    final destino = await _vm.obtenerDireccion(destinoRaw);
    if (!context.mounted) return;

    String cliente = 'Cliente';
    final clienteObj = data['cliente'];
    if (clienteObj is Map) {
      cliente = (clienteObj['name'] ?? clienteObj['nombre'] ?? cliente)
          .toString();
    }

    showDialog(
      context: context,
      builder: (_) => DetalleViajeDialog(
        destino: destino,
        persona: cliente,
        tituloPersona: 'Cliente',
        calificacion: _vm.extraerCalificacion(data).clamp(0, 5).toDouble(),
        valor: formatPesos(_vm.extraerValorServicio(data)),
        metodoPago: (data['metodoPago'] ?? data['metodo_pago'] ?? 'efectivo')
            .toString(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conductorId = _vm.conductorId;

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: appBarNeutra(context, titulo: 'Historial de viajes'),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.analytics_rounded, color: AppColores.primary),
        label: const Text(
          'Ver ganancias',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: controlColors(context).primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: controlColors(context).primaryBorder,
            width: 2,
          ),
        ),
        elevation: 2,
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  HistorialDetalleConductor(conductorId: conductorId),
            ),
          );
        },
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _historial,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: Column(
                  children: [
                    const _ResumenConductorSkeleton(),
                    Expanded(
                      child: ListView.builder(
                        padding: EdgeInsets.fromLTRB(
                          12,
                          4,
                          12,
                          MediaQuery.of(context).padding.bottom + 90,
                        ),
                        itemCount: 6,
                        itemBuilder: (context, index) =>
                            const _HistorialViajeCardSkeleton(),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          if (snapshot.hasError) {
            return HistorialEstadoMensaje(
              icon: Icons.error_outline_rounded,
              titulo: 'Ocurrió un error',
              subtitulo: '${snapshot.error}',
            );
          }

          final viajes = snapshot.data ?? [];
          // La calificación sincronizada al perfil público del conductor es
          // SIEMPRE sobre el historial completo, sin importar el filtro de
          // fecha que se esté mostrando en pantalla — filtrar por "Hoy" no
          // debe reemplazar el promedio real por el de un solo día.
          final resumenSync = _vm.resumenDe(viajes);

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _scheduleConductorRatingSync(
              averageRating: resumenSync.promedio,
              ratingsCount: resumenSync.ratedCount,
            );
          });

          if (viajes.isEmpty) {
            return const HistorialEstadoMensaje(
              icon: Icons.history_rounded,
              titulo: 'Sin viajes registrados',
              subtitulo: 'Tus viajes completados aparecerán aquí.',
            );
          }

          final viajesFiltrados = _vm.filtrarPorRango(viajes, _filtro);
          final resumen = _vm.resumenDe(viajesFiltrados);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Column(
                children: [
                  _FiltroHistorialChips(
                    filtro: _filtro,
                    onChanged: (nuevo) => setState(() => _filtro = nuevo),
                  ),
                  _ResumenConductor(
                    totalViajes: viajesFiltrados.length,
                    promedio: resumen.promedio,
                    totalGanado: resumen.totalGanado,
                  ),
                  Expanded(
                    child: viajesFiltrados.isEmpty
                        ? HistorialEstadoMensaje(
                            icon: Icons.event_busy_rounded,
                            titulo: 'Sin viajes en este rango',
                            subtitulo:
                                'No hay viajes completados en "${_filtro.label}". '
                                'Prueba con otro filtro.',
                          )
                        : ListView.builder(
                            padding: EdgeInsets.fromLTRB(
                              12,
                              4,
                              12,
                              MediaQuery.of(context).padding.bottom + 90,
                            ),
                            itemCount: viajesFiltrados.length,
                            itemBuilder: (context, index) {
                              final data = viajesFiltrados[index];
                              final destinoField = data['destino'];
                              return HistorialViajeCard(
                                destinoFuture: _vm.obtenerDireccion(
                                  destinoField,
                                ),
                                destinoFallback: _fallbackDestino(destinoField),
                                fecha: _vm.formatarHoraFin(data),
                                valor: formatPesos(
                                  _vm.extraerValorServicio(data),
                                ),
                                calificacion: _vm
                                    .extraerCalificacion(data)
                                    .clamp(0, 5)
                                    .toDouble(),
                                onTap: () => _mostrarDetalle(context, data),
                                isMoto:
                                    (data['tipoVehiculo'] ?? '')
                                        .toString()
                                        .toLowerCase() ==
                                    'moto',
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Fila de chips para filtrar el historial por fecha — "Hoy" por defecto,
/// para no mezclar la lista completa de viajes con las ganancias (pantalla
/// separada, FAB "Ver ganancias").
class _FiltroHistorialChips extends StatelessWidget {
  const _FiltroHistorialChips({required this.filtro, required this.onChanged});

  final FiltroHistorial filtro;
  final ValueChanged<FiltroHistorial> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final opcion in FiltroHistorial.values) ...[
              ChoiceChip(
                label: Text(opcion.label),
                selected: filtro == opcion,
                onSelected: (_) => onChanged(opcion),
                showCheckmark: false,
                selectedColor: controlColors(context).primary,
                backgroundColor: context.palette.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: filtro == opcion
                      ? Colors.white
                      : context.palette.textPrimary,
                ),
                side: BorderSide(
                  color: filtro == opcion
                      ? controlColors(context).primaryBorder
                      : controlColors(context).border,
                ),
              ),
              if (opcion != FiltroHistorial.values.last)
                const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }
}

String _fallbackDestino(dynamic field) {
  if (field is Map) {
    return (field['title']?.toString() ??
            field['address']?.toString() ??
            'Destino')
        .toString();
  }
  return field?.toString() ?? 'Destino';
}

/// Placeholder del mismo alto/estructura aproximados que [HistorialViajeCard],
/// usado mientras el historial está cargando en vez de bloquear con un
/// spinner centrado.
class _HistorialViajeCardSkeleton extends StatelessWidget {
  const _HistorialViajeCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.palette.borderSubtle),
      ),
      color: context.palette.surface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: context.palette.grey200,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 15,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: context.palette.grey200,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 12,
                    width: 120,
                    decoration: BoxDecoration(
                      color: context.palette.grey200,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  height: 15,
                  width: 48,
                  decoration: BoxDecoration(
                    color: context.palette.grey200,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 20,
                  width: 40,
                  decoration: BoxDecoration(
                    color: context.palette.grey200,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Placeholder del resumen del conductor mientras el historial carga.
class _ResumenConductorSkeleton extends StatelessWidget {
  const _ResumenConductorSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.palette.borderSubtle),
      ),
      child: const Row(
        children: [
          Expanded(child: _ResumenItemSkeleton()),
          _SeparadorVertical(),
          Expanded(child: _ResumenItemSkeleton()),
          _SeparadorVertical(),
          Expanded(child: _ResumenItemSkeleton()),
        ],
      ),
    );
  }
}

class _ResumenItemSkeleton extends StatelessWidget {
  const _ResumenItemSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: context.palette.grey200,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 16,
          width: 36,
          decoration: BoxDecoration(
            color: context.palette.grey200,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 11,
          width: 44,
          decoration: BoxDecoration(
            color: context.palette.grey200,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ],
    );
  }
}

class _ResumenConductor extends StatelessWidget {
  const _ResumenConductor({
    required this.totalViajes,
    required this.promedio,
    required this.totalGanado,
  });

  final int totalViajes;
  final double promedio;
  final double totalGanado;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.palette.borderSubtle),
      ),
      child: Row(
        children: [
          _ResumenItem(
            icon: Icons.directions_car_rounded,
            valor: totalViajes.toString(),
            label: 'Viajes',
            color: AppColores.primary,
          ),
          const _SeparadorVertical(),
          _ResumenItem(
            icon: Icons.star_rounded,
            valor: promedio > 0 ? promedio.toStringAsFixed(1) : '–',
            label: 'Calificación',
            color: AppColores.primary,
          ),
          const _SeparadorVertical(),
          _ResumenItem(
            icon: Icons.payments_rounded,
            valor: formatPesos(totalGanado),
            label: 'Ganado',
            color: AppColores.success,
          ),
        ],
      ),
    );
  }
}

class _ResumenItem extends StatelessWidget {
  const _ResumenItem({
    required this.icon,
    required this.valor,
    required this.label,
    required this.color,
  });
  final IconData icon;
  final String valor;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              valor,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: context.palette.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: context.palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SeparadorVertical extends StatelessWidget {
  const _SeparadorVertical();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 38, color: context.palette.borderSubtle);
  }
}
