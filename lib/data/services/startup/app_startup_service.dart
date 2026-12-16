import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:google_maps_flutter_android/google_maps_flutter_android.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/data/services/permissions/permissions_service.dart';
import 'package:taxi_app/data/services/location/background_tracking_service.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';
import 'package:taxi_app/data/services/location/driver_tracking_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/firebase_options.dart';

/// Arranque de Firebase y de los plugins. Solo lo usa `main.dart`, antes de
/// que existan los providers.
class AppStartupService {
  const AppStartupService();

  /// Lo imprescindible antes del primer frame: los repositorios necesitan
  /// Firebase. Todo lo demás va en [startDeferred], para que el splash salga
  /// de inmediato. Lanza si Firebase no arranca.
  Future<void> start() async {
    _configureMaps();
    await _useHighRefreshRate();
    await _initializeFirebase();
    _installErrorHandlers();
    await _configurePhoneAuthTests();
  }

  /// Inicializa permisos, notificaciones, tracking y FCM después de mostrar la UI.
  /// Cada paso va protegido para que un fallo no detenga el resto.
  Future<void> startDeferred({
    required void Function(String? payload) onNotificationTap,
    required void Function(Map<String, dynamic> data) onPushTap,
  }) async {
    try {
      await PermissionsService.requestInitialPermissions();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'arranque');
    }
    try {
      await LocalNotificationsService.instance.init();
      LocalNotificationsService.onNotificationTap = onNotificationTap;
      await LocalNotificationsService.instance.clearOnOpen();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'arranque');
    }
    try {
      await createTrackingNotificationChannels();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'arranque');
    }
    try {
      final oldTracking = BackgroundTrackingService();
      await oldTracking.configure();
      // Por si una versión anterior lo dejó encendido.
      await oldTracking.stop();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'arranque');
    }
    // FCM al final: en iOS la espera del token APNs puede tardar varios segundos.
    try {
      PushService.onTap = onPushTap;
      await PushService.instance.init();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'arranque');
    }
  }

  void _configureMaps() {
    // GoogleMap de Android en TLHC (Texture Layer Hybrid Composition), el modo
    // por defecto del plugin. Antes se forzaba `useAndroidViewSurface = true`
    // (Hybrid Composition) para evitar una pantalla negra al recrear la
    // Activity tras mucho tiempo en background; con la versión actual del
    // plugin ya no ocurre (probado el 29/09/2026 con "No conservar actividades"
    // en un Redmi Note 11). Hybrid Composition sincroniza cada frame de Flutter
    // con la vista nativa: en el viaje activo el raster pasaba de ~7 a 14–33 ms
    // y el 44 % de los frames llegaban tarde; con TLHC, 1.9 % (E1/E2).
    // Debe fijarse antes de montar cualquier GoogleMap.
    final mapsImplementation = GoogleMapsFlutterPlatform.instance;
    if (mapsImplementation is GoogleMapsFlutterAndroid) {
      mapsImplementation.useAndroidViewSurface = false;
    }
  }

  Future<void> _useHighRefreshRate() async {
    // En Android, sin esto la app queda fija a 60Hz aunque el equipo tenga
    // pantalla de 90/120Hz (a diferencia de iOS, que negocia ProMotion solo).
    // Es un ajuste distinto e independiente del `useAndroidViewSurface` de
    // arriba: uno resuelve qué tan seguido se puede refrescar el mapa, este
    // resuelve a cuántos Hz refresca la pantalla en general. `flutter_displaymode`
    // no tiene implementación iOS — se guarda detrás de `Platform.isAndroid`.
    // Best-effort: si el equipo no soporta modos alternos, no debe bloquear el
    // arranque.
    if (Platform.isAndroid) {
      try {
        await FlutterDisplayMode.setHighRefreshRate();
      } catch (e, st) {
        ErrorReporter.report(e, st, reason: 'arranque');
      }
    }
  }

  Future<void> _initializeFirebase() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      // Persistencia offline: las escrituras (ej. ubicación del conductor) hechas
      // sin conexión quedan en la cola local y se suben solas al reconectar (y se
      // limpian de la cola). Default en móvil; lo dejamos explícito.
      if (!kIsWeb) {
        FirebaseFirestore.instance.settings = const Settings(
          persistenceEnabled: true,
          cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
        );
      }

      // App Check en release para ambas plataformas: Play Integrity en
      // Android (proveedor ya registrado en Firebase para la app Android) y
      // App Attest en iOS. Hoy los servicios están en UNENFORCED (modo
      // monitor): las peticiones sin token válido pasan igual, así que esto
      // no puede dejar sin FCM a nadie; primero se miden las métricas y solo
      // después se hace enforcement. Requisito para que los tokens de Android
      // sean válidos: la SHA-256 de la llave de firma de Play (Play App
      // Signing) registrada en la app Android de Firebase.
      // En debug se omite (el token de depuración habría que registrarlo a
      // mano en la consola).
      if (shouldActivateAppCheck(isDebug: kDebugMode, isWeb: kIsWeb)) {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: const AndroidPlayIntegrityProvider(),
          providerApple: const AppleAppAttestProvider(),
        );
      }

      // Crashlytics
      FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterError;
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(true);
      debugPrint('Firebase, Crashlytics y App Check iniciados correctamente');
    } catch (e) {
      debugPrint('Error initializing Firebase/Crashlytics: $e');
      // Se conserva la causa original: `main()` la muestra en la pantalla de
      // error de arranque, y un `Exception` genérico dejaba sin diagnóstico
      // (no se sabía si fue red, config corrupta o App Check).
      Error.throwWithStackTrace(
        Exception('Error initializing Firebase/Crashlytics: $e'),
        StackTrace.current,
      );
    }
  }

  Future<void> _configurePhoneAuthTests() async {
    if (!kReleaseMode && AppConstants.phoneAuthTestMode) {
      // In non-release environments this avoids Play Integrity/SafetyNet blocks
      // while phone auth is being configured in Firebase Console.
      await FirebaseAuth.instance.setSettings(
        appVerificationDisabledForTesting: true,
      );

      if (kDebugMode) {
        debugPrint(
          'FirebaseAuth test app verification is enabled (non-release).',
        );
      }
    }
  }

  /// Instala los handlers globales de error. Debe llamarse **después** de
  /// [_initializeFirebase], que asigna su propio
  /// `FlutterError.onError` y pisaría cualquier handler anterior.
  void _installErrorHandlers() {
    // Encadena sobre el handler que dejó [_initializeFirebase]
    // (`recordFlutterError`) en vez de reemplazarlo, filtrando el channel-error
    // benigno de google_maps_flutter_ios.
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (isHarmlessMapError(details.exception)) return;
      previous?.call(details);
    };

    // Antes devolvía `false` para todo lo no-benigno ("no manejado"), así que
    // los errores async sin capturar solo se imprimían por consola y NUNCA
    // llegaban a Crashlytics — clases enteras de crashes de producción eran
    // invisibles.
    PlatformDispatcher.instance.onError = (error, stack) {
      if (isHarmlessMapError(error)) return true; // tragado a propósito
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  }

  /// Error benigno conocido de google_maps_flutter_ios: cuando la vista del mapa
  /// se destruye/queda offstage mientras corre el sync interno
  /// `updateClusterManagers`, lanza un `channel-error` async. No afecta nada;
  /// lo filtramos para no ensuciar la consola. Cualquier otro error propaga.
  @visibleForTesting
  static bool isHarmlessMapError(Object error) {
    if (error is! PlatformException) return false;
    final detail = '${error.code} ${error.message ?? ''}';
    return detail.contains('updateClusterManagers') ||
        (error.code == 'channel-error' &&
            detail.contains('google_maps_flutter'));
  }

  /// App Check solo en builds que no son debug y fuera de web.
  @visibleForTesting
  static bool shouldActivateAppCheck({
    required bool isDebug,
    required bool isWeb,
  }) => !isDebug && !isWeb;
}
