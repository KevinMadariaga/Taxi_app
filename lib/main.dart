import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/config/dependencies.dart';
import 'package:taxi_app/core/app_navigator.dart';
import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/core/theme/theme_controller.dart';
import 'package:taxi_app/core/widgets/conectividad_gate.dart';
import 'package:taxi_app/data/services/startup/app_startup_service.dart';
import 'package:taxi_app/ui/app_update/widgets/app_update_gate.dart';
import 'package:taxi_app/ui/app_update/widgets/mandatory_update_screen.dart';
import 'package:taxi_app/routing/app_routes.dart';
import 'package:taxi_app/routing/notification_tap_handler.dart';
import 'package:taxi_app/ui/startup_error/widgets/startup_error_app.dart';
import 'package:taxi_app/widgets/barra_teclado.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(_globalSystemOverlayStyle);

  const startup = AppStartupService();
  try {
    await startup.start();
  } catch (e) {
    runApp(StartupErrorApp(detail: '$e'));
    return;
  }

  // Se carga ANTES de `runApp` para que el primer frame ya pinte con el tema
  // guardado — si se cargara dentro de un `FutureBuilder`/`initState`, la app
  // arrancaría siempre en claro y "saltaría" a oscuro un frame después.
  final themeController = ThemeController();
  await themeController.load();

  // Antes de `runApp`: así atrás llega a la actualización obligatoria antes
  // que al `Navigator` de la app.
  WidgetsBinding.instance.addObserver(mandatoryUpdate);
  runApp(MyApp(themeController: themeController));

  // No bloquea el primer frame: los permisos se piden con el splash a la vista.
  unawaited(
    startup.startDeferred(
      onNotificationTap: handleNotificationTap,
      onPushTap: handlePushTap,
    ),
  );
}

const SystemUiOverlayStyle _globalSystemOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
);

/// Íconos de la barra de estado en modo oscuro: claros sobre fondo oscuro —
/// lo inverso de `_globalSystemOverlayStyle`. Elegido dentro del `builder` de
/// `MaterialApp` según el brillo efectivo (`Theme.of(context).brightness`),
/// que ya resuelve `ThemeMode.system` contra el SO.
const SystemUiOverlayStyle _darkSystemOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
);

/// Raíz de Ride: providers, tema y navegación.
class MyApp extends StatelessWidget {
  const MyApp({super.key, required ThemeController themeController})
    : _themeController = themeController;

  final ThemeController _themeController;

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return MultiProvider(
          providers: buildProviders(themeController: _themeController),
          child: Consumer<ThemeController>(
            builder: (context, themeController, _) {
              return MaterialApp(
                debugShowCheckedModeBanner: false,
                title: AppConstants.appTitle,
                theme: AppThemeConfig.lightTheme,
                darkTheme: AppThemeConfig.darkTheme,
                themeMode: themeController.themeMode,
                navigatorKey: appNavigatorKey,
                initialRoute: RutasApp.splash,
                onGenerateRoute: AppRoutes.onGenerateRoute,
                builder: (context, child) {
                  final isDark =
                      Theme.of(context).brightness == Brightness.dark;
                  return MandatoryUpdateOverlay(
                    child: AppUpdateGate(
                      navigatorKey: appNavigatorKey,
                      child: ConectividadGate(
                        navigatorKey: appNavigatorKey,
                        child: AnnotatedRegion<SystemUiOverlayStyle>(
                          value: isDark
                              ? _darkSystemOverlayStyle
                              : _globalSystemOverlayStyle,
                          child: BarraTeclado(
                            child: child ?? const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}
