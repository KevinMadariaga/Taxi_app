import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:taxi_app/data/services/driver_status/driver_status_firestore_service.dart';
import 'package:taxi_app/data/services/firestore_fields.dart';
import 'package:taxi_app/data/services/functions/callable.dart';
import 'package:taxi_app/data/services/storage/photo_upload.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// Sube [bytes] a [path] de Storage.
typedef UploadFile = Future<void> Function(String path, Uint8List bytes);

/// URL de descarga de [path] en Storage.
typedef DownloadUrl = Future<String> Function(String path);

/// Validación de identidad de clientes y conductores (specs 002 y 004):
/// capturas en `validaciones/{uid}/{envioId}/`, las funciones `identidad*`,
/// la llave `config/clientes` y, para el administrador, los envíos en
/// revisión, los registros sin fotos y sus decisiones. El estado lo escribe
/// solo el servidor; el de la cuenta se lee en `DriverStatus`.
class IdentityService {
  IdentityService({
    FirebaseFirestore? firestore,
    CallFunction? call,
    UploadFile? upload,
    DownloadUrl? downloadUrl,
  }) : _firestore = firestore,
       _call = call,
       _upload = upload,
       _downloadUrl = downloadUrl;

  final FirebaseFirestore? _firestore;
  final CallFunction? _call;
  final UploadFile? _upload;
  final DownloadUrl? _downloadUrl;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _statuses =>
      _db.collection('conductores_estado');

  // --- Cliente o conductor ---

  /// Autorización expresa con la versión del texto que leyó (RF-8).
  Future<void> consent(String version) =>
      _invoke('identidadAutorizar', {'version': version});

  /// `config/clientes.exigirIdentidad` (004 RF-1); sin documento, apagada.
  Stream<bool> watchClientRequirement() => _db
      .collection('config')
      .doc('clientes')
      .snapshots()
      .map((doc) => doc.data()?['exigirIdentidad'] == true);

  /// Sube las 3 capturas como `1.jpg`, `2.jpg` y `3.jpg` y pide la revisión
  /// (RF-13). Cada envío usa un id nuevo: `storage.rules` deja crear cada
  /// archivo una sola vez, así que reintentar con el mismo id fallaría; las
  /// carpetas de envíos sin terminar las borra el servidor.
  Future<void> submit({
    required String uid,
    required List<Uint8List> captures,
  }) async {
    if (captures.length != 3) {
      throw const AppException('Faltan fotos. Tómalas de nuevo.');
    }
    if (captures.any((c) => c.length >= _maxBytes)) {
      throw const AppException('Una foto es muy pesada. Tómala de nuevo.');
    }
    final submissionId = newSubmissionId();
    try {
      for (var i = 0; i < captures.length; i++) {
        await (_upload ?? _uploadFirebase)(
          'validaciones/$uid/$submissionId/${i + 1}.jpg',
          captures[i],
        ).timeout(const Duration(seconds: 60));
      }
    } on Exception {
      throw const AppException(
        'No se pudieron subir las fotos. Revisa tu conexión e intenta de nuevo.',
      );
    }
    await _invoke('identidadEnviar', {'envioId': submissionId});
  }

  /// Retira la autorización: el servidor borra las capturas (RF-37).
  Future<void> withdraw() => _invoke('identidadRetirarAutorizacion', const {});

  // --- Administrador ---

  /// Envíos de fotos, registros sin fotos y tarjetas sueltas juntos, del más
  /// antiguo al más reciente (RF-15, 004 RF-17, RF-33 y D-27). Tres consultas
  /// (las dos primeras con sus índices de `firestore.indexes.json`, la de
  /// `tarjetaSueltaDesde` con el automático); se juntan aquí.
  Stream<List<IdentityReview>> watchPending() {
    final photos = _statuses
        .where('identidad', isEqualTo: 'en_revision')
        .orderBy('envio.enviadoEn')
        .snapshots();
    final registrations = _statuses
        .where('registro.pendiente', isEqualTo: true)
        .where('identidad', isEqualTo: 'validada')
        .orderBy('registro.enviadoEn')
        .snapshots();
    final cards = _statuses.orderBy('tarjetaSueltaDesde').snapshots();
    return _combine([photos, registrations, cards]).map((snaps) {
      final old = DateTime.fromMillisecondsSinceEpoch(0);
      final [a, b, c] = snaps;
      return [
        for (final d in a.docs)
          ?IdentityReview.of(
            d.id,
            DriverStatusFirestoreService.parse(d.data()),
          ),
        for (final d in b.docs)
          ?IdentityReview.registrationOf(
            d.id,
            DriverStatusFirestoreService.parse(d.data()),
          ),
        for (final d in c.docs)
          ...IdentityReview.cardsOf(
            d.id,
            DriverStatusFirestoreService.parse(d.data()),
          ),
      ]..sort((x, y) => (x.submittedAt ?? old).compareTo(y.submittedAt ?? old));
    });
  }

