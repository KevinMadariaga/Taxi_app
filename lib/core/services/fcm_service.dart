import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_navigator.dart';
import 'package:taxi_app/core/constants/canales_notificacion.dart';
import 'package:taxi_app/core/helpers/session_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/core/services/avisos_solicitud_store.dart';
import 'package:taxi_app/core/services/bandeja_notificaciones.dart';
import 'package:taxi_app/core/services/notificacion_servicio.dart';
import 'package:taxi_app/core/services/registro_avisos.dart';
import 'package:taxi_app/core/services/soporte_notification_service.dart';
import 'package:taxi_app/core/utils/notificacion_clave.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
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
  if (await _atenderRetiro(data)) return;

  await guardarEnBandeja(message);

  // Si el mensaje trae bloque 'notification', el OS (Android/iOS) YA la
  // muestra automáticamente en background/terminated — mostrarla también
  // aquí duplicaba el aviso (dos notificaciones para el mismo evento).
  // Solo mostramos manualmente los mensajes puramente data-only.
  //
  // Aun así se reclama el evento: si la app sigue viva en background y el
  // listener de una pantalla detecta el mismo cambio, ya no avisa de nuevo.
  if (message.notification != null) {
    final aviso = AvisoPush.desdeDatos(data);
    if (aviso.esEventoUnico) await RegistroAvisos.reclamar(aviso.claveEvento);
    return;
  }

  if (data.containsKey('title') || data.containsKey('body')) {
    final String title = data['title'] ?? 'Ride';
    final String body = data['body'] ?? 'Actualización de servicio';

    // Importante: No llamar a init() aquí si no es necesario,
    // showNotification ya lo hace con _ensureInitialized().
    await NotificacionesServicio.instance.showNotification(
      id: idNotificacionDeMensaje(data),
      title: title,
      body: body,
      // Sin esto caía en el canal genérico del sistema, que el usuario puede
      // tener silenciado — justo para el aviso más importante del conductor.
      // `canal` lo manda el backend con sonido propio; `channelId` queda
      // para las versiones de la app que no conocen esos canales (si lo
      // vieran, Android crearía el canal sin el sonido y ya no se podría
      // arreglar en ese teléfono).
      channelId: (data['canal'] ?? data['channelId']) as String?,
      payload: payloadDeMensaje(data),
      push: AvisoPush.desdeDatos(data),
      desdePush: true,
      // En el bolsillo: la solicitud suena en bucle hasta que la atiendan.
      insistente: true,
    );
    await _recordarAvisoMostrado(data);
  }
}

/// Lleva el push a la campana. Desde cualquier isolate; el mismo mensaje
/// visto dos veces (al llegar y al tocarlo) no se duplica.
Future<void> guardarEnBandeja(RemoteMessage message) async {
  final data = message.data;
  try {
    await BandejaNotificaciones.guardar(
      id:
          message.messageId ??
          '${data['notifClave'] ?? data['type']}_'
              '${message.sentTime?.millisecondsSinceEpoch}',
      titulo: message.notification?.title ?? '${data['title'] ?? ''}',
      cuerpo: message.notification?.body ?? '${data['body'] ?? ''}',
      tipo: '${data['type'] ?? ''}',
      entidad: '${data['promocionId'] ?? ''}',
      fecha: message.sentTime,
    );
  } catch (e, st) {
    ErrorReporter.report(e, st, reason: 'guardarEnBandeja');
  }
}

/// Deja registrado que el aviso de "Solicitud entrante" de este cliente está
/// en la bandeja, para poder limpiarlo aunque el push de retirada no llegue
/// (Android no entrega data-only si se forzó el cierre de la app).
Future<void> _recordarAvisoMostrado(Map<String, dynamic> data) async {
  if (data['type'] != 'nueva_solicitud') return;
  final clienteId = '${data['clienteId'] ?? ''}';
  if (clienteId.isEmpty) return;
  await AvisosSolicitudStore.registrar(clienteId);
}

/// Payload con el que `_manejarTapNotificacion` (main.dart) sabe adónde ir.
///
/// Con `nueva_solicitud` en data-only la notificación la dibuja la app, así
/// que el tap NO pasa por `onMessageOpenedApp` sino por
/// `NotificacionesServicio.onNotificationTap`: sin un payload con formato
/// reconocible, tocarla no hacía nada.
String? payloadDeMensaje(Map<String, dynamic> data) {
  final tipo = '${data['type'] ?? ''}';
  final solicitudId = '${data['solicitudId'] ?? ''}';
  if (tipo == 'nueva_solicitud') return 'nueva_solicitud:$solicitudId';
  if (tipo == 'promo') return 'promo:${data['promocionId'] ?? ''}';
  return solicitudId.isEmpty ? null : solicitudId;
}

