import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:taxi_app/data/services/functions/callable.dart';
import 'package:taxi_app/data/services/identity/identity_service.dart';
import 'package:taxi_app/data/services/storage/photo_upload.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// Envío de la tarjeta de propiedad (004 D-23): sube `frente.jpg` y
/// `reverso.jpg` a `tarjetas/{uid}/{envioId}/` y llama a `tarjetaEnviar`,
/// que escribe perfil, registro y tarjeta en una transacción. Las decisiones
/// del administrador van en `IdentityService` y la exigencia en
/// `DriverStatusFirestoreService`.
class VehicleCardService {
  VehicleCardService({CallFunction? call, UploadFile? upload})
    : _call = call,
      _upload = upload;

  final CallFunction? _call;
  final UploadFile? _upload;

  /// Envío con fotos que no salió bien, por cada juego de fotos: el
  /// reintento usa su mismo `envioId` (el servidor trata el repetido como
  /// el mismo) sin volver a subir lo que ya subió, porque Storage deja crear
  /// cada archivo una sola vez.
  final _pending = Expando<_Pending>();

  // Igual que `storage.rules`.
  static const _maxBytes = 5 * 1024 * 1024;

  /// [photos] o, en "Ser conductor", [reuseId]: el `envioId` de la tarjeta
  /// suelta o aprobada de ese tipo con la misma placa (sin subir nada).
  /// [vehicle] con [photoUrl] ya subida: vehículo nuevo o placa nueva (con
  /// [inUse]) o "Ser conductor" ([registration]). Sin [vehicle]: la tarjeta
  /// del vehículo que ya tiene (RF-41). Fotos nuevas, otro [type] u otra
  /// placa usan un id nuevo; el reintento de las mismas, el mismo.
  Future<void> submit({
    required String uid,
    required String type,
    CardPhotos? photos,
    String? reuseId,
    VehicleChanges? vehicle,
    String photoUrl = '',
    bool registration = false,
    bool inUse = false,
  }) async {
    final String submissionId;
    if (photos != null) {
      if (photos.front.length >= _maxBytes || photos.back.length >= _maxBytes) {
        throw const CardPhotosRejectedException(
          'Una foto es muy pesada. Tómala de nuevo.',
        );
      }
      final key =
          '$type/${vehicle?.plate.replaceAll(RegExp(r'\s'), '').toUpperCase()}';
      final previous = _pending[photos];
      final pending = previous != null && previous.key == key
          ? previous
          : _Pending(key, IdentityService.newSubmissionId());
      _pending[photos] = pending;
      submissionId = pending.id;
      try {
        for (final (name, bytes) in [
          ('frente', photos.front),
          ('reverso', photos.back),
        ]) {
          if (pending.uploaded.contains(name)) continue;
          try {
            await (_upload ?? _uploadFirebase)(
              'tarjetas/$uid/$submissionId/$name.jpg',
              bytes,
            ).timeout(const Duration(seconds: 60));
          } on Exception catch (e) {
            // Ya intentado y ahora con permiso denegado: subió sin que llegara
            // la respuesta. `tarjetaEnviar` comprueba que esté. Otro fallo (sin
            // red) se reintenta: seguir sin esa foto haría perder las dos.
            final retried = !pending.tried.add(name);
            if (retried && e is FirebaseException && e.code == 'unauthorized') {
              continue;
            }
            rethrow;
          }
          pending.uploaded.add(name);
        }
      } on Exception {
        throw const AppException(
          'No se pudieron subir las fotos. Revisa tu conexión e intenta de nuevo.',
        );
      }
    } else if (reuseId != null) {
      submissionId = reuseId;
    } else {
      throw const AppException(
        'Toma las dos fotos de la tarjeta de propiedad.',
      );
    }
    await invokeFunction(
      _call,
      'tarjetaEnviar',
      {
        'envioId': submissionId,
        'tipo': type,
        'registro': registration,
        'enUso': inUse,
        if (vehicle != null)
          'vehiculo': {
            'placa': vehicle.plate.trim().toUpperCase(),
            'modelo': vehicle.model.trim(),
            'color': vehicle.color.trim(),
            'foto': photoUrl,
          },
      },
      fallback: 'No se pudo enviar la tarjeta. Intenta de nuevo.',
      mapError: (e) => switch (e.details) {
        {'motivo': 'tarjeta_cambiada'} => const CardChangedException(),
        {'motivo': 'sin_tarjeta'} => CardPhotosRejectedException(
          e.message ?? 'Toma las dos fotos de la tarjeta de propiedad.',
        ),
        _ => null,
      },
    );
    if (photos != null) _pending[photos] = null;
  }

  // Más grande que las otras fotos: deben leerse la placa y los datos.
  static Future<void> _uploadFirebase(String path, Uint8List bytes) =>
      uploadPhoto(path, bytes, shortSide: 1000, maxBytes: 200 * 1024);
}

class _Pending {
  _Pending(this.key, this.id);

  final String key;
  final String id;
  final uploaded = <String>{};
  final tried = <String>{};
}
