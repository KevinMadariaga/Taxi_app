import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/utils/notificacion_clave.dart';

/// Escucha cambios en soporte_chats y muestra notificaciones locales.
/// Funciona mientras la app está en primer plano o en segundo plano activo.
class SupportAlertsService {
  SupportAlertsService._();
  static final SupportAlertsService instance = SupportAlertsService._();

  StreamSubscription<QuerySnapshot>? _userSub;
  StreamSubscription<QuerySnapshot>? _adminSub;
  StreamSubscription<QuerySnapshot>? _reportesSub;
  StreamSubscription<QuerySnapshot>? _emergenciasSub;
  StreamSubscription<QuerySnapshot>? _conductoresSub;
  StreamSubscription<QuerySnapshot>? _sugerenciasSub;
  DateTime? _userListenerStarted;
  DateTime? _adminListenerStarted;
  DateTime? _reportesListenerStarted;
  DateTime? _emergenciasListenerStarted;
  DateTime? _conductoresListenerStarted;
  DateTime? _sugerenciasListenerStarted;
  String? _currentUserId;

  /// Documentos ya notificados por cada listener, PERSISTIDOS.
  ///
  /// Los `_xxxListenerStarted` de arriba son campos de instancia: se reinician
  /// cada vez que se arranca la escucha, así que un admin que cerraba y volvía
  /// a abrir sesión recibía de nuevo las mismas emergencias, reportes y
  /// registros de conductor que ya había visto.
  ///
  /// La marca es por DOCUMENTO y no un timestamp por colección: con un solo
  /// `DateTime`, dos documentos nuevos en el mismo snapshot se pisaban (el
  /// primero en procesarse subía la marca y el segundo quedaba "viejo"), y
  /// `emergencias` ni siquiera tiene `orderBy`, así que dos emergencias
  /// simultáneas daban UNA sola notificación. Además un `timestamp` adelantado
  /// —campo que escribe el cliente— habría silenciado la colección entera para
  /// siempre en ese dispositivo.
  final Set<String> _yaVistos = {};
  static const String _prefsClave = 'soporte_docs_notificados';

  /// Cota para que la lista no crezca sin fin en un admin de sesión larga.
  static const int _maxVistos = 300;
  Future<void>? _cargaEnCurso;

  static const String _claveAdmin = 'admin';
  static const String _claveEmergencias = 'emergencias';
  static const String _claveReportes = 'reportes';
  static const String _claveConductores = 'conductores';
  static const String _claveSugerencias = 'sugerencias';

  /// Carga los marcadores persistidos. Idempotente y seguro ante llamadas
  /// concurrentes: se guarda el Future, no una bandera puesta antes del
  /// `await` (con la bandera, la segunda llamada volvía enseguida con la
  /// lista todavía vacía y las escuchas arrancaban sin marcadores — el bug
  /// que esto venía a arreglar).
  Future<void> _cargarVistos() => _cargaEnCurso ??= _cargar();

