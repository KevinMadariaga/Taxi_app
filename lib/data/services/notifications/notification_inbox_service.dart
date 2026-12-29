import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/domain/models/inbox_notification.dart';

/// Bandeja de la campana: cada push que llega al teléfono (primer plano,
/// segundo plano o al tocarlo) queda acá, para comprobar que llegó aunque se
/// haya descartado de la barra del sistema.
///
/// Vive en SharedPreferences porque el handler de background de FCM corre en
/// otro isolate: [save] es estático y relee antes de escribir, y la
/// instancia del isolate principal relee al volver la app a primer plano.
class NotificationInboxService {
  NotificationInboxService._() {
    AppLifecycleListener(onResume: load);
  }

  static final NotificationInboxService instance = NotificationInboxService._();

  static const String _key = 'bandeja_notificaciones';
  static const int _max = 50;

  /// Más reciente primero.
  final ValueNotifier<List<InboxNotification>> items = ValueNotifier(const []);

  int get unread => items.value.where((a) => !a.read).length;

  /// Cancelado con conductor asignado, antes de ir en ruta.
  static const String tripCancelledType = 'viaje_cancelado';

  /// Lo único que llega a la campana: lo que el usuario querría revisar
  /// después. Solicitudes, los demás estados del viaje, chat del viaje y demás ya se
  /// atendieron en su pantalla y solo llenaban la lista. Lo que publica el
  /// administrador (`promo`: promociones y mensajes) tampoco.
  static const Set<String> visibleTypes = {
    tripCancelledType,
    'soporte_chat_respuesta', // soporte le respondió (quejas, reportes)
    'soporte_chat', // admin: mensaje nuevo de un usuario a soporte
    'reporte', // admin: reporte o queja nueva
    // Le falta terminar su registro (`functions/recordatorios.js`).
    'completar_perfil',
    'completar_conductor',
    'completar_fotos',
    // Lo que decidió el administrador, en modo cliente o conductor.
    'identidad_aprobada',
    'identidad_rechazada',
    'identidad_desbloqueada',
    'identidad_registro_aprobado',
    'identidad_registro_rechazado',
    'identidad_tarjeta_aprobada',
    'identidad_tarjeta_rechazada',
  };

  /// Guarda un push desde cualquier isolate. Repetir el mismo [id] (p. ej. el
  /// mismo mensaje visto al llegar y al tocarlo) no lo duplica.
  static Future<void> save({
    required String id,
    required String title,
    required String body,
    required String type,
    String entity = '',
    DateTime? date,
  }) async {
    if (!visibleTypes.contains(type)) return;
    if (title.trim().isEmpty && body.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final lista = _read(prefs);
    if (lista.any((a) => a.id == id)) return;
    lista.insert(
      0,
      InboxNotification(
        id: id,
        title: title,
        body: body,
        type: type,
        entity: entity,
        date: date ?? DateTime.now(),
      ),
    );
    await _write(prefs, lista.take(_max).toList());
  }

  /// Relee lo que haya guardado cualquier isolate.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    items.value = _read(prefs);
  }

  Future<void> markAllRead() async {
    if (unread == 0) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final lista = _read(prefs).map((a) => a.asRead()).toList();
    await _write(prefs, lista);
    items.value = lista;
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    items.value = const [];
  }

  static List<InboxNotification> _read(SharedPreferences prefs) {
    try {
      final crudo = jsonDecode(prefs.getString(_key) ?? '[]');
      if (crudo is! List) return [];
      // Filtra también al leer: lo guardado antes de este filtro se va solo.
      return crudo
          .map(InboxNotification.fromJson)
          .whereType<InboxNotification>()
          .where((a) => visibleTypes.contains(a.type))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(
    SharedPreferences prefs,
    List<InboxNotification> lista,
  ) => prefs.setString(_key, jsonEncode(lista.map((a) => a.toJson()).toList()));
}
