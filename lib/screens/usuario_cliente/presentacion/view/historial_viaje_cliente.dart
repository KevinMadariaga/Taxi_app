import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/screens/usuario_cliente/presentacion/viewmodels/historial_cliente_viewmodel.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/historial/historial_widgets.dart';

class HistorialCliente extends StatefulWidget {
  const HistorialCliente({super.key});

  @override
  HistorialClienteState createState() => HistorialClienteState();
}

class HistorialClienteState extends State<HistorialCliente> {
  final _vm = HistorialClienteViewModel();

  // Una sola consulta por pantalla: con `_vm.cargarHistorial()` dentro de
  // `build()` cada rebuild (tema, teclado, rotación) volvía a leer Firestore.
  late final Future<List<Map<String, dynamic>>> _historial = _vm
      .cargarHistorial();

  void _mostrarDetalle(BuildContext context, Map<String, dynamic> data) async {
    final destinoRaw = data['destino'] ?? 'Destino no disponible';
    final destino = await _vm.obtenerDireccion(destinoRaw);
    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (_) => DetalleViajeDialog(
        destino: destino,
        persona: _vm.extraerNombreConductor(data),
        tituloPersona: 'Conductor',
        calificacion: _vm.extraerCalificacion(data).toDouble(),
        valor: pesosFrom(_vm.extraerPrecio(data)),
        metodoPago: (data['metodoPago'] ?? 'efectivo').toString(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: appBarNeutra(context, titulo: 'Historial de viajes'),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _historial,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: ListView.builder(
                  // + padding inferior: dentro del inicio del cliente la barra
                  // flota encima (extendBody) y la lista pasa por detrás.
                  padding: EdgeInsets.fromLTRB(
                    12,
                    12,
                    12,
                    24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  itemCount: 6,
                  itemBuilder: (context, index) =>
                      const _HistorialViajeCardSkeleton(),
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
          if (viajes.isEmpty) {
            return const HistorialEstadoMensaje(
              icon: Icons.history_rounded,
              titulo: 'Sin viajes registrados',
              subtitulo: 'Tus viajes completados aparecerán aquí.',
            );
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: ListView.builder(
                // + padding inferior: dentro del inicio del cliente la barra
                // flota encima (extendBody) y la lista pasa por detrás.
                padding: EdgeInsets.fromLTRB(
                  12,
                  12,
                  12,
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                itemCount: viajes.length,
                itemBuilder: (context, index) {
                  final data = viajes[index];
                  final destinoField = data['destino'];
                  final horaFin =
                      (data['completedAt'] ?? data['fecha de terminacion'])
                          as Timestamp?;
                  return HistorialViajeCard(
                    destinoFuture: _vm.obtenerDireccion(destinoField),
                    destinoFallback: _fallbackDestino(destinoField),
                    fecha: horaFin != null
                        ? _vm.formatoFechaHora(horaFin)
                        : null,
                    valor: pesosFrom(_vm.extraerPrecio(data)),
                    calificacion: _vm.extraerCalificacion(data).toDouble(),
                    onTap: () => _mostrarDetalle(context, data),
                    isMoto:
                        (data['tipoVehiculo'] ?? '').toString().toLowerCase() ==
                        'moto',
                  );
                },
              ),
            ),
          );
        },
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