  Future<void> _cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _yaVistos.addAll(prefs.getStringList(_prefsClave) ?? const <String>[]);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'SupportAlertsService');
    }
  }

  /// `true` si ese documento ya se notificó. Si es nuevo, lo registra.
  bool _yaNotificado(String clave, String docId) {
    final marca = '$clave:$docId';
    if (!_yaVistos.add(marca)) return true;
    unawaited(_persistirVistos());
    return false;
  }

  Future<void> _persistirVistos() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lista = _yaVistos.toList();
      if (lista.length > _maxVistos) {
        final sobrantes = lista.length - _maxVistos;
        _yaVistos.removeAll(lista.take(sobrantes));
        lista.removeRange(0, sobrantes);
      }
      await prefs.setStringList(_prefsClave, lista);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'SupportAlertsService');
    }
  }

  /// Pantallas de chat de soporte del usuario abiertas: con el chat a la
  /// vista no se notifica la respuesta, el usuario ya la está leyendo.
  int _openChats = 0;
  bool get isChatOpen => _openChats > 0;
  void chatOpened() => _openChats++;
  void chatClosed() => _openChats--;

  /// Inicios que la están usando: al cambiar de cliente a conductor el nuevo
  /// se abre antes de que se cierre el anterior, que no debe apagarla.
  int _watchers = 0;

  /// Llama cuando el usuario (cliente o conductor) inicia sesión.
  /// Muestra notificación cuando el admin responde en el chat de soporte.
  void watchReplies(String userId) {
    _watchers++;
    if (_currentUserId == userId) return;
    _currentUserId = userId;
    _userSub?.cancel();
    _userListenerStarted = DateTime.now();

    _userSub = FirebaseFirestore.instance
        .collection('soporte_chats')
        .doc(userId)
        .collection('mensajes')
        .orderBy('creadoEn', descending: false)
        .snapshots()
        .listen(
          (snap) {
            for (final change in snap.docChanges) {
              if (change.type != DocumentChangeType.added) continue;
              final data = change.doc.data();
              if (data == null) continue;

              final esAdmin = data['esAdmin'] as bool? ?? false;
              if (!esAdmin || isChatOpen) continue;

              final ts = data['creadoEn'] as Timestamp?;
              final msgTime = ts?.toDate();
              final started = _userListenerStarted;
              if (msgTime != null &&
                  started != null &&
                  msgTime.isBefore(
                    started.subtract(const Duration(seconds: 2)),
                  )) {
                continue;
              }

              final texto =
                  data['texto'] as String? ?? 'Tienes un mensaje de soporte.';
              LocalNotificationsService.instance.showNotification(
                id: 900001,
                title: 'Soporte — Respuesta recibida',
                body: texto,
                payload: 'soporte_chat',
                push: AvisoPush('soporte_chat_respuesta', userId),
              );
            }
          },
          onError: (Object e, StackTrace st) {
            ErrorReporter.report(e, st, reason: 'SupportAlertsService');
          },
        );
  }

  /// Todo lo que le avisa al admin. Primero los marcadores de "ya
  /// notificado", o al reabrir el panel vuelven a salir las emergencias y
  /// reportes que ya vio.
  Future<void> watchAdmin() async {
    await _cargarVistos();
    _escucharChats();
    _escucharReportes();
    _escucharEmergencias();
    _escucharConductores();
    _escucharSugerencias();
  }

  /// Muestra notificación cuando un usuario envía un mensaje de soporte.
  void _escucharChats() {
    _adminSub?.cancel();
    _adminListenerStarted = DateTime.now();

    _adminSub = FirebaseFirestore.instance
        .collection('soporte_chats')
        .where('hayMensajesNuevosAdmin', isEqualTo: true)
        .snapshots()
        .listen(
          (snap) {
            for (final change in snap.docChanges) {
              if (change.type != DocumentChangeType.added &&
                  change.type != DocumentChangeType.modified) {
                continue;
              }

              final data = change.doc.data();
              if (data == null) continue;

              final hayNuevos =
                  data['hayMensajesNuevosAdmin'] as bool? ?? false;
              if (!hayNuevos) continue;

              final ts = data['ultimoMensajeAt'] as Timestamp?;
              final msgTime = ts?.toDate();
              final started = _adminListenerStarted;
              if (msgTime != null &&
                  started != null &&
                  msgTime.isBefore(
                    started.subtract(const Duration(seconds: 2)),
                  )) {
                continue;
              }
              if (_yaNotificado(_claveAdmin, change.doc.id)) continue;

              final userName = data['userName'] as String? ?? 'Usuario';
              final texto =
                  data['ultimoMensaje'] as String? ??
                  'Nuevo mensaje de soporte.';
              LocalNotificationsService.instance.showNotification(
                // Por usuario, no por nombre: `userName.hashCode` hacía que
                // todos los usuarios sin nombre compartieran una sola entrada.
                // El id del doc de `soporte_chats` es el uid, y así coincide
                // con la clave que usa el backend para el mismo aviso.
                id: idNotificacionDe('soporte_chat', change.doc.id),
                title: 'Soporte — $userName',
                body: texto,
                payload: 'admin_hub:1',
                push: AvisoPush('soporte_chat', change.doc.id),
              );
            }
          },
          onError: (Object e, StackTrace st) {
            ErrorReporter.report(e, st, reason: 'SupportAlertsService');
          },
        );
  }

  /// Escucha nuevas emergencias (botón de pánico) de los clientes.
  void _escucharEmergencias() {
    _emergenciasSub?.cancel();
    _emergenciasListenerStarted = DateTime.now();

    _emergenciasSub = FirebaseFirestore.instance
        .collection('emergencias')
        .where('atendido', isEqualTo: false)
        .snapshots()
        .listen(
          (snap) {
            for (final change in snap.docChanges) {
              if (change.type != DocumentChangeType.added) continue;
              final data = change.doc.data();
              if (data == null) continue;

              final ts = data['timestamp'] as Timestamp?;
              final msgTime = ts?.toDate();
              final started = _emergenciasListenerStarted;
              if (msgTime != null &&
                  started != null &&
                  msgTime.isBefore(
                    started.subtract(const Duration(seconds: 2)),
                  )) {
                continue;
              }
              if (_yaNotificado(_claveEmergencias, change.doc.id)) continue;

              final motivos =
                  (data['motivos'] as List?)
                      ?.map((e) => e.toString())
                      .join(', ') ??
                  'Emergencia activada';
              LocalNotificationsService.instance.showNotification(
                id: change.doc.id.hashCode & 0x7fffffff,
                title: '🚨 EMERGENCIA — cliente en peligro',
                body: motivos.isNotEmpty
                    ? motivos
                    : 'Un cliente activó el botón de pánico.',
                channelId: 'taxi_emergencia_channel',
                channelName: 'Emergencias',
                payload: 'admin_hub:0',
                push: AvisoPush('emergencia', change.doc.id),
              );
            }
          },
          onError: (Object e, StackTrace st) {
            ErrorReporter.report(e, st, reason: 'SupportAlertsService');
          },
        );
  }

  void stopWatchingReplies() {
    if (--_watchers > 0) return;
    _userSub?.cancel();
    _userSub = null;
    _currentUserId = null;
  }

  /// Escucha nuevos reportes de conductores enviados por clientes.
  void _escucharReportes() {
    _reportesSub?.cancel();
    _reportesListenerStarted = DateTime.now();

    _reportesSub = FirebaseFirestore.instance
        .collection('reportes')
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots()
        .listen(
          (snap) {
            for (final change in snap.docChanges) {
              if (change.type != DocumentChangeType.added) continue;
              final data = change.doc.data();
              if (data == null) continue;

              final ts = data['createdAt'] as Timestamp?;
              final msgTime = ts?.toDate();
              final started = _reportesListenerStarted;
              if (msgTime != null &&
                  started != null &&
                  msgTime.isBefore(
                    started.subtract(const Duration(seconds: 2)),
                  )) {
                continue;
              }
              if (_yaNotificado(_claveReportes, change.doc.id)) continue;

              final conductor = (data['conductor'] ?? 'conductor').toString();
              final motivos =
                  (data['motivos'] as List?)
                      ?.map((e) => e.toString())
                      .join(', ') ??
                  '';
              LocalNotificationsService.instance.showNotification(
                id: change.doc.id.hashCode & 0x7fffffff,
                title: 'Nuevo reporte — $conductor',
                body: motivos.isNotEmpty
                    ? motivos
                    : 'Reporte enviado por un cliente.',
                payload: 'admin_hub:0',
                push: AvisoPush('reporte', change.doc.id),
              );
            }
          },
          onError: (Object e, StackTrace st) {
            ErrorReporter.report(e, st, reason: 'SupportAlertsService');
          },
        );
  }

  /// Escucha nuevas sugerencias de clientes y conductores.
  void _escucharSugerencias() {
    _sugerenciasSub?.cancel();
    _sugerenciasListenerStarted = DateTime.now();

    _sugerenciasSub = FirebaseFirestore.instance
        .collection('sugerencias')
        .where('visto', isEqualTo: false)
        .snapshots()
        .listen(
          (snap) {
            for (final change in snap.docChanges) {
              if (change.type != DocumentChangeType.added) continue;
              final data = change.doc.data();
              if (data == null) continue;

              final ts = data['creadoEn'] as Timestamp?;
              final msgTime = ts?.toDate();
              final started = _sugerenciasListenerStarted;
              if (msgTime != null &&
                  started != null &&
                  msgTime.isBefore(
                    started.subtract(const Duration(seconds: 2)),
                  )) {
                continue;
              }
              if (_yaNotificado(_claveSugerencias, change.doc.id)) continue;

              final tipo = (data['tipo'] ?? 'usuario').toString();
              final mensaje = (data['mensaje'] ?? '').toString().trim();
              LocalNotificationsService.instance.showNotification(
                id: idNotificacionDe('sugerencia', change.doc.id),
                title: 'Nueva sugerencia — $tipo',
                body: mensaje.isNotEmpty
                    ? mensaje
                    : 'Un usuario envió una sugerencia.',
                payload: 'admin_hub:2',
                push: AvisoPush('sugerencia', change.doc.id),
              );
            }
          },
          onError: (Object e, StackTrace st) {
            ErrorReporter.report(e, st, reason: 'SupportAlertsService');
          },
        );
  }

  /// Clientes y conductores que acaban de enviar sus fotos para validar su identidad
  /// (spec 002): `conductores_estado` en revisión. Sin fotos ni enlaces en el
  /// aviso (RF-39); con la misma clave que el push del servidor, para no
  /// avisar dos veces.
  void _escucharConductores() {
    _conductoresSub?.cancel();
    _conductoresListenerStarted = DateTime.now();

    _conductoresSub = FirebaseFirestore.instance
        .collection('conductores_estado')
        .where('identidad', isEqualTo: 'en_revision')
        .snapshots()
        .listen(
          (snap) {
            for (final change in snap.docChanges) {
              if (change.type != DocumentChangeType.added) continue;
              if (!avisaIdentidad(change.doc.data())) continue;
              final data = change.doc.data()!;
              final envio = data['envio'] as Map;
              final esCliente = data['rolCuenta'] == 'cliente';

              // Los que ya esperaban al abrir el panel están en la lista.
              final ts = envio['enviadoEn'];
              final started = _conductoresListenerStarted;
              if (ts is Timestamp &&
                  started != null &&
                  ts.toDate().isBefore(
                    started.subtract(const Duration(seconds: 2)),
                  )) {
                continue;
              }
              // Por envío: si lo rechazan y envía de nuevo, se avisa otra vez.
              final marca = '${change.doc.id}:${envio['id'] ?? ''}';
              if (_yaNotificado(_claveConductores, marca)) continue;

              LocalNotificationsService.instance.showNotification(
                id: idNotificacionDe('identidad_por_revisar', change.doc.id),
                title: esCliente
                    ? 'Nuevo cliente por validar'
                    : 'Nuevo conductor por validar',
                body:
                    '${esCliente ? 'Un cliente' : 'Un conductor'} envió sus '
                    'fotos para validar su identidad.',
                payload: esCliente
                    ? 'identidad_por_revisar:cliente'
                    : 'identidad_por_revisar',
                push: AvisoPush('identidad_por_revisar', change.doc.id),
              );
            }
          },
          onError: (Object e, StackTrace st) {
            ErrorReporter.report(e, st, reason: 'SupportAlertsService');
          },
        );
  }

  /// Un envío de fotos en revisión, de un cliente o un conductor (004 RF-18).
  static bool avisaIdentidad(Map<String, dynamic>? data) =>
      data?['envio'] is Map;

  void stopWatchingAdmin() {
    _adminSub?.cancel();
    _adminSub = null;
    _reportesSub?.cancel();
    _reportesSub = null;
    _emergenciasSub?.cancel();
    _emergenciasSub = null;
    _conductoresSub?.cancel();
    _conductoresSub = null;
    _sugerenciasSub?.cancel();
    _sugerenciasSub = null;
  }
}
