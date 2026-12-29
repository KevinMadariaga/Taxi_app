import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/core/constants/canales_notificacion.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/services/notifications/shown_requests_store.dart';
import 'package:taxi_app/data/services/notifications/notification_inbox_service.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';
import 'package:taxi_app/data/services/notifications/shown_events_store.dart';
import 'package:taxi_app/data/services/notifications/support_alerts_service.dart';
import 'package:taxi_app/core/utils/notificacion_clave.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';

/// Handler de nivel TOP para mensajes recibidos en background/terminated.
///
/// IMPORTANTE: debe ser función de nivel superior (fuera de clase) para que
/// Firebase pueda invocarla desde un isolate separado.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('[FCM Background] Mensaje recibido: ${message.messageId}');

  final data = message.data;

  // Push silencioso de retirada: la solicitud dejó de estar disponible y hay
  // que sacar su aviso de la bandeja. No muestra nada.
  if (await _handleWithdrawal(data)) return;
  // Llegada en vivo: no va a la campana, se actualiza muchas veces.
  if (await handleLiveArrival(data)) return;

  await saveToInbox(message);

  // Si el mensaje trae bloque 'notification', el OS (Android/iOS) YA la
  // muestra automáticamente en background/terminated — mostrarla también
  // aquí duplicaba el aviso (dos notificaciones para el mismo evento).
  // Solo mostramos manualmente los mensajes puramente data-only.
  //
  // Aun así se reclama el evento: si la app sigue viva en background y el
  // listener de una pantalla detecta el mismo cambio, ya no avisa de nuevo.
  if (message.notification != null) {
    final aviso = AvisoPush.desdeDatos(data);
    if (aviso.esEventoUnico) await ShownEventsStore.claim(aviso.claveEvento);
    // La dibuja el sistema, para que salga aunque este handler no corra; aquí
    // solo se borra.
    if (isEphemeral(data)) {
      await Future<void>.delayed(ephemeralLife);
      await _withdraw(data);
    }
    return;
  }

  if (data.containsKey('title') || data.containsKey('body')) {
    final String title = data['title'] ?? 'Ride';
    final String body = data['body'] ?? 'Actualización de servicio';

    // Importante: No llamar a init() aquí si no es necesario,
    // showNotification ya lo hace con _ensureInitialized().
    await LocalNotificationsService.instance.showNotification(
      id: notificationIdFor(data),
      title: title,
      body: body,
      // Sin esto caía en el canal genérico del sistema, que el usuario puede
      // tener silenciado — justo para el aviso más importante del conductor.
      // `canal` lo manda el backend con sonido propio; `channelId` queda
      // para las versiones de la app que no conocen esos canales (si lo
      // vieran, Android crearía el canal sin el sonido y ya no se podría
      // arreglar en ese teléfono).
      channelId: (data['canal'] ?? data['channelId']) as String?,
      payload: payloadFor(data),
      push: AvisoPush.desdeDatos(data),
      fromPush: true,
      // En el bolsillo: la solicitud suena en bucle hasta que la atiendan.
      insistente: true,
    );
    await _rememberShown(data);
  }
}

/// El servidor pide que salga y se borre solo de la bandeja (`esEfimera` en
/// `functions/notificaciones.js`).
@visibleForTesting
bool isEphemeral(Map<String, dynamic> data) => data['efimera'] == '1';

/// Corto: en segundo plano los push se atienden de a uno, y mientras tanto una
/// solicitud nueva espera. iOS además da solo unos 25 s.
@visibleForTesting
const Duration ephemeralLife = Duration(seconds: 5);

/// Con qué tipo queda en la campana: del viaje, solo la cancelación que se
/// borra de la bandeja.
@visibleForTesting
String inboxTypeFor(Map<String, dynamic> data) =>
    isEphemeral(data) && data['estado'] != SolicitudEstado.completado
    ? NotificationInboxService.tripCancelledType
    : '${data['type'] ?? ''}';

/// Lleva el push a la campana. Desde cualquier isolate; el mismo mensaje
/// visto dos veces (al llegar y al tocarlo) no se duplica.
Future<void> saveToInbox(RemoteMessage message) async {
  final data = message.data;
  try {
    await NotificationInboxService.save(
      id:
          message.messageId ??
          '${data['notifClave'] ?? data['type']}_'
              '${message.sentTime?.millisecondsSinceEpoch}',
      title: message.notification?.title ?? '${data['title'] ?? ''}',
      body: message.notification?.body ?? '${data['body'] ?? ''}',
      type: inboxTypeFor(data),
      entity: '${data['promocionId'] ?? ''}',
      date: message.sentTime,
    );
  } catch (e, st) {
    ErrorReporter.report(e, st, reason: 'saveToInbox');
  }
}

