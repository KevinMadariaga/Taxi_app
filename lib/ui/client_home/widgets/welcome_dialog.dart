import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// Bienvenida de la primera vez: tarjeta que sube desde abajo con una
/// ilustración de Ride y la pregunta de si quiere el recorrido.
///
/// Devuelve `true` solo con "Sí, necesito ayuda"; cerrar, "No, gracias" o
/// tocar fuera devuelven `false`.
Future<bool> showWelcomeDialog(BuildContext context) async {
  final wantsHelp = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar bienvenida',
    barrierColor: AppColores.ink900.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 360),
    pageBuilder: (_, _, _) => const _WelcomeSheet(),
    transitionBuilder: (_, animation, _, child) {
      final curve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curve,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.25),
            end: Offset.zero,
          ).animate(curve),
          child: child,
        ),
      );
    },
  );
  return wantsHelp ?? false;
}

class _WelcomeSheet extends StatelessWidget {
  const _WelcomeSheet();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    void close(bool wantsHelp) => Navigator.of(context).pop(wantsHelp);

    // Abajo en teléfono (a mano del pulgar), centrada en pantallas anchas.
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return SafeArea(
      child: Align(
        alignment: wide ? Alignment.center : Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Material(
              color: palette.surface,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Stack(
                      children: [
                        const _WelcomeIllustration(),
                        Positioned(
                          top: 12,
                          right: 12,
                          child: Material(
                            color: AppColores.textWhite.withValues(alpha: 0.9),
                            shape: const CircleBorder(),
                            child: IconButton(
                              onPressed: () => close(false),
                              tooltip: 'Cerrar',
                              icon: const Icon(
                                Icons.close_rounded,
                                color: AppColores.ink900,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Te damos la bienvenida a Ride',
                            style: TextStyle(
                              fontSize: 25,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '¿Quieres que te mostremos cómo pedir tu primer '
                            'viaje?',
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.35,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 22),
                          AppButton(
                            label: 'Sí, necesito ayuda',
                            onPressed: () => close(true),
                          ),
                          const SizedBox(height: 10),
                          AppButton(
                            label: 'No, gracias',
                            secondary: true,
                            onPressed: () => close(false),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ilustración propia: noche de ciudad en tonos de marca con el carro y la
/// moto de Ride (fondo oscuro fijo para que el naranja resalte en claro y
/// oscuro).
class _WelcomeIllustration extends StatelessWidget {
  const _WelcomeIllustration();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        height: 190,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1E2235), AppColores.ink900],
          ),
        ),
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            // Luna.
            Positioned(
              top: 22,
              left: 28,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColores.primary.withValues(alpha: 0.9),
                ),
              ),
            ),
            // Edificios.
            for (final (left, width, height, alpha) in const [
              (0.0, 54.0, 92.0, 0.20),
              (48.0, 40.0, 126.0, 0.14),
              (84.0, 60.0, 74.0, 0.24),
              (138.0, 36.0, 108.0, 0.16),
              (170.0, 70.0, 84.0, 0.22),
              (236.0, 44.0, 132.0, 0.13),
              (276.0, 58.0, 96.0, 0.20),
              (330.0, 46.0, 118.0, 0.15),
              (372.0, 80.0, 80.0, 0.22),
            ])
              Positioned(
                left: left,
                bottom: 34,
                child: Container(
                  width: width,
                  height: height,
                  decoration: BoxDecoration(
                    color: AppColores.primary.withValues(alpha: alpha),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(8),
                    ),
                  ),
                ),
              ),
            // Calle.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(height: 40, color: const Color(0xFF2B3048)),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 18,
              child: Row(
                children: [
                  for (var i = 0; i < 12; i++)
                    Expanded(
                      child: Container(
                        height: 3,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        color: AppColores.primary.withValues(alpha: 0.55),
                      ),
                    ),
                ],
              ),
            ),
            // Vehículos de Ride.
            Align(
              alignment: const Alignment(-0.45, 0.95),
              child: Image.asset(
                'assets/img/carro.png',
                width: 170,
                cacheWidth: 510,
              ),
            ),
            Align(
              alignment: const Alignment(0.75, 0.9),
              child: Image.asset(
                'assets/img/moto.png',
                width: 112,
                cacheWidth: 336,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