  /// De la más reciente a la más vieja (RF-16, RF-23).
  Stream<List<IdentityDecision>> watchDecisions(String driverId) => _statuses
      .doc(driverId)
      .collection('decisiones')
      .orderBy('en', descending: true)
      .snapshots()
      .map((snap) => [for (final d in snap.docs) _decision(d.data())]);

  /// URLs de `referencia.jpg` y de las 3 capturas, pedidas a la vez (solo un
  /// administrador puede leerlas). Si falla la referencia, las capturas igual
  /// se muestran: queda la foto del perfil como respaldo.
  Future<ReviewPhotoUrls> photoUrls(IdentityReview review) async {
    final url = _downloadUrl ?? _downloadUrlFirebase;
    final reference = review.submission?.referencePath;
    final proposed = reference == null ? null : _orNull(url(reference));
    try {
      final captures = await Future.wait(
        (review.submission?.capturePaths ?? const <String>[]).map(url),
      ).timeout(_photosTimeout);
      return (proposed: await proposed, captures: captures);
    } on Exception {
      throw const AppException(
        'No se pudieron cargar las fotos. Intenta de nuevo.',
      );
    }
  }

  /// Enlaces del frente y el reverso de [card] (solo un administrador puede
  /// leerlas).
  Future<CardPhotoUrls> cardPhotoUrls(VehicleCard card) async {
    final front = card.frontPath;
    final back = card.backPath;
    final url = _downloadUrl ?? _downloadUrlFirebase;
    try {
      if (front == null || back == null) throw const FormatException();
      final [f, b] = await Future.wait([
        url(front),
        url(back),
      ]).timeout(_photosTimeout);
      return (front: f, back: b);
    } on Exception {
      throw const AppException(
        'No se pudieron cargar las fotos. Intenta de nuevo.',
      );
    }
  }

  /// [seenRole]: el rol que veía el administrador (D-16). [cardSeen]: el
  /// `envioId` de la tarjeta que mostró la revisión (D-19); sin él no se
  /// aprueba ninguna tarjeta. Devuelve el rol al decidir y si quedó activado.
  Future<IdentityApproval> approve({
    required String driverId,
    required String submissionId,
    required AccountRole seenRole,
  }) async {
    final res = await _invoke('identidadDecidir', {
      'conductorId': driverId,
      'envioId': submissionId,
      'decision': 'aprobar',
      'rolVisto': _roleName(seenRole),
      // El registro de conductor se decide aparte (`registroDecidir`).
      'separado': true,
    });
    final data = res is Map ? res : const {};
    return IdentityApproval(
      identity: DriverStatusFirestoreService.identityState(data['identidad']),
      role: data['rol'] == 'cliente' ? AccountRole.client : AccountRole.driver,
      activated: data['activado'] == true,
      registrationPending: data['registroPendiente'] == true,
    );
  }

  /// [byPhotos]: por las fotos (gasta un intento); si no, por los datos, el
  /// vehículo o la placa (RF-19).
  Future<void> reject({
    required String driverId,
    required String submissionId,
    required bool byPhotos,
    required String reason,
  }) async {
    final motivo = reason.trim();
    if (motivo.isEmpty) {
      throw const AppException('Escribe el motivo del rechazo.');
    }
    await _invoke('identidadDecidir', {
      'conductorId': driverId,
      'envioId': submissionId,
      'decision': 'rechazar',
      'tipo': byPhotos ? 'fotos' : 'datos',
      'motivo': motivo,
    });
  }

  /// 3 intentos nuevos, sin aprobar (RF-22).
  Future<void> unlock(String driverId) =>
      _invoke('identidadDesbloquear', {'conductorId': driverId});

  /// Registro sin fotos (004 RF-33): activa como conductor. [cardSeen]: como
  /// en [approve].
  Future<void> approveRegistration(
    String uid, {
    String? cardSeen,
    Vehicle? vehicleSeen,
  }) => _invoke('registroDecidir', {
    'uid': uid,
    'decision': 'aprobar',
    'tarjetaVista': ?cardSeen,
    'vehiculoVisto': ?_seen(vehicleSeen),
  });

  /// La foto y el modelo que mostró la revisión: si el conductor ya los
  /// cambió, el servidor no decide (`exigirVisto` de `functions/tarjetas.js`).
  static Map<String, dynamic>? _seen(Vehicle? vehicle) => vehicle == null
      ? null
      : {'foto': vehicle.photoUrl, 'modelo': vehicle.model};

