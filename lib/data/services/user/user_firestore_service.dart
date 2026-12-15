import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/core/services/conectividad_service.dart';
import 'package:taxi_app/core/utils/calificacion_conductor.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/utils/network_error_helper.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/user_snapshot.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// Lectura y escritura de `usuarios/{uid}`.
///
/// Las claves de Firestore siguen en español (`nombre`, `apellido`, `foto`…):
/// las usan las apps instaladas, las reglas y las Cloud Functions, y NO se
/// renombran.
class UserFirestoreService {
  UserFirestoreService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _firestore.collection('usuarios').doc(uid);

  Future<AppUser?> getById(String uid) async {
    final doc = await _doc(uid).get();
    if (!doc.exists) return null;
    return fromMap(uid, doc.data() ?? const {});
  }

  /// Lectura al abrir la app.
  ///
  /// Si ya se sabe que no hay red, ni se intenta: Firestore sin red es
  /// ambiguo (puede responder desde una caché parcial sin lanzar error).
  Future<UserSnapshot> getForStartup(String uid) async {
    if (!await ConectividadService.instance.hayConexion()) {
      throw const NoConnectionException();
    }
    try {
      final doc = await _doc(uid).get();
      return UserSnapshot(
        user: doc.exists ? fromMap(uid, doc.data() ?? const {}) : null,
        confirmedByServer: !doc.metadata.isFromCache,
      );
    } catch (e, st) {
      if (esErrorDeConexion(e)) throw const NoConnectionException();
      // Permisos, Firestore caído: el arranque sigue con la caché, pero
      // queda registrado (antes lo hacía `initial_screen_resolver`).
      ErrorReporter.report(e, st, reason: 'user_firestore_service_startup');
      rethrow;
    }
  }

  /// Devuelve el perfil de quien acaba de iniciar sesión con Google o Apple,
  /// y lo crea como cliente si la cuenta es nueva.
  Future<AppUser> ensureClientProfile({
    required String uid,
    required String? displayName,
    required String? email,
  }) async {
    final ref = _doc(uid);

    // Siempre del servidor. En una instalación nueva `FcmService` guarda
    // `{fcmToken}` con merge apenas hay sesión, y un `get()` normal podía
    // devolver esa vista local (solo el token, como escritura pendiente): la
    // cuenta real parecía nueva y se le escribía `foto: ''` e
    // `isProfileComplete: false` encima, mandándola a completar perfil.
    final DocumentSnapshot<Map<String, dynamic>> doc;
    try {
      doc = await ref.get(const GetOptions(source: Source.server));
    } on FirebaseException catch (e) {
      // No pisar ni duplicar una cuenta real por no poder verificarla.
      throw AppException(
        'No se pudo verificar tu cuenta por falta de conexión. '
        'Verifica tu conexión e intenta de nuevo. (${e.code})',
      );
    }

    if (doc.exists && hasProfile(doc.data())) {
      final existing = fromMap(uid, doc.data() ?? const {});
      final patch = <String, dynamic>{};
      if ((existing.email ?? '').isEmpty && (email ?? '').trim().isNotEmpty) {
        patch['email'] = email!.trim();
      }
      // Completa nombre y apellido si quedaron vacíos en un intento previo
      // (Apple solo entrega el nombre la primera vez que autoriza la app).
      final name = (displayName ?? '').trim();
      if (existing.firstName.isEmpty && name.isNotEmpty) {
        final parts = name.split(RegExp(r'\s+'));
        patch['nombre'] = parts.first;
        if (parts.length > 1) patch['apellido'] = parts.sublist(1).join(' ');
      }
      if (patch.isNotEmpty) {
        // Sin `rol` en el patch a propósito: antes se forzaba 'cliente' y un
        // admin o conductor dado de alta a mano en consola perdía su rol en
        // el primer login con Google o Apple. `merge: true` deja intacto
        // todo lo que no está en el patch, y `firestore.rules` permite este
        // update tal cual.
        await ref.set(patch, SetOptions(merge: true));
      }
      return (await getById(uid)) ?? existing;
    }

    // Confirmado con el servidor: alta nueva. El `displayName` del proveedor
    // se parte en nombre y apellido.
    final name = (displayName ?? '').trim();
    final parts = name.isEmpty ? <String>[] : name.split(RegExp(r'\s+'));
    final firstName = parts.isNotEmpty ? parts.first : '';
    final lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    final cleanEmail = (email ?? '').trim();

    final payload = <String, dynamic>{
      'id': uid,
      'uid': uid,
      'nombre': firstName,
      'apellido': lastName,
      'telefono': '',
      'foto': '',
      'rol': UserRole.client.value,
      'email': cleanEmail,
      'isProfileComplete': false,
      'createdAt': FieldValue.serverTimestamp(),
    };

    // En transacción: relee del servidor y solo escribe si sigue sin perfil,
    // así no se pisa nada que cambió entre la lectura y la escritura (otro
    // dispositivo, el token FCM). `update` conserva `fcmToken`.
    await _firestore.runTransaction((tx) async {
      final current = await tx.get(ref);
      if (current.exists && hasProfile(current.data())) return;
      if (current.exists) {
        tx.update(ref, payload);
      } else {
        tx.set(ref, payload);
      }
    });

    return (await getById(uid)) ??
        AppUser(
          id: uid,
          firstName: firstName,
          lastName: lastName,
          phone: '',
          photoUrl: '',
          role: UserRole.client,
          email: cleanEmail.isEmpty ? null : cleanEmail,
          isProfileComplete: false,
          isDisabled: false,
          createdAt: DateTime.now(),
        );
  }

