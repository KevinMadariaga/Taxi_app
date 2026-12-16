import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/driver_activation/view_models/driver_activation_view_model.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/elegir_origen_imagen_sheet.dart';

/// Cómo activa el conductor su servicio: requisitos (los del registro se
/// marcan según lo que ya tiene guardado), los pasos y los datos de pago.
class DriverActivationScreen extends StatefulWidget {
  const DriverActivationScreen({super.key});

  @override
  State<DriverActivationScreen> createState() => _DriverActivationScreenState();
}

class _DriverActivationScreenState extends State<DriverActivationScreen> {
  late final _vm = DriverActivationViewModel(
    auth: context.read(),
    users: context.read(),
    externalApps: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _sendReceipt() async {
    final source = await mostrarElegirOrigenImagen(context);
    if (source == null) return;
    await _vm.sendReceipt.execute(source);
    if (!mounted) return;
    switch (_vm.sendReceipt.result) {
      case Ok(value: true):
        mostrarAvisoExito(
          context,
          titulo: 'Comprobante enviado',
          mensaje: 'Te avisamos cuando un administrador lo apruebe.',
        );
      case Error(:final error):
        mostrarAvisoAdvertencia(
          context,
          titulo: 'No se envió',
          mensaje: '$error',
        );
      case _:
    }
  }

  Future<void> _writeOnWhatsApp() async {
    if (await _vm.writeOnWhatsApp() || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('No se pudo abrir WhatsApp.')));
  }

  void _copy(String title, String number) {
    Clipboard.setData(ClipboardData(text: number));
    mostrarAvisoExito(
      context,
      titulo: 'Número copiado',
      mensaje: '$title: $number',
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _vm,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: 'Activa tu servicio'),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: palette.borderSubtle)),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  if (_vm.isInReview)
                    Text(
                      'Comprobante enviado. Un administrador lo está '
                      'revisando.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: palette.successText,
                      ),
                    ),
                  AppButton(
                    label: _vm.isInReview
                        ? 'Enviar otro comprobante'
                        : 'Enviar comprobante',
                    leading: Icons.receipt_long_rounded,
                    secondary: _vm.isInReview,
                    loading: _vm.sendReceipt.running,
                    onPressed: _sendReceipt,
                  ),
                  TextButton(
                    onPressed: _writeOnWhatsApp,
                    child: const Text('Escribir por WhatsApp'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const EncabezadoIcono(
                    icono: Icons.verified_user_outlined,
                    titulo: 'Empieza a recibir viajes',
                    descripcion:
                        'Con la membresía activa verás las solicitudes de '
                        'pasajeros cerca de ti y podrás aceptarlas.',
                  ),
                  const SizedBox(height: 24),
                  SeccionAgrupada(
                    titulo: 'Requisitos',
                    children: [
                      _Requirement(
                        titulo: 'Foto de perfil con tu rostro',
                        detalle: 'El pasajero la ve para reconocerte.',
                        estado: _vm.hasPhoto,
                      ),
                      _Requirement(
                        titulo: 'Foto del vehículo',
                        detalle: 'Con la placa visible.',
                        estado: _vm.hasVehiclePhoto,
                      ),
                      _Requirement(
                        titulo: 'Placa registrada',
                        detalle: 'Tal como aparece en el vehículo.',
                        estado: _vm.hasPlate,
                      ),
                      const _Requirement(
                        titulo: 'Documentos al día',
                        detalle:
                            'Licencia de conducción vigente, SOAT y revisión '
                            'técnico-mecánica. El administrador puede '
                            'pedírtelos.',
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const SeccionAgrupada(
                    titulo: 'Cómo se activa',
                    children: [
                      _Step(
                        numero: 1,
                        titulo: 'Paga la membresía',
                        detalle: 'Por Nequi o Bancolombia (datos abajo).',
                      ),
                      _Step(
                        numero: 2,
                        titulo: 'Envía el comprobante',
                        detalle:
                            'Tómale una foto o elige la captura con el botón '
                            'de abajo.',
                      ),
                      _Step(
                        numero: 3,
                        titulo: 'Un administrador lo revisa',
                        detalle:
                            'Verifica el pago y tus datos, y activa tu '
                            'membresía por los días pagados.',
                      ),
                      _Step(
                        numero: 4,
                        titulo: '¡Listo para conducir!',
                        detalle:
                            'Te llega la notificación "Membresía activada". '
                            'Conéctate y empieza a recibir viajes.',
                        ultimo: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 8),
                    child: Text(
                      'PAGO DE LA ACTIVACIÓN',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: palette.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Valor',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: palette.textSecondary,
                          ),
                        ),
                        Text(
                          '\$${formatCurrency(activationPrice)}',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Divider(height: 1, color: palette.divider),
                        _Account(
                          icono: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              // Logo con navy sólido: fondo blanco fijo.
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Image.asset(
                              'assets/img/nequi.png',
                              width: 28,
                              height: 28,
                              errorBuilder: (_, _, _) => Icon(
                                Icons.account_balance_wallet,
                                color: palette.infoText,
                              ),
                            ),
                          ),
                          titulo: 'Nequi',
                          numero: nequiAccount,
                          onCopiar: () => _copy('Nequi', nequiAccount),
                        ),
                        Divider(height: 1, color: palette.divider),
                        _Account(
                          icono: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: palette.infoText.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.account_balance_rounded,
                              color: palette.infoText,
                              size: 24,
                            ),
                          ),
                          titulo: 'Bancolombia',
                          numero: bancolombiaAccount,
                          onCopiar: () =>
                              _copy('Bancolombia', bancolombiaAccount),
                        ),
                      ],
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

/// Requisito con estado: `true` cumplido (check verde), `false` pendiente
/// (reloj ámbar), `null` informativo o todavía cargando.
class _Requirement extends StatelessWidget {
  const _Requirement({
    required this.titulo,
    required this.detalle,
    this.estado,
  });

  final String titulo;
  final String detalle;
  final bool? estado;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (IconData icono, Color color) = switch (estado) {
      true => (Icons.check_circle_rounded, palette.successText),
      false => (Icons.schedule_rounded, AppColores.warning),
      null => (Icons.description_outlined, palette.textSecondary),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 22, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  estado == false ? '$detalle Pendiente.' : detalle,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.numero,
    required this.titulo,
    required this.detalle,
    this.ultimo = false,
  });

  final int numero;
  final String titulo;
  final String detalle;
  final bool ultimo;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ultimo
                  ? AppColores.success
                  : AppColores.primary.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: ultimo
                ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
                : Text(
                    '$numero',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: acentoMarca(context),
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detalle,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Account extends StatelessWidget {
  const _Account({
    required this.icono,
    required this.titulo,
    required this.numero,
    required this.onCopiar,
  });

  final Widget icono;
  final String titulo;
  final String numero;
  final VoidCallback onCopiar;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          icono,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
                Text(
                  numero,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: onCopiar,
            style: TextButton.styleFrom(
              foregroundColor: acentoMarca(context),
              iconColor: AppColores.primary,
            ),
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text(
              'Copiar',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