  /// Tarjeta suelta (004 RF-38): vale la primera decisión.
  Future<void> approveCard({
    Vehicle? vehicleSeen,
    required String uid,
    required String type,
    required String submissionId,
  }) => _invoke('tarjetaDecidir', {
    'uid': uid,
    'tipo': type,
    'envioId': submissionId,
    'decision': 'aprobar',
    'vehiculoVisto': ?_seen(vehicleSeen),
  });

  /// Exige [reason]; el servidor borra sus fotos y, por el vehículo ([part]),
  /// también la foto, el modelo y el color.
  Future<void> rejectCard({
    Vehicle? vehicleSeen,
    required String uid,
    required String type,
    required String submissionId,
    required String reason,
    required RejectedPart part,
  }) async {
    final motivo = reason.trim();
    if (motivo.isEmpty) {
      throw const AppException('Escribe el motivo del rechazo.');
    }
    await _invoke('tarjetaDecidir', {
      'uid': uid,
      'tipo': type,
      'envioId': submissionId,
      'decision': 'rechazar',
      'parte': part.key,
      'vehiculoVisto': ?_seen(vehicleSeen),
      'motivo': motivo,
    });
  }

  /// Por los datos, el vehículo o la placa; sin gastar intento.
  Future<void> rejectRegistration(
    String uid, {
    Vehicle? vehicleSeen,
    required String reason,
    required RejectedPart part,
  }) async {
    final motivo = reason.trim();
    if (motivo.isEmpty) {
      throw const AppException('Escribe el motivo del rechazo.');
    }
    await _invoke('registroDecidir', {
      'uid': uid,
      'decision': 'rechazar',
      'parte': part.key,
      'vehiculoVisto': ?_seen(vehicleSeen),
      'motivo': motivo,
    });
  }

  /// Enciende o apaga la exigencia a clientes; solo la escribe la función
  /// (004 RF-2).
  Future<void> setClientRequirement(bool on) =>
      _invoke('cambiarExigenciaClientes', {'encender': on});

  // --- Interno ---

  static const _photosTimeout = Duration(seconds: 30);

  static Future<String?> _orNull(Future<String> url) async {
    try {
      return await url.timeout(_photosTimeout);
    } on Exception {
      return null;
    }
  }

  // Igual que `storage.rules`.
  static const _maxBytes = 5 * 1024 * 1024;

  static final _random = Random.secure();

  /// Cumple `^[A-Za-z0-9_-]{1,64}$` de `functions/identidad.js` (también lo
  /// usan las tarjetas).
  static String newSubmissionId() =>
      '${DateTime.now().millisecondsSinceEpoch}_'
      '${_random.nextInt(1 << 32).toRadixString(36)}';

  /// Los rechazos propios (`failed-precondition`, `invalid-argument`) ya traen
  /// su mensaje en español (`MENSAJES_IDENTIDAD` de `functions/index.js`).
  Future<Object?> _invoke(String name, Map<String, Object?> data) =>
      invokeFunction(
        _call,
        name,
        data,
        fallback: 'Algo salió mal. Intenta de nuevo.',
      );

  static String _roleName(AccountRole role) => switch (role) {
    AccountRole.client => 'cliente',
    AccountRole.driver => 'conductor',
  };

  /// Emite cuando todas ya llegaron, y después con cada cambio.
  static Stream<List<T>> _combine<T>(List<Stream<T>> streams) {
    late StreamController<List<T>> out;
    final subs = <StreamSubscription<T>>[];
    final latest = List<T?>.filled(streams.length, null);
    out = StreamController<List<T>>(
      onListen: () {
        for (var i = 0; i < streams.length; i++) {
          subs.add(
            streams[i].listen((v) {
              latest[i] = v;
              if (!latest.contains(null)) out.add(List<T>.from(latest));
            }, onError: out.addError),
          );
        }
      },
      onCancel: () => Future.wait(subs.map((s) => s.cancel())),
    );
    return out.stream;
  }

  // Suficiente para comparar la cara.
  static Future<void> _uploadFirebase(String path, Uint8List bytes) =>
      uploadPhoto(path, bytes, shortSide: 720, maxBytes: 100 * 1024);

  static Future<String> _downloadUrlFirebase(String path) =>
      FirebaseStorage.instance.ref(path).getDownloadURL();

  static IdentityDecision _decision(Map<String, dynamic> d) => IdentityDecision(
    type: switch (d['decision']) {
      'aprobar' => IdentityDecisionType.approved,
      'desbloquear' => IdentityDecisionType.unlocked,
      _ when d['tipo'] == 'fotos' => IdentityDecisionType.rejectedPhotos,
      _ => IdentityDecisionType.rejectedData,
    },
    reason: stringField(d['motivo']),
    at: dateField(d['en']),
    isIdentity: d['tipo'] != 'registro' && d['tipo'] != 'tarjeta',
  );
}