  Future<void> completeClientProfile({
    required String uid,
    required String firstName,
    required String lastName,
    required String phone,
    required String photoUrl,
    String? email,
  }) {
    final cleanEmail = (email ?? '').trim();
    return _doc(uid).set({
      'id': uid,
      'uid': uid,
      'nombre': firstName.trim(),
      'apellido': lastName.trim(),
      'telefono': phone.trim(),
      'foto': photoUrl.trim(),
      'fotoUrl': FieldValue.delete(),
      if (cleanEmail.isNotEmpty) 'email': cleanEmail,
      'rol': UserRole.client.value,
      'isProfileComplete': true,
      // Desde aquí cuenta como "Nuevo" en el panel admin y se avisa al admin
      // (Cloud Function `onNuevoClienteRegistrado`).
      'perfilCompletadoAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Última ubicación conocida del cliente (`usuarios/{uid}.ubicacion`).
  ///
  /// Sin `await` en la UI: sin red, el `set()` no completa hasta que vuelve
  /// la conexión (Firestore la encola y la envía sola).
  Future<void> updateLocation(String uid, Coordinates position) =>
      _doc(uid).set({
        'ubicacion': {
          'lat': position.latitude,
          'lng': position.longitude,
          'lastUpdated': FieldValue.serverTimestamp(),
        },
      }, SetOptions(merge: true));

  /// Perfil del conductor en vivo. Salta el documento que solo trae el token
  /// FCM (ver [hasProfile]): leído como perfil, parecía un conductor sin
  /// membresía que la activaba un instante después.
  Stream<DriverProfile> watchDriver(String uid) => _doc(uid)
      .snapshots()
      .where((doc) => hasProfile(doc.data()))
      .map((doc) => driverFromMap(uid, doc.data() ?? const {}));

  static DriverProfile driverFromMap(String uid, Map<String, dynamic> data) {
    String? text(List<String> keys) {
      for (final key in keys) {
        final value = '${data[key] ?? ''}'.trim();
        if (value.isNotEmpty) return value;
      }
      return null;
    }

    final expires = data['membresiaVence'];
    final rating = resolverCalificacionConductor(data, const []);
    final firstName = text(['nombre']);
    return DriverProfile(
      id: uid,
      name: firstName == null
          ? ''
          : [
              firstName,
              ?text(['apellido']),
            ].join(' '),
      photoUrl: text(['foto', 'fotoUrl', 'photoUrl']),
      plate: text(['placa']),
      vehiclePhotoUrl: text(['fotoVehiculo', 'vehiclePhotoUrl']),
      vehicleType: text(['tipoVehiculo'])?.toLowerCase(),
      vehicleModel: text(['modeloVehiculo']) ?? '',
      vehicleColor: text(['colorVehiculo']) ?? '',
      isConnected: data['disponible'] == true || data['conectado'] == true,
      membershipActive: text(['membresia'])?.toLowerCase() == 'activa',
      membershipExpiresAt: expires is Timestamp ? expires.toDate() : null,
      rating: rating.promedio,
      ratingCount: rating.total,
    );
  }

  /// En transacción y no con `set`: sin red una transacción falla y se puede
  /// avisar; un `set` queda en cola y el botón se quedaba cargando.
  Future<void> setDriverAvailable(String uid, bool available) =>
      _firestore.runTransaction((tx) async {
        final ref = _doc(uid);
        final exists = (await tx.get(ref)).exists;
        final changes = {
          'uid': uid,
          'rol': UserRole.driver.value,
          'tipoUsuario': UserRole.driver.value,
          'disponible': available,
        };
        exists ? tx.update(ref, changes) : tx.set(ref, changes);
      });

  /// Igual que una revocación del admin: queda inactivo de inmediato.
  Future<void> expireMembership(String uid) => _doc(uid).set({
    'membresia': '',
    'servicioActivo': false,
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  /// No toca `solicitudConductor`: si pidió activar el servicio, el admin la
  /// tiene que seguir viendo.
  Future<void> switchToClient(String uid) => _doc(uid).set({
    'rol': UserRole.client.value,
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  /// Convierte el documento de `usuarios` en [AppUser]. Única conversión.
  static AppUser fromMap(String uid, Map<String, dynamic> data) {
    String text(String key) => (data[key] ?? '').toString().trim();
    final created = data['createdAt'] ?? data['fechaRegistro'];
    final email = text('email');
    return AppUser(
      id: uid,
      firstName: text('nombre'),
      lastName: text('apellido'),
      phone: text('telefono'),
      photoUrl: (data['fotoUrl'] ?? data['foto'] ?? '').toString().trim(),
      role: parseRole(data),
      email: email.isEmpty ? null : email,
      isProfileComplete: data['isProfileComplete'] == true,
      isDisabled: data['deshabilitado'] == true,
      createdAt: switch (created) {
        Timestamp() => created.toDate(),
        DateTime() => created,
        _ => DateTime.now(),
      },
    );
  }

  /// `rol` (o `role`) es la fuente de verdad, igual que `isAdminRole()` de
  /// `firestore.rules`. Solo si está vacío o trae un valor desconocido se
  /// mira `tipoUsuario` (alias legacy del alta de conductor); si tampoco
  /// sirve, cliente (el de menor privilegio).
  static UserRole parseRole(Map<String, dynamic> data) {
    String clean(Object? v) => (v ?? '').toString().trim().toLowerCase();
    return switch (clean(data['rol'] ?? data['role'])) {
      'admin' || 'administrador' => UserRole.admin,
      'conductor' => UserRole.driver,
      'cliente' => UserRole.client,
      _ =>
        clean(data['tipoUsuario']) == 'conductor'
            ? UserRole.driver
            : UserRole.client,
    };
  }

  /// Si el doc ya es un perfil y no solo el `fcmToken` que guarda
  /// `FcmService` al iniciar sesión, a veces antes que el perfil.
  ///
  /// Basta una señal de cuenta real (rol, perfil completo, teléfono o foto):
  /// tratar como nueva a una cuenta vieja sin `rol` la reescribiría con
  /// `telefono: ''` e `isProfileComplete: false`.
  static bool hasProfile(Map<String, dynamic>? data) {
    if (data == null) return false;
    String text(String key) => '${data[key] ?? ''}'.trim();
    return text('rol').isNotEmpty ||
        text('tipoUsuario').isNotEmpty ||
        data['isProfileComplete'] == true ||
        text('telefono').isNotEmpty ||
        text('foto').isNotEmpty ||
        text('fotoUrl').isNotEmpty;
  }
}