/// Si [data] es un push de retirada, cancela la notificación y devuelve true.
Future<bool> _atenderRetiro(Map<String, dynamic> data) async {
  if (data['type'] != 'retirar_notificacion') return false;
  final clave = '${data['notifClave'] ?? ''}';
  await NotificacionesServicio.instance.cancel(
    idNotificacionDeMensaje(data),
    // El `tag` es lo que borra las que dibujó el SISTEMA desde un push (id 0
    // + tag del collapseKey); el id solo alcanza para las que dibujó la app.
    tag: clave.isEmpty ? null : clave,
  );
  final clienteId = '${data['clienteId'] ?? ''}';
  if (clienteId.isNotEmpty) {
    await AvisosSolicitudStore.olvidar([clienteId]);
  }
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
int idNotificacionDeMensaje(Map<String, dynamic> data) {
  final enviado = int.tryParse('${data['notifId'] ?? ''}');
  if (enviado != null) return enviado;

  final clave = '${data['notifClave'] ?? ''}';
  if (clave.isNotEmpty) return idNotificacion(clave);

  final tipo = '${data['type'] ?? ''}';
  final solicitudId = '${data['solicitudId'] ?? ''}';
  if (tipo.isNotEmpty && solicitudId.isNotEmpty) {
    return idNotificacionDe(tipo, solicitudId);
  }
  return NotificacionesServicio.tripNotificationId;
}

/// Servicio centralizado para Firebase Cloud Messaging.
///
/// Responsabilidades:
/// 1. Solicitar permisos de notificación push en iOS
/// 2. Obtener y guardar el token FCM del usuario en Firestore
/// 3. Escuchar renovaciones del token
/// 4. Configurar handlers para mensajes en foreground, background y terminated
class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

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
  /// del sistema) o la campana. La muestra `OyentePromociones` en el
  /// inicio apenas está a la vista — también si la app venía cerrada.
  final ValueNotifier<String?> promocionPorAbrir = ValueNotifier(null);

  /// `true` si el pedido actual viene de la campana: el usuario quiere verla
  /// de nuevo aunque ya se le haya mostrado. Desde una notificación no se
  /// repite (pudo haber salido sola en el inicio un momento antes).
  bool promocionForzada = false;

  void abrirPromocion(String promocionId, {bool aunqueYaVista = false}) {
    if (promocionId.isEmpty) return;
    promocionForzada = aunqueYaVista;
    promocionPorAbrir.value = promocionId;
  }

  /// Inicializa FCM: permisos, token, handlers.
  ///
  /// Se llama en main() antes del login. Si el usuario aún no está autenticado
  /// (Firebase Auth aún no restauró la sesión), el token queda en [_pendingToken]
  /// y se persiste en Firestore tan pronto como authStateChanges detecte al usuario.
  Future<void> init() => _init ??= _inicializar();

  Future<void> _inicializar() async {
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
      unawaited(_guardarYRefrescar(initialMessage));
      debugPrint(
        '[FCM] App abierta desde notificación: ${initialMessage.messageId}',
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigateFromMessage(initialMessage);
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
      FirebaseCrashlytics.instance.recordError(
        e,
        st,
        reason: 'FcmService: fallo al obtener token FCM',
      );
    }
  }

  /// Callback cuando el token FCM se renueva automáticamente.
  void _onTokenRefresh(String newToken) {
    debugPrint('[FCM] Token renovado');
    _pendingToken = newToken;
    _persistToken(newToken);
  }

  /// Persiste el token en Firestore en todas las colecciones del usuario.
  Future<void> _persistToken(String token) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _pendingToken = token;
      debugPrint('[FCM] Sin usuario autenticado — token en espera');
      return;
    }

    final uid = user.uid;
    final firestore = FirebaseFirestore.instance;

    // Guardar en `usuarios` (siempre — es la colección principal)
    try {
      await firestore.collection('usuarios').doc(uid).set({
        'fcmToken': token,
        'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      debugPrint('[FCM] ✅ Token guardado en usuarios/$uid');
    } catch (e, st) {
      debugPrint('[FCM] Error guardando token en usuarios: $e');
      FirebaseCrashlytics.instance.recordError(
        e,
        st,
        reason: 'FcmService: fallo al guardar token en usuarios/$uid',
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
      FirebaseCrashlytics.instance.recordError(
        e,
        st,
        reason: 'FcmService: fallo al guardar token en administradores/$uid',
      );
    }

    unawaited(sincronizarPromos());
  }

  /// Preferencia de "Promociones y novedades" (Ajustes → Notificaciones).
  static const String clavePromos = 'settings_noti_promos';

  /// Temas de FCM por público de las promociones del admin
  /// (`enviarPromocion` en functions/index.js).
  static const String _temaPromosClientes = 'promos_clientes';
  static const String _temaPromosConductores = 'promos_conductores';

  /// Suscribe al tema de promos del rol actual (y saca del otro) según la
  /// preferencia. Se repite en cada login y al cambiar de rol:
  /// `deleteToken()` al cerrar sesión borra las suscripciones.
  Future<void> sincronizarPromos() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final prefs = await SharedPreferences.getInstance();
      final activadas = prefs.getBool(clavePromos) ?? true;
      final doc = await FirebaseFirestore.instance
          .collection('usuarios')
          .doc(uid)
          .get();
      final esConductor =
          '${doc.data()?['rol'] ?? ''}'.toLowerCase() == 'conductor';
      final propio = esConductor ? _temaPromosConductores : _temaPromosClientes;
      final otro = esConductor ? _temaPromosClientes : _temaPromosConductores;
      await _messaging.unsubscribeFromTopic(otro);
      if (activadas) {
        await _messaging.subscribeToTopic(propio);
      } else {
        await _messaging.unsubscribeFromTopic(propio);
      }
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'FcmService: tema de promos');
    }
  }

  Future<void> _guardarYRefrescar(RemoteMessage message) async {
    await guardarEnBandeja(message);
    await BandejaNotificaciones.instance.cargar();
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
  Future<void> desvincularTokenAlCerrarSesion() async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;

    if (uid != null) {
      final firestore = FirebaseFirestore.instance;
      final borrado = {
        'fcmToken': FieldValue.delete(),
        'fcmTokenUpdatedAt': FieldValue.delete(),
      };

      try {
        await firestore.collection('usuarios').doc(uid).update(borrado);
        debugPrint('[FCM] ✅ Token desvinculado de usuarios/$uid');
      } catch (e, st) {
        // `not-found` es esperado si el doc ya no existe — pasa siempre que
        // el logout corre justo después de eliminar la cuenta
        // (`EliminarCuentaScreen._eliminarCuenta` borra el doc antes de
        // llamar a `logout()`). El resto sí importa.
        final esNotFound = e is FirebaseException && e.code == 'not-found';
        if (!esNotFound) {
          ErrorReporter.report(
            e,
            st,
            reason: 'FcmService: fallo al desvincular token de usuarios/$uid',
          );
        }
      }

      try {
        final doc = await firestore
            .collection('administradores')
            .doc(uid)
            .get();
        if (doc.exists) {
          await firestore.collection('administradores').doc(uid).update({
            'fcmToken': FieldValue.delete(),
          });
        }
      } catch (e, st) {
        ErrorReporter.report(
          e,
          st,
          reason: 'FcmService: fallo al desvincular token de administradores',
        );
      }
    }

    _pendingToken = null;

    // La campana es de esta cuenta: no se la deja al próximo que entre.
    await BandejaNotificaciones.instance.borrarTodo();

    // Borra el token del dispositivo: el siguiente login pide uno nuevo.
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (e, st) {
      ErrorReporter.report(
        e,
        st,
        reason: 'FcmService: fallo al borrar el token local',
      );
    }
  }

  // Ya no hay una lista fija de tipos con "aviso local propio". Esa lista
  // asumía que la pantalla capaz de avisar estaba siempre montada, y cuando no
  // lo estaba el aviso se perdía por completo en primer plano. Ahora la
  // decisión se toma con el estado real de la navegación — ver
  // [_pantallasDeViaje].

  /// Solicitud cuya pantalla de viaje está montada ahora mismo, si hay alguna.
  ///
  /// Lo registran `DriverTripScreen` / `ClientTripScreen` al entrar y lo
  /// limpian al salir. Sirve para decidir quién muestra el aviso en primer
  /// plano sin duplicarlo: si la pantalla del viaje está en pantalla, sus
  /// propios listeners de Firestore ya avisan en tiempo real y este handler se
  /// hace a un lado; si no lo está, el handler es el único que puede avisar.
  ///
  /// Antes esa decisión se tomaba con una lista fija de tipos
  /// (`_tiposConAvisoLocalPropio`), que asumía que la pantalla relevante SIEMPRE
  /// estaba montada. Cuando no lo estaba —cliente en el home y llega un mensaje
  /// de chat, por ejemplo— nadie mostraba nada y la notificación se perdía.
  /// Se cuenta por solicitud en vez de guardar un solo id, porque dos pantallas
  /// del MISMO viaje pueden solaparse durante una transición (p. ej.
  /// `BuscandoTaxiView` → `ClientTripScreen`, ambas con el mismo
  /// `solicitudId`). Con un único campo, el `dispose` de la que se va borraba el
  /// registro que la que llega acababa de poner, y el viaje quedaba marcado como
  /// "sin pantalla" aunque estuviera a la vista.
  final Map<String, int> _pantallasDeViaje = {};

  /// Chats abiertos ahora mismo. Con el chat a la vista no se notifican sus
  /// mensajes: el usuario los está leyendo.
  final Map<String, int> _chatsAbiertos = {};

  static void _registrar(Map<String, int> destino, String clave) {
    if (clave.isEmpty) return;
    destino[clave] = (destino[clave] ?? 0) + 1;
  }

  static void _liberar(Map<String, int> destino, String clave) {
    final actual = destino[clave];
    if (actual == null) return;
    if (actual <= 1) {
      destino.remove(clave);
    } else {
      destino[clave] = actual - 1;
    }
  }

  void registrarPantallaDeViaje(String solicitudId) =>
      _registrar(_pantallasDeViaje, solicitudId);

  void limpiarPantallaDeViaje(String solicitudId) =>
      _liberar(_pantallasDeViaje, solicitudId);

  /// Búsquedas que el cliente canceló en esta sesión.
  static final Set<String> _busquedasCanceladas = {};

  /// El cliente canceló [solicitudId]: su aviso solo confirma lo que acaba de
  /// hacer, así que sale una vez, reemplaza al anterior y se borra solo.
  static void registrarBusquedaCancelada(String solicitudId) =>
      _busquedasCanceladas.add(solicitudId);

  @visibleForTesting
  static bool esBusquedaCanceladaPropia(Map<String, dynamic> data) =>
      data['type'] == 'trip_status_change' &&
      data['estado'] == SolicitudEstado.cancelado &&
      _busquedasCanceladas.contains(data['solicitudId']);

  /// Abrir el chat es lo que marca sus mensajes como vistos: se cancela su
  /// notificación acá en vez de barrer la bandeja entera al volver a
  /// foreground, que se llevaba puestos avisos que el usuario no había leído.
  void registrarChatAbierto(String solicitudId) {
    _registrar(_chatsAbiertos, solicitudId);
    unawaited(
      NotificacionesServicio.instance.cancel(
        idNotificacionDe('trip_chat_message', solicitudId),
      ),
    );
    unawaited(
      NotificacionesServicio.instance.cancel(
        NotificacionesServicio.chatNotificationId,
      ),
    );
  }

  bool chatAbierto(String solicitudId) =>
      _chatsAbiertos.containsKey(solicitudId);

  void limpiarChatAbierto(String solicitudId) =>
      _liberar(_chatsAbiertos, solicitudId);

  /// Tipos que ya avisa `SoporteNotificationService` con su propio listener
  /// de Firestore, activo sin condición mientras la sesión de ese rol está
  /// abierta (`iniciarEscuchaConductores`/`Admin`/`Reportes`/`Emergencias`
  /// para el admin, `iniciarEscuchaUsuario` para cliente/conductor). Mostrar
  /// también el aviso genérico de acá duplicaba la notificación cada vez que
  /// la app estaba en primer plano — el otro camino (background/terminado)
  /// no se toca: ese listener no corre con la app cerrada, así que ahí el
  /// push de FCM sigue siendo el único aviso.
  static const Set<String> _tiposConAvisoPropioEnForeground = {
    'solicitud_conductor', // iniciarEscuchaConductores
    'reporte', // iniciarEscuchaReportes
    'emergencia', // iniciarEscuchaEmergencias
    'soporte_chat', // iniciarEscuchaAdmin
    'sugerencia', // iniciarEscuchaSugerencias
    'soporte_chat_respuesta', // iniciarEscuchaUsuario
  };

  /// Mensajes en PRIMER PLANO.
  ///
  /// En primer plano el sistema no muestra nada por su cuenta (Android nunca lo
  /// hace, y en iOS se apagó con `alert: false` en [init]), así que la única
  /// notificación posible es la que se decida acá o la que dispare el listener
  /// de una pantalla montada. Exactamente una de las dos:
  ///
  /// - Si la pantalla del viesaje al que pertenece la push está montada, ya avisa
  ///   ella → este handler no hace nada.
  /// - Si no lo está, el handler muestra el aviso local.
  /// - Si el chat de ese viaje está abierto, sus mensajes no se notifican.
  /// - Si el tipo ya lo cubre `SoporteNotificationService`, tampoco.
  void _onForegroundMessage(RemoteMessage message) {
    debugPrint('[FCM Foreground] ${message.notification?.title}');
    final notification = message.notification;
    final type = message.data['type'] as String? ?? '';
    final solicitudId = message.data['solicitudId'] as String? ?? '';

    // Push silencioso de retirada: borra el aviso y no muestra nada.
    if (type == 'retirar_notificacion') {
      unawaited(_atenderRetiro(message.data));
      return;
    }

    // A la campana aunque no se dibuje (la muestra otro listener o la
    // pantalla del viaje); no si es del chat que el usuario está leyendo.
    final chatALaVista =
        (type == 'trip_chat_message' &&
            _chatsAbiertos.containsKey(solicitudId)) ||
        (type == 'soporte_chat_respuesta' &&
            SoporteNotificationService.instance.chatUsuarioAbierto > 0);
    if (!chatALaVista) unawaited(_guardarYRefrescar(message));

    if (_tiposConAvisoPropioEnForeground.contains(type)) {
      return;
    }

    // El usuario está leyendo ese chat: no notificar lo que ya ve.
    if (type == 'trip_chat_message' &&
        _chatsAbiertos.containsKey(solicitudId)) {
      return;
    }

    // La pantalla del viaje está montada: sus listeners avisan en tiempo real.
    // Solo falta el sonido del cambio de estado, una vez por evento (si un
    // aviso local de la pantalla ya lo reclamó, ese ya sonó).
    if (_pantallasDeViaje.containsKey(solicitudId)) {
      final push = AvisoPush.desdeDatos(message.data);
      if (CanalesNotificacion.para(push.tipo, estado: push.estado) ==
          CanalesNotificacion.estadoViaje) {
        unawaited(() async {
          if (!await RegistroAvisos.reclamar(push.claveEvento)) return;
          await NotificacionesServicio.instance.sonarEstadoViaje(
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
      final propia = esBusquedaCanceladaPropia(message.data);
      NotificacionesServicio.instance.showNotification(
        id: propia
            ? NotificacionesServicio.busquedaCanceladaNotificationId
            : idNotificacionDeMensaje(message.data),
        desapareceEn: propia ? const Duration(seconds: 6) : null,
        title: title,
        body: body,
        channelId: canal.id,
        payload: payloadDeMensaje(message.data),
        push: push,
        desdePush: true,
      );
    } else {
      NotificacionesServicio.instance.showTripNotification(
        id: idNotificacionDeMensaje(message.data),
        title: title,
        body: body,
        payload: payloadDeMensaje(message.data),
        push: push,
        desdePush: true,
      );
    }
    unawaited(_recordarAvisoMostrado(message.data));
  }

  /// Cuando el usuario toca la notificación con la app en background.
  void _onMessageOpenedApp(RemoteMessage message) {
    debugPrint('[FCM] Notificación tocada: ${message.data}');
    unawaited(_guardarYRefrescar(message));
    _navigateFromMessage(message);
  }

  /// Vuelve al home del conductor solo si NO hay un viaje en curso.
  ///
  /// `popUntil(isFirst)` es destructivo: como la pantalla de viaje se apila
  /// con `push` sobre el home, aplicarlo durante un viaje activo expulsaría al
  /// conductor de él.
  /// Atajo a la lista de solicitudes del conductor, sin sacarlo de un viaje
  /// en curso. Público porque el tap de "Solicitud entrante" ya no entra por
  /// `onMessageOpenedApp` (es data-only, la dibuja la app) sino por
  /// `NotificacionesServicio.onNotificationTap`, en `main.dart`.
  Future<void> irAInicioConductorSiNoHayViajeActivo(NavigatorState nav) =>
      _irAInicioConductorSiNoHayViajeActivo(nav);

  Future<void> _irAInicioConductorSiNoHayViajeActivo(NavigatorState nav) async {
    try {
      final solicitudActiva = await SessionHelper.getActiveSolicitud();
      if (solicitudActiva != null && solicitudActiva.isNotEmpty) return;
    } catch (e, st) {
      // Ante la duda, NO navegar: es preferible perder el atajo a la lista
      // que arriesgarse a sacar al conductor de un viaje.
      ErrorReporter.report(e, st, reason: 'fcm_service');
      return;
    }
    if (!nav.mounted) return;
    nav.popUntil((route) => route.isFirst);
  }

  /// Navega a la pantalla correcta según el tipo de mensaje FCM.
  void _navigateFromMessage(RemoteMessage message) {
    final type = message.data['type'] as String? ?? '';
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;

    // Nueva solicitud de conductor, o cliente nuevo registrado → llevar al
    // admin a su pantalla principal.
    if (type == 'solicitud_conductor' || type == 'nuevo_cliente') {
      nav.popUntil((route) => route.isFirst);
      return;
    }

    // Nueva solicitud cercana → llevar al conductor a su pantalla de inicio,
    // donde el listener en tiempo real ya muestra la solicitud entrante.
    //
    // PERO nunca si ya está en un viaje: la pantalla de viaje se abre con
    // `push` sobre el home, así que `popUntil(isFirst)` lo **sacaría del
    // viaje activo**. En ese caso la notificación se ignora — de todas formas
    // no puede tomar otra solicitud mientras conduce.
    if (type == 'nueva_solicitud') {
      unawaited(_irAInicioConductorSiNoHayViajeActivo(nav));
      return;
    }

    // Mensaje de chat de viaje o respuesta de soporte → la pantalla relevante
    // (tracking/chat de viaje, o chat de soporte del usuario) ya está
    // restaurada por SessionHelper/AuthService si la app estaba cerrada, o
    // sigue en el stack si solo estaba en background. No navegar aquí evita
    // abrir por error una pantalla de administrador (ver comentario en el
    // caso 'soporte_chat' más abajo, que es el sentido usuario→admin).
    if (type == 'trip_chat_message') return;

    // Promoción del admin → su ventana en el inicio.
    if (type == 'promo') {
      abrirPromocion('${message.data['promocionId'] ?? ''}');
      return;
    }

    // Respuesta del asesor → directo al chat de soporte.
    if (type == 'soporte_chat_respuesta') {
      SoporteNotificationService.instance.abrirChat(nav);
      return;
    }

    // Cambio de estado de viaje / proximidad del conductor → la pantalla de
    // seguimiento activa ya está restaurada por SessionHelper al reabrir la
    // app; si sigue en el stack (app solo en background), no hace falta
    // navegar de nuevo.
    if (type == 'trip_status_change' ||
        type == 'conductor_cerca' ||
        type == 'contraoferta') {
      return;
    }

    // Membresía activada → llevar al conductor a su pantalla de inicio.
    if (type == 'membresia_activada') {
      nav.pushNamedAndRemoveUntil(
        RutasApp.conductorInicio,
        (route) => false,
        arguments: {'mostrarBienvenida': true},
      );
      return;
    }

    // Las activaciones no tienen pestaña en `AdminHubScreen`: se resuelven en
    // la lista de conductores de `AdminHomeScreen` (la raíz del admin).
    if (type == 'solicitud_activacion') {
      nav.popUntil((route) => route.isFirst);
      return;
    }

    // Pestañas de `AdminHubScreen`: 0 Reportes, 1 Mensajes, 2 Sugerencias.
    int? tab;
    if (type == 'reporte' || type == 'emergencia') tab = 0;
    if (type == 'soporte_chat') tab = 1;
    if (type == 'sugerencia') tab = 2;

    if (tab != null) {
      nav.pushNamed(RutasApp.adminHub, arguments: {'initialTab': tab});
    }
  }
}
