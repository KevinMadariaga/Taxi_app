import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Mensaje con el que el negocio abre el chat de WhatsApp: ya trae lo que
/// hace falta para responderle con una propuesta.
const String advertisingWhatsAppMessage =
    'Hola, equipo Ride 👋\n'
    'Me interesa promocionar mi negocio en la app Ride.\n\n'
    'Me gustaría conocer:\n'
    '• Planes y precios de publicidad\n'
    '• Dónde y cómo se muestra el anuncio en la app\n'
    '• Duración y alcance estimado\n\n'
    'Datos de mi negocio:\n'
    '• Nombre: \n'
    '• Tipo de negocio: \n'
    '• Barrio o dirección: ';

/// "¿Quieres promocionar tu negocio?" en el inicio, debajo de los últimos
/// destinos. Fondo de marca fijo: el texto va oscuro siempre.
class AdvertiseBusinessCard extends StatelessWidget {
  const AdvertiseBusinessCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '¿Quieres promocionar tu negocio? Escríbenos',
      excludeSemantics: true,
      child: Material(
        color: AppColores.primary,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Positioned(
                right: -34,
                bottom: -40,
                child: Container(
                  width: 170,
                  height: 170,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColores.textWhite.withValues(alpha: 0.16),
                  ),
                ),
              ),
              Positioned(
                right: 22,
                bottom: 20,
                child: Icon(
                  Icons.campaign_rounded,
                  size: 78,
                  color: AppColores.ink900.withValues(alpha: 0.85),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 124, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '¿Quieres promocionar tu negocio?',
                      style: TextStyle(
                        fontSize: 20.sp,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: AppColores.ink900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Muéstralo a los pasajeros de Ocaña.',
                      style: TextStyle(
                        fontSize: 13.sp,
                        height: 1.3,
                        color: AppColores.ink900.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColores.ink900,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        'Escríbenos',
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w700,
                          color: AppColores.textWhite,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Qué gana el negocio, cómo funciona y el botón a WhatsApp. Desplazable
/// para que quepa en teléfonos pequeños.
class AdvertiseBusinessSheet extends StatelessWidget {
  const AdvertiseBusinessSheet({super.key, required this.onContact});

  final VoidCallback onContact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      child: ConCerrar(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.grey300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                SizedBox(height: 20.h),
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColores.primary.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.campaign_rounded,
                      color: AppColores.primary,
                      size: 34,
                    ),
                  ),
                ),
                SizedBox(height: 16.h),
                Text(
                  'Promociona tu negocio en Ride',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 19.sp,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  'Muestra tu negocio a los pasajeros de Ocaña cada vez que '
                  'abren la app para pedir un viaje.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.sp,
                    height: 1.35,
                    color: palette.textSecondary,
                  ),
                ),
                SizedBox(height: 20.h),
                const _Benefit(
                  icon: Icons.home_rounded,
                  title: 'Visible en el inicio',
                  detail:
                      'Tu anuncio aparece en la pantalla principal de los '
                      'pasajeros, justo donde eligen su destino.',
                ),
                const _Benefit(
                  icon: Icons.place_rounded,
                  title: 'Público de tu ciudad',
                  detail:
                      'Llega a personas que se mueven por Ocaña todos los días.',
                ),
                const _Benefit(
                  icon: Icons.support_agent_rounded,
                  title: 'Te acompañamos',
                  detail:
                      'Te contamos los planes disponibles y te ayudamos a '
                      'armar tu anuncio.',
                ),
                SizedBox(height: 12.h),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.grey100,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '¿Cómo funciona?',
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      SizedBox(height: 10.h),
                      const _Step(
                        number: 1,
                        text:
                            'Escríbenos por WhatsApp con los datos de tu '
                            'negocio.',
                      ),
                      const _Step(
                        number: 2,
                        text: 'Te enviamos los planes, precios y duración.',
                      ),
                      const _Step(
                        number: 3,
                        text: 'Publicamos tu anuncio en la app.',
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 20.h),
                SizedBox(
                  height: 54,
                  child: ElevatedButton.icon(
                    style: whatsAppButtonStyle,
                    onPressed: onContact,
                    icon: const Icon(Icons.chat_rounded),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Contactar por WhatsApp'),
                    ),
                  ),
                ),
                SizedBox(height: 10.h),
                Text(
                  'Atención por WhatsApp al 315 177 0319',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.sp,
                    color: palette.textSecondary,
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

class _Benefit extends StatelessWidget {
  const _Benefit({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColores.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: AppColores.primary),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  detail,
                  style: TextStyle(
                    fontSize: 13.sp,
                    height: 1.3,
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
  const _Step({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColores.primary,
              shape: BoxShape.circle,
            ),
            // Oscuro sobre el naranja: 5.75:1 (el blanco queda en 3.2:1).
            child: Text(
              '$number',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColores.ink900,
              ),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13.sp,
                height: 1.3,
                color: context.palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
