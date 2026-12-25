import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/data/services/firestore_fields.dart';
import 'package:taxi_app/data/services/functions/callable.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';

/// `conductores_estado/{uid}` y `config/comision`: los escribe solo el
/// servidor; la app solo los lee. La entrada en vigor la registra una función.
class DriverStatusFirestoreService {
  DriverStatusFirestoreService({
    FirebaseFirestore? firestore,
    CallFunction? call,
  }) : _firestore = firestore,
       _call = call;

  final FirebaseFirestore? _firestore;
  final CallFunction? _call;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  Stream<DriverStatus> watch(String uid) => _db
      .collection('conductores_estado')
      .doc(uid)
      .snapshots()
      .map((doc) => parse(doc.data() ?? const {}));

  Stream<CommissionProgram> watchProgram() =>
      _db.collection('config').doc('comision').snapshots().map((doc) {
        final data = doc.data() ?? const {};
        return CommissionProgram(
          startsAt: dateField(data['entradaEnVigor']),
          membershipEndedAt: dateField(data['finMembresia']),
          requiresCard: data['exigirTarjeta'] == true,
        );
      });

  /// Conductores con un cobro sin aplicar que decide un administrador
  /// (RF-13, RF-33). Solo lo puede leer un administrador.
  Stream<List<String>> watchPendingReview() => _db
      .collection('conductores_estado')
      .where('porRevisar', isEqualTo: true)
      .limit(100)
      .snapshots()
      .map((snap) => [for (final d in snap.docs) d.id]);

  /// Administrador: conductores activados que no están deshabilitados y no
  /// tienen la tarjeta del vehículo en uso aprobada (004 D-27, RF-41).
  // ponytail: trae todos los activados; si pasan de ~2.000, un contador que
  // mantenga el servidor.
  Stream<int> watchMissingCards() => _db
      .collection('conductores_estado')
      .where('activadoEn', isNull: false)
      .snapshots()
      .map(
        (snap) => snap.docs.where((d) {
          final data = d.data();
          return data['deshabilitado'] != true && data['tarjetaEnUso'] != true;
        }).length,
      );

  /// Administrador: las cuentas con la identidad validada, por uid.
  // ponytail: las trae todas para poder buscar y contar; con miles, una marca
  // en `usuarios` que mantenga el servidor.
  Stream<Map<String, DriverStatus>> watchVerified() => _db
      .collection('conductores_estado')
      .where('identidad', isEqualTo: 'validada')
      .snapshots()
      .map((snap) => {for (final d in snap.docs) d.id: parse(d.data())});

  /// "Exigir tarjeta de propiedad" (004 D-20): solo la escribe la función.
  Future<void> setCardRequirement(bool on) => invokeFunction(
    _call,
    'cambiarExigenciaTarjeta',
    {'encender': on},
    fallback: 'No se pudo cambiar la exigencia de tarjeta. Intenta de nuevo.',
  );

  /// Registra la entrada en vigor con la hora del servidor (RF-64). Volver a
  /// llamarla no mueve el instante.
  Future<void> activateProgram() => invokeFunction(
    _call,
    'activarEntradaEnVigor',
    const {},
    fallback: 'No se pudo activar la comisión. Intenta de nuevo.',
  );

  /// Registra el fin de la membresía con la hora del servidor (RF-72).
  /// Volver a llamarla no mueve el instante.
  Future<void> terminateMemberships() => invokeFunction(
    _call,
    'terminarMembresias',
    const {},
    fallback: 'No se pudieron terminar las membresías. Intenta de nuevo.',
  );

