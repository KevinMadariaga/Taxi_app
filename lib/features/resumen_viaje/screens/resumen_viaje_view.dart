import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/utils/notificacion_clave.dart';
import 'package:taxi_app/widgets/sugerencia_modal.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';
import 'package:taxi_app/ui/client_home/widgets/client_home_screen.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_screen.dart';
import 'package:taxi_app/core/services/services.dart';
import 'package:taxi_app/core/services/background_tracking_service.dart';
import 'package:taxi_app/core/helpers/session_helper.dart';

import '../controllers/resumen_viaje_controller.dart';
import '../models/resumen_viaje_model.dart';
import '../widgets/calificacion_section.dart';
import '../widgets/resumen_header.dart';
import '../widgets/resumen_info_item.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

class ResumenViajeView extends StatelessWidget {
  const ResumenViajeView({
    super.key,
    required this.tipoUsuario,
    required this.solicitudId,
  });

  final TipoUsuarioResumen tipoUsuario;
  final String solicitudId;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ResumenViajeController>(
      create: (_) => ResumenViajeController(
        tipoUsuario: tipoUsuario,
        solicitudId: solicitudId,
      ),
      child: _ResumenViajeBody(
        tipoUsuario: tipoUsuario,
        solicitudId: solicitudId,
      ),
    );
  }
}

class _ResumenViajeBody extends StatefulWidget {
  const _ResumenViajeBody({
    required this.tipoUsuario,
    required this.solicitudId,
  });

  final String solicitudId;

  final TipoUsuarioResumen tipoUsuario;

  @override
  State<_ResumenViajeBody> createState() => _ResumenViajeBodyState();
}

class _ResumenViajeBodyState extends State<_ResumenViajeBody> {
  bool _notificationShown = false;

  @override
  void initState() {
    super.initState();
    // Apagar el tracking en segundo plano al llegar al resumen (batería).
    stopBackgroundTrackingService();
    _showTripFinishedNotification();
  }

