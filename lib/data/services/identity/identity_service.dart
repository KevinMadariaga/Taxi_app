import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:taxi_app/data/services/driver_status/driver_status_firestore_service.dart';
import 'package:taxi_app/data/services/firestore_fields.dart';
import 'package:taxi_app/data/services/functions/callable.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// Sube [bytes] a [path] de Storage.
typedef UploadFile = Future<void> Function(String path, Uint8List bytes);

/// URL de descarga de [path] en Storage.
typedef DownloadUrl = Future<String> Function(String path);

/// Validación de identidad del conductor (spec 002): capturas en
/// `validaciones/{uid}/{envioId}/`, las funciones `identidad*` y, para el
/// administrador, los envíos en revisión y sus decisiones. El estado lo
/// escribe solo el servidor; el del conductor se lee en `DriverStatus`.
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

  // --- Conductor ---

  /// Autorización expresa con la versión del texto que leyó (RF-8).
  Future<void> consent(String version) =>
      _invoke('identidadAutorizar', {'version': version});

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
    final submissionId = _newSubmissionId();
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

  /// De la más antigua a la más reciente (RF-15; índice `identidad` +
  /// `envio.enviadoEn` en `firestore.indexes.json`).
  Stream<List<IdentityReview>> watchPending() => _statuses
      .where('identidad', isEqualTo: 'en_revision')
      .orderBy('envio.enviadoEn')
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs)
            ?IdentityReview.of(
              d.id,
              DriverStatusFirestoreService.parse(d.data()),
            ),
        ],
      );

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
    final reference = review.submission.referencePath;
    final proposed = reference == null ? null : _orNull(url(reference));
    try {
      final captures = await Future.wait(
        review.submission.capturePaths.map(url),
      ).timeout(_photosTimeout);
      return (proposed: await proposed, captures: captures);
    } on Exception {
      throw const AppException(
        'No se pudieron cargar las fotos. Intenta de nuevo.',
      );
    }
  }

  Future<void> approve({
    required String driverId,
    required String submissionId,
  }) => _invoke('identidadDecidir', {
    'conductorId': driverId,
    'envioId': submissionId,
    'decision': 'aprobar',
  });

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
    return _invoke('identidadDecidir', {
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

  /// Cumple `^[A-Za-z0-9_-]{1,64}$` de `functions/identidad.js`.
  static String _newSubmissionId() =>
      '${DateTime.now().millisecondsSinceEpoch}_'
      '${_random.nextInt(1 << 32).toRadixString(36)}';

  /// Los rechazos propios (`failed-precondition`, `invalid-argument`) ya traen
  /// su mensaje en español (`MENSAJES_IDENTIDAD` de `functions/index.js`).
  Future<void> _invoke(String name, Map<String, Object?> data) =>
      invokeFunction(
        _call,
        name,
        data,
        fallback: 'Algo salió mal. Intenta de nuevo.',
      );

  static Future<void> _uploadFirebase(String path, Uint8List bytes) async {
    await FirebaseStorage.instance
        .ref(path)
        .putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
  }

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
  );
}
