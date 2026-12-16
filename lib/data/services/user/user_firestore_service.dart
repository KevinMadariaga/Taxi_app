import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/core/modelos/contacto_emergencia.dart';
import 'package:taxi_app/core/services/conectividad_service.dart';
import 'package:taxi_app/core/utils/calificacion_conductor.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/utils/network_error_helper.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/user_snapshot.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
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

  /// Perfil completo para la pantalla Cuenta. Si no se puede leer, lanza.
  Future<AccountProfile> getAccount(String uid) async {
    final data = {...?(await _doc(uid).get()).data()};
    if ('${data['nombre'] ?? ''}'.trim().isEmpty) {
      await _fillFromLegacy(uid, data);
    }
    return accountFromMap(uid, data);
  }

  /// Los conductores que dio de alta un admin guardaban su perfil en otras
  /// colecciones. Solo rellena lo que falta en `usuarios`.
  Future<void> _fillFromLegacy(String uid, Map<String, dynamic> data) async {
    for (final collection in const ['conductores', 'conductor', 'cliente']) {
      try {
        final old = (await _firestore.collection(collection).doc(uid).get())
            .data();
        if (old == null) continue;
        for (final MapEntry(:key, :value) in old.entries) {
          data.putIfAbsent(key, () => value);
        }
        return;
      } catch (e, st) {
        ErrorReporter.report(e, st, reason: 'user_firestore_service_legacy');
      }
    }
  }

  static AccountProfile accountFromMap(String uid, Map<String, dynamic> data) {
    String text(String key) => '${data[key] ?? ''}'.trim();
    final driver = driverFromMap(uid, data);
    final email = text('correo');
    return AccountProfile(
      driver: driver,
      firstName: text('nombre'),
      lastName: text('apellido'),
      phone: text('telefono'),
      email: email.isEmpty ? text('email') : email,
      photoUrl: driver.photoUrl ?? '',
      vehicles: _vehicles(data, driver),
      isReceiptInReview: text('comprobanteUrl').isNotEmpty,
    );
  }

  static List<Vehicle> _vehicles(
    Map<String, dynamic> data,
    DriverProfile driver,
  ) {
    final result = <Vehicle>[];
    if (data['vehiculos'] case final Map<dynamic, dynamic> all) {
      for (final MapEntry(:key, :value) in all.entries) {
        if (value is! Map) continue;
        String text(String field) => '${value[field] ?? ''}'.trim();
        final type = '$key';
        if (text('foto').isEmpty && text('placa').isEmpty) continue;
        // El vehículo en uso puede tener modelo y color solo en la raíz (lo
        // escribía así el registro de conductor).
        final inUse = type == driver.vehicleType;
        String orRoot(String field, String root) =>
            text(field).isEmpty && inUse ? root : text(field);
        result.add(
          Vehicle(
            type: type,
            photoUrl: text('foto'),
            plate: text('placa'),
            model: orRoot('modelo', driver.vehicleModel),
            color: orRoot('color', driver.vehicleColor),
          ),
        );
      }
    }
    final plate = driver.plate ?? '';
    final photo = driver.vehiclePhotoUrl ?? '';
    if (result.isEmpty && (plate.isNotEmpty || photo.isNotEmpty)) {
      result.add(
        Vehicle(
          type: driver.vehicleType ?? '',
          photoUrl: photo,
          plate: plate,
          model: driver.vehicleModel,
          color: driver.vehicleColor,
        ),
      );
    }
    return result;
  }

  /// Foto guardada hoy, para borrarla cuando la nueva ya esté puesta.
  Future<String> getPhotoUrl(String uid) async =>
      '${(await _doc(uid).get()).data()?['foto'] ?? ''}';

  Future<void> updateProfile(
    String uid,
    ProfileChanges changes, {
    String? photoUrl,
  }) => _doc(uid).set({
    'nombre': changes.firstName.trim(),
    'apellido': changes.lastName.trim(),
    'telefono': changes.phone.trim(),
    'foto': ?photoUrl,
  }, SetOptions(merge: true));

  /// Guarda un vehículo. El que está [inUse] va también en la raíz: es lo que
  /// se copia al aceptar un viaje y lo que ve el pasajero.
  Future<void> saveVehicle(
    String uid,
    VehicleChanges vehicle, {
    required String photoUrl,
    required bool inUse,
  }) => _doc(uid).set({
    ..._vehicleFields(vehicle, photoUrl, inUse: inUse),
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  /// Un cliente se registra como conductor. No toca su foto de perfil.
  ///
  /// `solicitudConductor` avisa a los administradores
  /// (`onSolicitudActivacionConductor`); la fecha ordena su lista.
  Future<void> registerDriver(
    String uid,
    VehicleChanges vehicle, {
    required String photoUrl,
  }) => _doc(uid).set({
    ..._vehicleFields(vehicle, photoUrl, inUse: true),
    'rol': UserRole.driver.value,
    'solicitudConductor': true,
    'solicitudConductorAt': FieldValue.serverTimestamp(),
    'servicioActivo': false,
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  /// Avisa a los administradores si no lo había pedido ya.
  Future<void> requestActivation(String uid) => _doc(uid).set({
    'solicitudConductor': true,
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  /// Pagó la activación o la renovación. Avisa a los administradores
  /// (`onSolicitudActivacionConductor`).
  Future<void> saveReceipt(String uid, String url) => _doc(uid).set({
    'comprobanteUrl': url,
    'comprobanteAt': FieldValue.serverTimestamp(),
    'solicitudConductor': true,
    'solicitudConductorAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  static Map<String, dynamic> _vehicleFields(
    VehicleChanges vehicle,
    String photoUrl, {
    required bool inUse,
  }) {
    final plate = vehicle.plate.trim().toUpperCase();
    final model = vehicle.model.trim();
    final color = vehicle.color.trim();
    return {
      'vehiculos': {
        vehicle.type: {
          'foto': photoUrl,
          'placa': plate,
          'modelo': model,
          'color': color,
        },
      },
      if (inUse) ...{
        'tipoVehiculo': vehicle.type,
        'fotoVehiculo': photoUrl,
        'placa': plate,
        'modeloVehiculo': model,
        'colorVehiculo': color,
      },
    };
  }

  /// Acepta también el formato viejo (textos libres).
  Future<List<ContactoEmergencia>> getEmergencyContacts(String uid) async {
    final raw = (await _doc(uid).get()).data()?['contactosEmergencia'];
    return [
      if (raw is List)
        for (final contact in raw.map(ContactoEmergencia.desdeFirestore))
          if (contact.nombre.isNotEmpty || contact.telefono.isNotEmpty) contact,
    ];
  }

  Future<void> saveEmergencyContacts(
    String uid,
    List<ContactoEmergencia> contacts,
  ) => _doc(uid).set({
    'contactosEmergencia': [for (final c in contacts) c.aFirestore()],
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  /// Borra el perfil. En transacción: sin red falla en vez de quedar en cola y
  /// borrarlo más tarde, cuando la persona ya vio un error.
  Future<void> delete(String uid) async {
    try {
      await _firestore.runTransaction((tx) async => tx.delete(_doc(uid)));
    } on FirebaseException catch (e) {
      // Las reglas no dejan borrar una cuenta deshabilitada: borrarla y
      // crearla de nuevo quitaba el bloqueo.
      if (e.code != 'permission-denied') rethrow;
      throw const AppException(
        'Tu cuenta está suspendida y no puede eliminarse desde la app. '
        'Escríbenos por Ayuda para resolverlo.',
      );
    }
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
      // queda registrado (antes lo hacía el arranque).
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

    // Siempre del servidor. En una instalación nueva `PushService` guarda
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

  Future<void> saveDriverRating(
    String uid, {
    required double average,
    required int count,
  }) => _doc(uid).set({
    'calificacionPromedio': average,
    'totalCalificaciones': count,
    'ultimaActualizacionCalificacion': FieldValue.serverTimestamp(),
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
    final started = data['membresiaInicio'];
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
      membershipStartedAt: started is Timestamp ? started.toDate() : null,
      membershipDays: int.tryParse('${data['membresiaDias'] ?? ''}'),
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

  Future<void> switchToDriver(String uid) => _doc(uid).set({
    'rol': UserRole.driver.value,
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
  /// `PushService` al iniciar sesión, a veces antes que el perfil.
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