/// Deja registrado que el aviso de "Solicitud entrante" de este cliente está
/// en la bandeja, para poder limpiarlo aunque el push de retirada no llegue
/// (Android no entrega data-only si se forzó el cierre de la app).
Future<void> _rememberShown(Map<String, dynamic> data) async {
  if (data['type'] != 'nueva_solicitud') return;
  final clienteId = '${data['clienteId'] ?? ''}';
  if (clienteId.isEmpty) return;
  await ShownRequestsStore.add(clienteId);
}

/// Payload con el que `handleNotificationTap` (routing/) sabe adónde ir.
///
/// Con `nueva_solicitud` en data-only la notificación la dibuja la app, así
/// que el tap NO pasa por `onMessageOpenedApp` sino por
/// `LocalNotificationsService.onNotificationTap`: sin un payload con formato
/// reconocible, tocarla no hacía nada.
String? payloadFor(Map<String, dynamic> data) {
  final tipo = '${data['type'] ?? ''}';
  final solicitudId = '${data['solicitudId'] ?? ''}';
  if (tipo == 'nueva_solicitud') return 'nueva_solicitud:$solicitudId';
  if (tipo == 'promo') return 'promo:${data['promocionId'] ?? ''}';
  if (tipo == 'solicitud_admin' || tipo == 'solicitud_sin_aceptar') {
    return 'admin_conductores';
  }
  if (tipo == 'identidad_por_revisar' && data['rol'] == 'cliente') {
    return '$tipo:cliente';
  }
  if (tipo == 'membresia_por_vencer' ||
      tipo == 'recarga_acreditada' ||
      tipo.startsWith('identidad_')) {
    return tipo;
  }
  return solicitudId.isEmpty ? null : solicitudId;
}

Future<void> _withdraw(Map<String, dynamic> data) {
  final clave = '${data['notifClave'] ?? ''}';
  return LocalNotificationsService.instance.cancel(
    notificationIdFor(data),
    // El `tag` es lo que borra las que dibujó el SISTEMA desde un push (id 0
    // + tag del collapseKey); el id solo alcanza para las que dibujó la app.
    tag: clave.isEmpty ? null : clave,
  );
}

/// Si [data] es un push de retirada, cancela la notificación y devuelve true.
Future<bool> _handleWithdrawal(Map<String, dynamic> data) async {
  if (data['type'] != 'retirar_notificacion') return false;
  await _withdraw(data);
  final clienteId = '${data['clienteId'] ?? ''}';
  if (clienteId.isNotEmpty) {
    await ShownRequestsStore.forget([clienteId]);
  }
  return true;
}

/// Si [data] es la llegada del conductor en vivo (`onLlegadaEnVivo`), la
/// dibuja o la quita y devuelve true. Solo Android: en iPhone será una Live
/// Activity.
@visibleForTesting
Future<bool> handleLiveArrival(
  Map<String, dynamic> data, {
  bool? isAndroid,
}) async {
  if (data['type'] != 'llegada_en_vivo') return false;
  if (!(isAndroid ?? Platform.isAndroid)) return true;
  final notifications = LocalNotificationsService.instance;
  if (data['fin'] == '1') {
    await notifications.cancel(
      LocalNotificationsService.tripProgressNotificationId,
    );
    return true;
  }
  await notifications.showTripProgress(
    title: '${data['title'] ?? ''}',
    body: '${data['body'] ?? ''}',
    progreso: int.tryParse('${data['progreso'] ?? ''}'),
    fromPush: true,
  );
  return true;
}

