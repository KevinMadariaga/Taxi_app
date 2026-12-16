import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Firebase no pudo iniciar: sin esto la app quedaba en blanco, sin
/// explicación. Es una app aparte porque los providers lo necesitan.
class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key, required this.detail});

  /// Causa técnica: solo se muestra en debug.
  final String detail;

  @override
  Widget build(BuildContext context) => ScreenUtilInit(
    designSize: const Size(390, 844),
    minTextAdapt: true,
    splitScreenMode: true,
    builder: (_, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppThemeConfig.lightTheme,
      darkTheme: AppThemeConfig.darkTheme,
      home: Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.palette.background,
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    children: [
                      const EncabezadoIcono(
                        icono: Icons.cloud_off,
                        titulo: 'No se pudo iniciar la aplicación',
                        descripcion:
                            'Revisa tu conexión a internet y vuelve a abrir '
                            'la app.',
                      ),
                      if (kDebugMode) ...[
                        const SizedBox(height: 16),
                        Text(
                          detail,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.palette.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