  static DriverStatus parse(Map<String, dynamic> data) {
    final rejection = data['ultimoRechazo'];
    final submission = data['envio'];
    final trip = data['carreraActiva'];
    final registration = data['registro'];
    final removal = data['activacionQuitada'];
    return DriverStatus(
      identity: identityState(data['identidad']),
      attemptsUsed: intField(data['intentosUsados']) ?? 0,
      lastRejection: rejection is Map
          ? IdentityRejection(
              byPhotos: rejection['tipo'] == 'fotos',
              reason: '${rejection['motivo'] ?? ''}',
              at: dateField(rejection['en']),
            )
          : null,
      submission: submission is Map && submission['id'] is String
          ? IdentitySubmission(
              id: submission['id'] as String,
              submittedAt: dateField(submission['enviadoEn']),
              capturePaths: [
                if (submission['capturas'] case final List c)
                  ...c.whereType<String>(),
              ],
              proposedPhotoUrl: stringField(submission['fotoPerfil']),
              referencePath: stringField(submission['referencia']),
            )
          : null,
      consented: data['autorizacion'] is Map,
      approvedPhotoUrl: stringField(data['fotoAprobadaUrl']),
      disabled: data['deshabilitado'] == true,
      pausedUntil: dateField(data['pausadoHasta']),
      balance: intField(data['saldo']) ?? 0,
      firstTripPending: stringField(data['primeraCarreraUsada']) == null,
      activeTrip: trip is Map && trip['id'] is String
          ? ActiveTrip(
              id: trip['id'] as String,
              failures: intField(trip['fallos']) ?? 0,
              underReview: trip['revisar'] == true,
            )
          : null,
      pendingReview: data['porRevisar'] == true,
      testerSince: dateField(data['pruebaDesde']),
      // Como el servidor: cualquier valor que no sea null cuenta.
      isActivated: data['activadoEn'] != null,
      activatedAt: dateField(data['activadoEn']),
      accountRole: data['rolCuenta'] == 'cliente'
          ? AccountRole.client
          : AccountRole.driver,
      registration: registration is Map
          ? DriverRegistration(
              submittedAt: dateField(registration['enviadoEn']),
              pending: registration['pendiente'] == true,
              rejection: switch (registration['rechazo']) {
                final Map r => IdentityRejection(
                  byPhotos: false,
                  reason: '${r['motivo'] ?? ''}',
                  at: dateField(r['en']),
                ),
                _ => null,
              },
              cardType: stringField(registration['tarjeta']),
            )
          : null,
      activationRemoval: removal is Map
          ? ActivationRemoval(
              origin: '${removal['origen'] ?? ''}',
              at: dateField(removal['en']),
            )
          : null,
      cards: {
        if (data['tarjetas'] case final Map cards)
          for (final type in const ['carro', 'moto'])
            if (cards[type] case final Map card) type: _card(type, card),
      },
      cardInUse: data['tarjetaEnUso'] == true,
    );
  }

  static VehicleCard _card(String type, Map card) => VehicleCard(
    type: type,
    plate: stringField(card['placa']) ?? '',
    state: switch (card['estado']) {
      'en_revision' => CardState.inReview,
      'aprobada' => CardState.approved,
      'rechazada' => CardState.rejected,
      _ => CardState.none,
    },
    rejection: switch (card['rechazo']) {
      final Map r => IdentityRejection(
        byPhotos: false,
        reason: '${r['motivo'] ?? ''}',
        at: dateField(r['en']),
      ),
      _ => null,
    },
    submittedAt: dateField(card['enviadoEn']),
    vehicleChanged: card['cambioVehiculo'] == true,
    submissionId: stringField(card['envioId']),
    frontPath: stringField(card['frente']),
    backPath: stringField(card['reverso']),
    withRegistration: card['conRegistro'] == true,
    decidedAt: dateField(card['decididoEn']),
  );

  /// `identidad` como la escribe el servidor; lo desconocido es sin validar.
  static IdentityState identityState(Object? value) => switch (value) {
    'en_revision' => IdentityState.inReview,
    'rechazada' => IdentityState.rejected,
    'bloqueada' => IdentityState.blocked,
    'validada' => IdentityState.verified,
    _ => IdentityState.unverified,
  };
}
