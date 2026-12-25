import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/data/services/functions/callable.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';
import 'package:taxi_app/domain/models/admin_profile.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// `usuarios` visto y modificado por el administrador.
///
/// Las escrituras van en transacción: sin red fallan y se puede avisar. Un
/// `set` suelto quedaba en cola y se aplicaba más tarde, después de ver el error.
class ManagedUserFirestoreService {
  ManagedUserFirestoreService({
    FirebaseFirestore? firestore,
    CallFunction? call,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _call = call;

  final FirebaseFirestore _db;
  final CallFunction? _call;

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('usuarios').doc(uid);

  static const _driverRoles = ['conductor', 'Conductor', 'CONDUCTOR'];

  /// Conductores y quien pidió serlo, en vivo. Solo ellos: escuchar toda la
  /// colección reenviaba al panel cada cambio de cada cliente.
  Stream<List<ManagedUser>> watchDrivers() => _db
      .collection('usuarios')
      .where(
        Filter.or(
          Filter('rol', whereIn: _driverRoles),
          Filter('tipoUsuario', whereIn: _driverRoles),
          Filter('solicitudConductor', isEqualTo: true),
        ),
      )
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            if (parse(doc.id, doc.data()) case final user when user.isDriver)
              user,
        ],
      );

  /// Los clientes, leídos una vez: no hace falta verlos cambiar en vivo.
  Future<List<ManagedUser>> loadClients() async {
    final snap = await _db.collection('usuarios').get();
    return [
      for (final doc in snap.docs)
        if (parse(doc.id, doc.data()) case final user when !user.isDriver) user,
    ];
  }

  /// `null` si ya no existe.
  Stream<ManagedUser?> watch(String uid) => _doc(uid).snapshots().map(
    (doc) => switch (doc.data()) {
      final data? => parse(uid, data),
      null => null,
    },
  );

  static ManagedUser parse(String uid, Map<String, dynamic> data) {
    String text(String key) => '${data[key] ?? ''}'.trim();
    DateTime? date(List<String> keys) {
      for (final key in keys) {
        if (data[key] case final Timestamp value) return value.toDate();
      }
      return null;
    }

    final profile = UserFirestoreService.accountFromMap(uid, data);
    final requested = data['solicitudConductor'] == true;
    return ManagedUser(
      profile: profile,
      // Las dos marcas que reconoce el arranque, y quien pidió activarse.
      isDriver:
          text('rol').toLowerCase() == 'conductor' ||
          text('tipoUsuario').toLowerCase() == 'conductor' ||
          requested,
      isRegistrationComplete:
          data['isProfileComplete'] == true && profile.photoUrl.isNotEmpty,
      registeredAt: date(['perfilCompletadoAt', 'createdAt', 'fechaRegistro']),
      activationRequested: requested,
      activationRequestedAt: date(['solicitudConductorAt', 'updatedAt']),
      isDisabled: data['deshabilitado'] == true,
    );
  }

  Future<void> _update(String uid, Map<String, dynamic> changes) =>
      _db.runTransaction((tx) async => tx.update(_doc(uid), changes));

  /// Vuelve a ser cliente, sin membresía, solicitud pendiente ni activación
  /// (004 RF-35). Lo hace entero la función `quitarConductor`, con los mismos
  /// valores de `usuarios` de antes; si falla, no cambia nada.
  Future<void> removeDriver(String uid) => invokeFunction(
    _call,
    'quitarConductor',
    {'uid': uid},
    fallback: 'No se pudo quitar al conductor. Intenta de nuevo.',
    mapError: (e) => e.code == 'not-found'
        ? const AppException('La cuenta ya no existe.')
        : null,
  );

  /// No borra nada: la cuenta queda sin poder entrar.
  Future<void> disable(String uid, {required String adminId}) => _update(uid, {
    'deshabilitado': true,
    'deshabilitadoAt': FieldValue.serverTimestamp(),
    'deshabilitadoPor': adminId,
  });

  Future<void> enable(String uid) => _update(uid, {'deshabilitado': false});

  /// Lo lee `tokensDeAdministradores` (functions/avisos_admin.js).
  Future<void> setRequestAlerts(String adminId, {required bool all}) =>
      _update(adminId, {'avisarSolicitudes': all});

  /// `administradores/{uid}` (viejo, puede no existir) con respaldo en
  /// `usuarios/{uid}`.
  Future<AdminProfile> adminProfile(String uid) async {
    final docs = await Future.wait([
      _db.collection('administradores').doc(uid).get(),
      _doc(uid).get(),
    ]);
    final [admin, user] = [for (final doc in docs) doc.data() ?? const {}];
    String first(List<Object?> values) => values
        .map((value) => '${value ?? ''}'.trim())
        .firstWhere((value) => value.isNotEmpty, orElse: () => '');
    return AdminProfile(
      name: first([
        admin['nombre'],
        '${user['nombre'] ?? ''} ${user['apellido'] ?? ''}',
      ]),
      photoUrl: first([admin['foto'], user['foto'], user['fotoUrl']]),
      email: first([admin['email'], user['correo'], user['email']]),
      guild: first([admin['gremio']]),
      notifyAllRequests: user['avisarSolicitudes'] != false,
    );
  }
}