  Future<void> _showTripFinishedNotification() async {
    if (_notificationShown) return;
    _notificationShown = true;

    final isConductor = widget.tipoUsuario == TipoUsuarioResumen.conductor;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (isConductor) {
          await NotificacionesServicio.instance.showTripNotification(
            title: '🏁 Llegaste al destino',
            body: 'Fin del servicio. ¡Buen trabajo!',
          );
        } else {
          await NotificacionesServicio.instance.showTripNotification(
            title: '✅ El servicio ha terminado',
            body: '¡Gracias por elegirnos! Esperamos verte pronto.',
            push: AvisoPush(
              'trip_status_change',
              widget.solicitudId,
              estado: SolicitudEstado.completado,
            ),
          );
        }
      } catch (e, st) {
        ErrorReporter.report(e, st, reason: 'resumen_viaje_view');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.read<ResumenViajeController>();

    return StreamBuilder<ResumenViajeModel>(
      stream: controller.resumenStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            backgroundColor: context.palette.background,
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: context.palette.background,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: AppColores.buttonCancel,
                      size: 48,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No pudimos cargar el resumen del viaje.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.palette.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.palette.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final resumen = snapshot.data;
        if (resumen == null) {
          return Scaffold(
            backgroundColor: context.palette.background,
            body: Center(
              child: Text(
                'No hay informacion disponible para este viaje.',
                style: TextStyle(
                  color: context.palette.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          );
        }

        controller.sincronizarFormulario(resumen);
        return Consumer<ResumenViajeController>(
          builder: (context, vm, _) {
            final isCliente = vm.tipoUsuario == TipoUsuarioResumen.cliente;
            final horizontalPadding = MediaQuery.of(context).size.width >= 900
                ? 44.0
                : 20.0;

            return PopScope(
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) FocusScope.of(context).unfocus();
              },
              child: Scaffold(
                resizeToAvoidBottomInset: true,
                backgroundColor: context.palette.background,
                body: SafeArea(
                  bottom: false,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          context.palette.surface,
                          context.palette.background,
                        ],
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            18,
                            horizontalPadding,
                            20,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ResumenHeader(
                                subtitle: isCliente
                                    ? 'Gracias por viajar con Ride'
                                    : '¡Buen trabajo! Servicio finalizado',
                              ),
                              const SizedBox(height: 14),
                              _SummaryCard(
                                resumen: resumen,
                                isCliente: isCliente,
                              ),
                              if (isCliente) ...[
                                const SizedBox(height: 10),
                                CalificacionSection(
                                  calificacion: vm.calificacionSeleccionada,
                                  onCalificacionChanged: vm.setCalificacion,
                                  requiereComentario: vm.requiereComentario,
                                  comentarioInicial: vm.comentarioCalificacion,
                                  onComentarioChanged: vm.setComentario,
                                ),
                              ] else if (!vm.clienteYaCalificado) ...[
                                const SizedBox(height: 10),
                                CalificacionSection(
                                  titulo: '¿Cómo fue el pasajero?',
                                  subtitulo:
                                      'Opcional. Ayuda a otros conductores '
                                      'a saber con quién viajan.',
                                  calificacion: vm.calificacionSeleccionada,
                                  onCalificacionChanged: vm.setCalificacion,
                                  requiereComentario: vm.requiereComentario,
                                  comentarioInicial: vm.comentarioCalificacion,
                                  onComentarioChanged: vm.setComentario,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                bottomNavigationBar: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SafeArea(
                    top: false,
                    minimum: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      8,
                      horizontalPadding,
                      20,
                    ),
                    child: AppButton(
                      label: isCliente ? 'Continuar' : 'Volver al inicio',
                      onPressed: vm.guardando
                          ? null
                          : () {
                              _onActionPressed(context, vm);
                            },
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _onActionPressed(
    BuildContext context,
    ResumenViajeController vm,
  ) async {
    FocusScope.of(context).unfocus();
    await Future.delayed(const Duration(milliseconds: 150));

    final isCliente = vm.tipoUsuario == TipoUsuarioResumen.cliente;

    if (isCliente) {
      // Save rating, then clear active solicitud and navigate to home.
      final result = await vm.guardarCalificacionCliente();
      if (result != null) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result)));
        return;
      }

      try {
        await SessionHelper.clearActiveSolicitud();
        await SessionHelper.clearActiveSolicitudScreen();
      } catch (e, st) {
        ErrorReporter.report(e, st, reason: 'resumen_viaje_view');
      }

      if (!context.mounted) return;
      await registrarViajeYMostrarSugerenciaModal(context, tipo: 'cliente');

      if (!context.mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const ClientHomeScreen()),
        (route) => false,
      );
      return;
    }

    final errorCalificacion = await vm.guardarCalificacionConductor();
    if (errorCalificacion != null) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorCalificacion)));
      return;
    }

    if (!context.mounted) return;
    await registrarViajeYMostrarSugerenciaModal(context, tipo: 'conductor');

    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const DriverHomeScreen()),
      (route) => false,
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.resumen, required this.isCliente});

  final ResumenViajeModel resumen;
  final bool isCliente;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Detalles del viaje',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: context.palette.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            ResumenInfoItem(
              icon: Icons.person,
              label: isCliente ? 'Conductor' : 'Cliente',
              value: isCliente
                  ? resumen.conductorNombre
                  : resumen.clienteNombre,
            ),
            const Divider(height: 18),
            ResumenInfoItem(
              icon: Icons.location_on,
              label: 'Destino',
              value: resumen.destinoDireccion,
            ),
            const Divider(height: 18),
            ResumenInfoItem(
              icon: Icons.event,
              label: 'Fecha del viaje',
              value: _fecha(resumen.fechaViaje),
            ),
            const SizedBox(height: 16),
            // Valor destacado (comercial).
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColores.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.local_taxi, color: AppColores.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Valor del servicio',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: context.palette.textPrimary,
                            fontSize: 14,
                          ),
                        ),
                        if (penaltyNote(resumen.ajustePenalizacion)
                            case final note?)
                          Text(
                            note,
                            style: TextStyle(
                              color: context.palette.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    _currency(resumen.valorServicio),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      color: context.palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _currency(double value) {
    // Formatea el número y antepone el signo peso a mano: dejarle la
    // posición del símbolo al patrón de `es_CO` de NumberFormat.currency
    // podía terminar mostrándolo después del valor.
    final formatter = NumberFormat.decimalPattern('es_CO');
    return '\$${formatter.format(value)}';
  }

  String _fecha(DateTime? value) {
    if (value == null) return 'No disponible';
    final local = value.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();

    var hour = local.hour;
    final minute = local.minute.toString().padLeft(2, '0');
    final suffix = hour >= 12 ? 'PM' : 'AM';

    if (hour == 0) {
      hour = 12;
    } else if (hour > 12) {
      hour -= 12;
    }

    final hourText = hour.toString().padLeft(2, '0');
    return '$day/$month/$year $hourText:$minute $suffix';
  }
}
