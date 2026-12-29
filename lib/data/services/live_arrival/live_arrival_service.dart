import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:live_activities/live_activities.dart';
import 'package:live_activities/models/activity_update.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';

/// Llegada del conductor en vivo en el iPhone del cliente: una Live Activity
/// en la pantalla de bloqueo y la Dynamic Island (iOS 16.1+). El widget es el
/// target `RideLiveActivity` de Xcode.
///
/// Con la app abierta se actualiza desde aquí. Dormida o cerrada, la actualiza
/// el servidor (`onLlegadaEnVivo`) con el token que entrega [onToken].
///
/// En Android, o si el usuario apagó las Live Activities, [show] devuelve
/// false y se usa la notificación con barra de siempre.
class LiveArrivalService {
  LiveArrivalService._() : _plugin = LiveActivities(), _isIOS = Platform.isIOS;

  @visibleForTesting
  LiveArrivalService.forTest(this._plugin) : _isIOS = true;

  static final instance = LiveArrivalService._();

  /// El mismo en `Runner` y en `RideLiveActivity` (Signing & Capabilities).
  static const appGroupId = 'group.com.taxiya.app.liveactivity';

  final LiveActivities _plugin;
  final bool _isIOS;
  Future<bool>? _ready;

  /// Tokens que llegan antes de saber de qué viaje son: el plugin empieza a
  /// avisarlos antes de devolver el id de la actividad recién creada.
  final Map<String, String> _pendingTokens = {};
  String? _currentTrip;
  String? _currentSystemId;

  /// Token nuevo (o renovado) para que el servidor actualice la actividad.
  void Function(String tripId, String token)? onToken;

  Future<bool> _ensureReady() => _ready ??= _init();

  Future<bool> _init() async {
    if (!_isIOS) return false;
    try {
      await _plugin.init(appGroupId: appGroupId);
      if (!await _plugin.areActivitiesSupported()) return false;
      _plugin.activityUpdateStream.listen(_onUpdate);
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'LiveArrivalService: iniciar');
      return false;
    }
  }

  void _onUpdate(ActivityUpdate update) {
    if (update is! ActiveActivityUpdate) return;
    // El sistema avisa el token con su propio id, no con el del viaje.
    final trip = _currentTrip;
    if (trip != null && update.activityId == _currentSystemId) {
      onToken?.call(trip, update.activityToken);
    } else {
      _pendingTokens[update.activityId] = update.activityToken;
    }
  }

  /// Crea o actualiza la actividad del viaje. Devuelve false si no se puede
  /// mostrar en este teléfono.
  Future<bool> show({
    required String tripId,
    required String title,
    required String body,
    required double progress,
  }) async {
    if (!await _ensureReady()) return false;
    try {
      // Se revisa cada vez: el usuario puede apagarlas en Ajustes.
      if (!await _plugin.areActivitiesEnabled()) return false;
      final data = <String, dynamic>{
        'title': title,
        'body': body,
        'progress': progress,
        // El widget prefiere estos datos sobre los del servidor mientras sean
        // recientes: la app mide por la ruta y el servidor en línea recta.
        'updatedAt': DateTime.now().millisecondsSinceEpoch / 1000,
      };
      final current = _currentSystemId;
      if (_currentTrip == tripId && current != null) {
        try {
          // El plugin busca la actividad por el id del sistema, no por el
          // nuestro.
          await _plugin.updateActivity(current, data);
          return true;
        } catch (_) {
          // Ya no existe: la cerró el usuario, el sistema o un push. Sin
          // olvidarla, el resto del viaje saldría sin barra.
          _currentTrip = null;
          _currentSystemId = null;
        }
      }
      // iOS solo deja crearla con la app a la vista.
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
        return false;
      }
      // También las que quedaron de antes de cerrar la app.
      await _plugin.endAllActivities();
      _pendingTokens.clear();
      final systemId = await _plugin.createActivity(tripId, data);
      if (systemId == null) return false;
      _currentTrip = tripId;
      _currentSystemId = systemId;
      final early = _pendingTokens.remove(systemId);
      if (early != null) onToken?.call(tripId, early);
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'LiveArrivalService: mostrar');
      return false;
    }
  }

  /// Quita la actividad: subió, se canceló o se quedó sin respuesta.
  Future<void> end() async {
    // Se llama en cada avance hacia el destino: sin actividad, nada que quitar.
    if (!_isIOS || _ready == null || _currentSystemId == null) return;
    try {
      await _plugin.endAllActivities();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'LiveArrivalService: terminar');
    }
    _currentTrip = null;
    _currentSystemId = null;
    _pendingTokens.clear();
  }
}