/// Id con el que se muestra (y se cancela) la notificación de un push.
///
/// Lo calcula el backend y viaja en `data.notifId` — ver
/// `functions/notificaciones.js`. Que las dos puntas coincidan es lo único
/// que hace cancelable la notificación, así que el valor lo fija un solo
/// lado y acá solo se lee.
///
/// Los fallbacks cubren un backend viejo (todavía sin `notifId`) o un push
/// sin `solicitudId`: peor caso, la notificación se apila como antes en vez
/// de reemplazarse — nunca se pierde el aviso.
int notificationIdFor(Map<String, dynamic> data) {
  final enviado = int.tryParse('${data['notifId'] ?? ''}');
  if (enviado != null) return enviado;

  final clave = '${data['notifClave'] ?? ''}';
  if (clave.isNotEmpty) return idNotificacion(clave);

  final tipo = '${data['type'] ?? ''}';
  final solicitudId = '${data['solicitudId'] ?? ''}';
  if (tipo.isNotEmpty && solicitudId.isNotEmpty) {
    return idNotificacionDe(tipo, solicitudId);
  }
  return LocalNotificationsService.tripNotificationId;
}

/// Servicio centralizado para Firebase Cloud Messaging.
///
/// Responsabilidades:
/// 1. Solicitar permisos de notificación push en iOS
/// 2. Obtener y guardar el token FCM del usuario en Firestore
/// 3. Escuchar renovaciones del token
/// 4. Configurar handlers para mensajes en foreground, background y terminated
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  /// A qué pantalla llevar al tocar un aviso del sistema. Lo asigna
  /// `AppStartupService` con `handlePushTap` (routing/).
  static void Function(Map<String, dynamic> data)? onTap;

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  /// La primera llamada a [init]; las siguientes (aunque lleguen mientras la
  /// primera sigue en curso) esperan esa misma y no registran nada de nuevo.
  /// Antes era un `bool` que se marcaba al FINAL, tras varios `await`: dos
  /// llamadas seguidas registraban los handlers dos veces (notificaciones
  /// duplicadas).
  Future<void>? _init;

  /// Token obtenido pero aún sin usuario autenticado.
  /// Se guarda en Firestore cuando authStateChanges notifique un usuario.
  String? _pendingToken;

  StreamSubscription<User?>? _authStateSub;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  /// Promoción que el usuario pidió ver tocando su notificación (local o
  /// del sistema) o la campana. La muestra `PromotionListener` en el
  /// inicio apenas está a la vista — también si la app venía cerrada.
  final ValueNotifier<String?> promotionToOpen = ValueNotifier(null);

  /// `true` si el pedido actual viene de la campana: el usuario quiere verla
  /// de nuevo aunque ya se le haya mostrado. Desde una notificación no se
  /// repite (pudo haber salido sola en el inicio un momento antes).
  bool forcePromotion = false;

  void openPromotion(String promocionId, {bool evenIfSeen = false}) {
    if (promocionId.isEmpty) return;
    forcePromotion = evenIfSeen;
    promotionToOpen.value = promocionId;
  }

  /// Inicializa FCM: permisos, token, handlers.
  ///
  /// Se llama en main() antes del login. Si el usuario aún no está autenticado
  /// (Firebase Auth aún no restauró la sesión), el token queda en [_pendingToken]
  /// y se persiste en Firestore tan pronto como authStateChanges detecte al usuario.
  Future<void> init() => _init ??= _initialize();

  Future<void> _initialize() async {
    // 1) Registrar handler de background antes que todo
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // iOS: mostrar notificaciones FCM también cuando la app está en primer
    // plano. badge:false — no se necesita el globo de pendientes en el
    // ícono de la app.
    // `alert: false` a propósito: en PRIMER PLANO la notificación la muestra
    // la app, nunca el sistema.
    //
    // Con `alert: true`, iOS mostraba el banner del sistema por su cuenta —sin
    // pasar por `_onForegroundMessage`— y encima el aviso local del listener de
    // la pantalla, así que el usuario veía DOS notificaciones del mismo evento
    // (reproducido en dispositivo real con el chat del viaje). Ningún filtro en
    // el handler podía evitarlo, porque el banner del sistema no se decide en
    // Dart.
    //
    // El reparto queda: primer plano → la app (`_onForegroundMessage` o el
    // aviso del listener, exactamente uno de los dos); segundo plano o app
    // cerrada → el sistema, con el bloque `notification` de la push.
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: false,
          badge: false,
          sound: false,
        );

    // 2) Solicitar permisos push (en iOS muestra el diálogo nativo)
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
      announcement: false,
      carPlay: false,
      criticalAlert: false,
    );

    debugPrint('[FCM] Authorization status: ${settings.authorizationStatus}');

    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      // No mostrar alertas nativas, pero seguir registrando token y handlers:
      // FCM puede seguir entregando mensajes data-only sin permiso de alerta,
      // y el usuario puede otorgar el permiso más tarde desde ajustes del SO.
      debugPrint('[FCM] Permisos de notificación denegados por el usuario');
    }

    // 3) En iOS: esperar a que el token APNs esté disponible.
    //    iOS registra el token con APNs de forma asíncrona y puede tardar
    //    varios segundos, especialmente en el primer arranque.
    if (Platform.isIOS) {
      String? apnsToken;
      const maxAttempts = 5;
      for (int i = 0; i < maxAttempts; i++) {
        apnsToken = await _messaging.getAPNSToken();
        if (apnsToken != null) {
          debugPrint('[FCM] APNs token: OK (intento ${i + 1})');
          break;
        }
        if (i < maxAttempts - 1) {
          debugPrint(
            '[FCM] APNs token no listo, reintentando en 3s... (${i + 1}/$maxAttempts)',
          );
          await Future<void>.delayed(const Duration(seconds: 3));
        }
      }
      if (apnsToken == null) {
        debugPrint(
          '[FCM] APNs token no disponible. '
          'FCM no funcionará hasta el próximo arranque con conexión a internet.',
        );
      }
    }

    // 4) Obtener token FCM.
    //    - Si ya hay usuario autenticado → guardar en Firestore directamente.
    //    - Si no → guardar en _pendingToken para persistirlo cuando llegue el usuario.
    await _saveCurrentToken();

    // 5) Escuchar authStateChanges para detectar cuando Firebase Auth restaura
    //    la sesión o el usuario hace login. Guarda _pendingToken si existe.
    await _authStateSub?.cancel();
    _authStateSub = FirebaseAuth.instance.authStateChanges().listen((
      user,
    ) async {
      if (user == null) return;

      if (_pendingToken != null) {
        debugPrint(
          '[FCM] Usuario disponible → persistiendo token pendiente...',
        );
        await _persistToken(_pendingToken!);
        _pendingToken = null;
      } else {
        // Asegurarse de que el token más reciente esté guardado
        await _saveCurrentToken();
      }
    });

    // 6) Escuchar renovaciones del token FCM
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = _messaging.onTokenRefresh.listen(_onTokenRefresh);

    // 7) Handler de mensajes en primer plano (FCM no los muestra automáticamente)
    await _foregroundSub?.cancel();
    _foregroundSub = FirebaseMessaging.onMessage.listen(_onForegroundMessage);

    // 8) Handler cuando el usuario toca una notificación (app en background)
    await _openedAppSub?.cancel();
    _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
      _onMessageOpenedApp,
    );

    // 9) Verificar si la app se abrió desde una notificación (app terminada)
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      unawaited(_saveAndRefreshInbox(initialMessage));
      debugPrint(
        '[FCM] App abierta desde notificación: ${initialMessage.messageId}',
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onTap?.call(initialMessage.data);
      });
    }

    debugPrint('[FCM] Servicio inicializado correctamente');
  }

  /// Obtiene el token FCM actual.
  /// Si no hay usuario autenticado, lo guarda en [_pendingToken].
  Future<void> _saveCurrentToken() async {
    try {
      final token = await _messaging.getToken();
      if (token == null) {
        debugPrint('[FCM] No se pudo obtener token FCM');
        return;
      }
      debugPrint('[FCM] Token obtenido: ${token.substring(0, 20)}...');

      if (FirebaseAuth.instance.currentUser == null) {
        _pendingToken = token;
        debugPrint(
          '[FCM] Sin usuario aún — token en memoria, '
          'se guardará en Firestore cuando el usuario inicie sesión.',
        );
        return;
      }

      await _persistToken(token);
    } catch (e, st) {
      debugPrint('[FCM] Error obteniendo token: $e');
      ErrorReporter.report(
        e,
        st,
        reason: 'PushService: fallo al obtener token FCM',
      );
    }
  }

  /// Callback cuando el token FCM se renueva automáticamente.
  void _onTokenRefresh(String newToken) {
    debugPrint('[FCM] Token renovado');
    _pendingToken = newToken;
    _persistToken(newToken);
  }

  /// Guarda [token] en [user] solo si no es el que ya tiene: cada escritura
  /// del doc despierta las funciones de `usuarios` y llega a los
  /// administradores conectados. Se compara con el servidor y no con lo que
  /// recuerda el teléfono: hay un token por cuenta, y otro teléfono o el
  /// servidor lo pueden cambiar o borrar.
  @visibleForTesting
  static Future<bool> saveTokenIfNeeded(
    DocumentReference<Map<String, dynamic>> user,
    String token,
  ) async {
    try {
      if ((await user.get()).data()?['fcmToken'] == token) return false;
    } catch (e) {
      // Sin saberlo se guarda igual.
      debugPrint('[FCM] No se pudo leer el token guardado: $e');
    }
    await user.set({
      'fcmToken': token,
      'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    return true;
  }

  final Map<String, Future<void>> _persisting = {};

  /// Al iniciar sesión lo piden a la vez el arranque, la sesión y la
  /// renovación del token: los tres leían "no guardado" y escribían 3 veces.
  Future<void> _persistToken(String token) => joinInFlight(
    _persisting,
    '${FirebaseAuth.instance.currentUser?.uid}|$token',
    () => _writeToken(token),
  );

  /// Si ya corre [run] con esta [key], devuelve ese mismo; si no, lo arranca.
  @visibleForTesting
  static Future<void> joinInFlight(
    Map<String, Future<void>> running,
    String key,
    Future<void> Function() run,
  ) => running[key] ??= run().whenComplete(() {
    // Sin llaves devolvería el propio future y se esperaría a sí mismo.
    running.remove(key);
  });

  /// Persiste el token en Firestore en todas las colecciones del usuario.
  Future<void> _writeToken(String token) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _pendingToken = token;
      debugPrint('[FCM] Sin usuario autenticado — token en espera');
      return;
    }

    final uid = user.uid;
    final firestore = FirebaseFirestore.instance;

    try {
      if (await saveTokenIfNeeded(
        firestore.collection('usuarios').doc(uid),
        token,
      )) {
        debugPrint('[FCM] ✅ Token guardado en usuarios/$uid');
      }
    } catch (e, st) {
      debugPrint('[FCM] Error guardando token en usuarios: $e');
      ErrorReporter.report(
        e,
        st,
        reason: 'PushService: fallo al guardar token en usuarios/$uid',
      );
    }

    // Guardar en `administradores` si el documento existe (para push a admins)
    try {
      final doc = await firestore.collection('administradores').doc(uid).get();
      if (doc.exists) {
        await firestore.collection('administradores').doc(uid).set({
          'fcmToken': token,
        }, SetOptions(merge: true));
        debugPrint('[FCM] ✅ Token guardado en administradores/$uid');
      }
    } catch (e, st) {
      debugPrint('[FCM] Error guardando token en administradores: $e');
      ErrorReporter.report(
        e,
        st,
        reason: 'PushService: fallo al guardar token en administradores/$uid',
      );
    }

    unawaited(syncPromos());
  }

  /// Preferencia de "Promociones y novedades" (Ajustes → Notificaciones).
  static const String promosKey = 'settings_noti_promos';

  /// Temas de FCM por público de las promociones del admin
  /// (`enviarPromocion` en functions/index.js).
  static const String _clientPromosTopic = 'promos_clientes';
  static const String _driverPromosTopic = 'promos_conductores';

  /// Qué vale entre lo guardado en la cuenta ([server]) y en el teléfono
  /// ([local]), y si hay que guardarlo en la cuenta. Manda la cuenta, salvo que
  /// lo acabe de cambiar ([changed]) o que lo apagara en una versión que solo lo
  /// guardaba en el teléfono.
  static ({bool enabled, bool save}) promosChoice({
    required bool? server,
    required bool? local,
    required bool changed,
  }) {
    final enabled = changed ? local ?? true : server ?? local ?? true;
    return (enabled: enabled, save: enabled != (server ?? true));
  }

  /// Suscribe al tema de promos del rol actual (y saca del otro) según la
  /// preferencia; [changed]: el usuario la acaba de cambiar. Se repite en cada login y al cambiar de rol:
  /// `deleteToken()` al cerrar sesión borra las suscripciones.
  Future<void> syncPromos({bool changed = false}) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final prefs = await SharedPreferences.getInstance();
      final doc = await FirebaseFirestore.instance
          .collection('usuarios')
          .doc(uid)
          .get();
      final server = doc.data()?['promos'];
      final (enabled: activadas, :save) = promosChoice(
        server: server is bool ? server : null,
        local: prefs.getBool(promosKey),
        changed: changed,
      );
      await prefs.setBool(promosKey, activadas);
      // Para lo que se envía a una cuenta y no a un tema (`enviarMensaje`). Sin
      // esperarla: sin red no termina y no dejaría cambiar el tema.
      if (doc.exists && save) {
        unawaited(
          doc.reference
              .update({'promos': activadas})
              .catchError(
                (Object e, StackTrace st) => ErrorReporter.report(
                  e,
                  st,
                  reason: 'PushService: guardar promos',
                ),
              ),
        );
      }
      final esConductor =
          '${doc.data()?['rol'] ?? ''}'.toLowerCase() == 'conductor';
      final propio = esConductor ? _driverPromosTopic : _clientPromosTopic;
      final otro = esConductor ? _clientPromosTopic : _driverPromosTopic;
      await _messaging.unsubscribeFromTopic(otro);
      if (activadas) {
        await _messaging.subscribeToTopic(propio);
      } else {
        await _messaging.unsubscribeFromTopic(propio);
      }
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'PushService: tema de promos');
    }
  }

  Future<void> _saveAndRefreshInbox(RemoteMessage message) async {
    await saveToInbox(message);
    await NotificationInboxService.instance.load();
  }

  /// Fuerza la actualización del token en Firestore.
  /// Llamar después de login o cambio de usuario.
  Future<void> refreshToken() async {
    await _saveCurrentToken();
  }

  /// Desvincula este dispositivo del usuario que está cerrando sesión.
  ///
  /// Llamar ANTES del `signOut()`: necesita `currentUser` para saber de qué
  /// documento borrar el token, y las reglas de Firestore exigen estar
  /// autenticado para escribirlo.
  ///
  /// Sin esto el `fcmToken` quedaba en `usuarios/{uid}` después de cerrar
  /// sesión y el dispositivo seguía recibiendo push dirigidas a esa cuenta —
  /// incluidas las del rol que se acababa de abandonar. Se borra el token del
  /// servidor y se elimina el local para que el próximo login genere uno nuevo
  /// y limpio.
  ///
  /// Con tope: sin red esas escrituras no terminan nunca y la sesión quedaba
  /// abierta.
  Future<void> unlink() async {
    const limit = Duration(seconds: 3);
    try {
      final prefs = await SharedPreferences.getInstance();
      // Es de la cuenta: la siguiente en este teléfono no la hereda.
      await prefs.remove(promosKey);
    } catch (_) {}
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;

    if (uid != null) {
      final firestore = FirebaseFirestore.instance;
      final borrado = {
        'fcmToken': FieldValue.delete(),
        'fcmTokenUpdatedAt': FieldValue.delete(),
      };

      try {
        await firestore
            .collection('usuarios')
            .doc(uid)
            .update(borrado)
            .timeout(limit);
        debugPrint('[FCM] ✅ Token desvinculado de usuarios/$uid');
      } catch (e, st) {
        // `not-found` es esperado si el doc ya no existe — pasa siempre que
        // el logout corre justo después de eliminar la cuenta
        // (`DeleteAccountScreen` borra el doc antes de
        // llamar a `logout()`). El resto sí importa.
        final esNotFound = e is FirebaseException && e.code == 'not-found';
        if (!esNotFound) {
          ErrorReporter.report(
            e,
            st,
            reason: 'PushService: fallo al desvincular token de usuarios/$uid',
          );
        }
      }

      try {
        final doc = await firestore
            .collection('administradores')
            .doc(uid)
            .get()
            .timeout(limit);
        if (doc.exists) {
          await firestore
              .collection('administradores')
              .doc(uid)
              .update({'fcmToken': FieldValue.delete()})
              .timeout(limit);
        }
      } catch (e, st) {
        ErrorReporter.report(
          e,
          st,
          reason: 'PushService: fallo al desvincular token de administradores',
        );
      }
    }

    _pendingToken = null;

    // La campana es de esta cuenta: no se la deja al próximo que entre.
    await NotificationInboxService.instance.clear();

    // Borra el token del dispositivo: el siguiente login pide uno nuevo.
    try {
      await FirebaseMessaging.instance.deleteToken().timeout(limit);
    } catch (e, st) {
      ErrorReporter.report(
        e,
        st,
        reason: 'PushService: fallo al borrar el token local',
      );
    }
  }

  /// Solicitud cuya pantalla de viaje está montada ahora mismo, si hay alguna.
  ///
  /// Lo registran `DriverTripScreen` / `ClientTripScreen` al entrar y lo
  /// limpian al salir. Sirve para decidir quién muestra el aviso en primer
  /// plano sin duplicarlo: si la pantalla del viaje está en pantalla, sus
  /// propios listeners de Firestore ya avisan en tiempo real y este handler se
  /// hace a un lado; si no lo está, el handler es el único que puede avisar.
  ///
  /// Se cuenta por solicitud en vez de guardar un solo id, porque dos pantallas
  /// del MISMO viaje pueden solaparse durante una transición (p. ej.
  /// `TripSearchScreen` → `ClientTripScreen`, ambas con el mismo
  /// `solicitudId`). Con un único campo, el `dispose` de la que se va borraba el
  /// registro que la que llega acababa de poner, y el viaje quedaba marcado como
  /// "sin pantalla" aunque estuviera a la vista.
  final Map<String, int> _tripScreens = {};

  /// Chats abiertos ahora mismo. Con el chat a la vista no se notifican sus
  /// mensajes: el usuario los está leyendo.
  final Map<String, int> _openChats = {};

  static void _hold(Map<String, int> destino, String clave) {
    if (clave.isEmpty) return;
    destino[clave] = (destino[clave] ?? 0) + 1;
  }

  static void _release(Map<String, int> destino, String clave) {
    final actual = destino[clave];
    if (actual == null) return;
    if (actual <= 1) {
      destino.remove(clave);
    } else {
      destino[clave] = actual - 1;
    }
  }

  void tripScreenOpened(String solicitudId) => _hold(_tripScreens, solicitudId);

  void tripScreenClosed(String solicitudId) =>
      _release(_tripScreens, solicitudId);

  /// Búsquedas que el cliente canceló en esta sesión.
  static final Set<String> _cancelledSearches = {};

  /// El cliente canceló [solicitudId]: su aviso solo confirma lo que acaba de
  /// hacer, así que sale una vez, reemplaza al anterior y se borra solo.
  static void searchCancelled(String solicitudId) =>
      _cancelledSearches.add(solicitudId);

  @visibleForTesting
  static bool isOwnCancelledSearch(Map<String, dynamic> data) =>
      data['type'] == 'trip_status_change' &&
      data['estado'] == SolicitudEstado.cancelado &&
      _cancelledSearches.contains(data['solicitudId']);

  /// Abrir el chat es lo que marca sus mensajes como vistos: se cancela su
  /// notificación acá en vez de barrer la bandeja entera al volver a
  /// foreground, que se llevaba puestos avisos que el usuario no había leído.
  void chatOpened(String solicitudId) {
    _hold(_openChats, solicitudId);
    unawaited(
      LocalNotificationsService.instance.cancel(
        idNotificacionDe('trip_chat_message', solicitudId),
      ),
    );
    unawaited(
      LocalNotificationsService.instance.cancel(
        LocalNotificationsService.chatNotificationId,
      ),
    );
  }

  bool isChatOpen(String solicitudId) => _openChats.containsKey(solicitudId);

  void chatClosed(String solicitudId) => _release(_openChats, solicitudId);

  /// Tipos que ya avisa `SupportAlertsService` con su propio listener
  /// de Firestore, activo mientras el inicio de ese rol está abierto
  /// (`watchAdmin` para el admin, `watchReplies` para los demás). Mostrar
  /// también el aviso genérico de acá duplicaba la notificación cada vez que
  /// la app estaba en primer plano — el otro camino (background/terminado)
  /// no se toca: ese listener no corre con la app cerrada, así que ahí el
  /// push de FCM sigue siendo el único aviso.
  ///
  /// `solicitud_conductor` no va: el listener solo ve las fotos de identidad,
  /// y quien ya está validado envía "Ser conductor" sin ellas (004 RF-18).
  @visibleForTesting
  static const Set<String> typesWithOwnAlert = {
    'reporte',
    'emergencia',
    'soporte_chat',
    'sugerencia',
    'soporte_chat_respuesta', // watchReplies
  };

  /// Mensajes en PRIMER PLANO.
  ///
  /// En primer plano el sistema no muestra nada por su cuenta (Android nunca lo
  /// hace, y en iOS se apagó con `alert: false` en [init]), así que la única
  /// notificación posible es la que se decida acá o la que dispare el listener
  /// de una pantalla montada. Exactamente una de las dos:
  ///
  /// - Si la pantalla del viaje al que pertenece la push está montada, ya avisa
  ///   ella → este handler no hace nada.
  /// - Si no lo está, el handler muestra el aviso local.
  /// - Si el chat de ese viaje está abierto, sus mensajes no se notifican.
  /// - Si el tipo ya lo cubre `SupportAlertsService`, tampoco.
  void _onForegroundMessage(RemoteMessage message) {
    debugPrint('[FCM Foreground] ${message.notification?.title}');
    final notification = message.notification;
    final type = message.data['type'] as String? ?? '';
    final solicitudId = message.data['solicitudId'] as String? ?? '';

    // Push silencioso de retirada: borra el aviso y no muestra nada.
    if (type == 'retirar_notificacion') {
      unawaited(_handleWithdrawal(message.data));
      return;
    }
    // Con la pantalla del viaje montada, ella actualiza la llegada; el fin sí
    // se aplica (puede haberse quedado de una pantalla anterior).
    if (type == 'llegada_en_vivo') {
      if (message.data['fin'] == '1' ||
          !_tripScreens.containsKey(solicitudId)) {
        unawaited(handleLiveArrival(message.data));
      }
      return;
    }

    // A la campana aunque no se dibuje (la muestra otro listener o la
    // pantalla del viaje); no si es del chat que el usuario está leyendo.
    final chatALaVista =
        (type == 'trip_chat_message' && _openChats.containsKey(solicitudId)) ||
        (type == 'soporte_chat_respuesta' &&
            SupportAlertsService.instance.isChatOpen);
    if (!chatALaVista) unawaited(_saveAndRefreshInbox(message));

    if (typesWithOwnAlert.contains(type)) {
      return;
    }

    // "Completa tu registro" es para quien se fue; con la app abierta, sobra.
    if (type.startsWith('completar_')) return;

    // El usuario está leyendo ese chat: no notificar lo que ya ve.
    if (type == 'trip_chat_message' && _openChats.containsKey(solicitudId)) {
      return;
    }

    // La pantalla del viaje está montada: sus listeners avisan en tiempo real.
    // Solo falta el sonido del cambio de estado, una vez por evento (si un
    // aviso local de la pantalla ya lo reclamó, ese ya sonó).
    if (_tripScreens.containsKey(solicitudId)) {
      final push = AvisoPush.desdeDatos(message.data);
      if (CanalesNotificacion.para(push.tipo, estado: push.estado) ==
          CanalesNotificacion.estadoViaje) {
        unawaited(() async {
          if (!await ShownEventsStore.claim(push.claveEvento)) return;
          await LocalNotificationsService.instance.playTripStatusSound(
            message.notification?.title ?? '${message.data['title'] ?? ''}',
          );
        }());
      }
      return;
    }

    final title =
        notification?.title ?? message.data['title'] as String? ?? 'Ride';
    final body = notification?.body ?? message.data['body'] as String? ?? '';
    if (title.isEmpty && body.isEmpty) return;

    // Mismo id que en background: antes acá todo pisaba el id fijo 2 del
    // canal de viajes mientras que en background cada push era una entrada
    // nueva, así que la misma notificación era irreconocible entre un estado
    // y el otro — y ninguna se podía cancelar por evento.
    final push = AvisoPush.desdeDatos(message.data);
    final canal =
        CanalesNotificacion.porId(message.data['canal'] as String?) ??
        CanalesNotificacion.para(push.tipo, estado: push.estado);
    if (canal != null) {
      // Con la app abierta suena una vez: el conductor ya ve la solicitud.
      final propia = isOwnCancelledSearch(message.data);
      final efimera = isEphemeral(message.data);
      if (efimera) unawaited(_withdraw(message.data));
      LocalNotificationsService.instance.showNotification(
        id: propia
            ? LocalNotificationsService.searchCancelledNotificationId
            : notificationIdFor(message.data),
        dismissAfter: propia
            ? const Duration(seconds: 6)
            : efimera
            ? ephemeralLife
            : null,
        title: title,
        body: body,
        channelId: canal.id,
        payload: payloadFor(message.data),
        push: push,
        fromPush: true,
      );
    } else {
      LocalNotificationsService.instance.showTripNotification(
        id: notificationIdFor(message.data),
        title: title,
        body: body,
        payload: payloadFor(message.data),
        push: push,
        fromPush: true,
      );
    }
    unawaited(_rememberShown(message.data));
  }

  /// Cuando el usuario toca la notificación con la app en background.
  void _onMessageOpenedApp(RemoteMessage message) {
    debugPrint('[FCM] Notificación tocada: ${message.data}');
    unawaited(_saveAndRefreshInbox(message));
    onTap?.call(message.data);
  }
}
