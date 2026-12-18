import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/penalty/penalty_repository_firebase.dart';
import 'package:taxi_app/data/services/penalty/penalty_firestore_service.dart';
import 'package:taxi_app/domain/models/penalty.dart';
import 'package:taxi_app/ui/core/widgets/cancel_trip_sheet.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';

void main() {
  test('cada rol ve solo su deuda, y no la que ya se está cobrando', () async {
    final db = FakeFirebaseFirestore();
    final repo = PenaltyRepositoryFirebase(
      service: PenaltyFirestoreService(firestore: db),
    );
    Future<bool> owes({required bool asDriver}) =>
        repo.watchPending('u1', asDriver: asDriver).first;

    expect(await owes(asDriver: false), isFalse);
    final doc = db.doc('penalizaciones/u1');
    await doc.set({
      'cliente': {'solicitudId': 'v1'},
    });
    expect(await owes(asDriver: false), isTrue);
    expect(await owes(asDriver: true), isFalse);
    await doc.set({
      'cliente': {'solicitudId': 'v1', 'aplicadaEn': 'v2'},
    });
    expect(await owes(asDriver: false), isFalse);
  });

  test('la primera cancelación en ruta queda como aviso, por rol', () async {
    final db = FakeFirebaseFirestore();
    final repo = PenaltyRepositoryFirebase(
      service: PenaltyFirestoreService(firestore: db),
    );
    Future<OnBoardCancel> next({required bool asDriver}) =>
        repo.onBoardCancel('u1', asDriver: asDriver);
    expect(await next(asDriver: false), OnBoardCancel.warning);
    final doc = db.doc('penalizaciones/u1');
    await doc.set({
      'avisos': {'cliente': 1, 'conductor': 0},
    });
    expect(await next(asDriver: false), OnBoardCancel.charge);
    expect(await next(asDriver: true), OnBoardCancel.warning);
    // Con una deuda abierta el servidor no cuenta otra.
    await doc.set({
      'avisos': {'cliente': 1},
      'cliente': {'solicitudId': 'v1'},
    });
    expect(await next(asDriver: false), OnBoardCancel.alreadyOwes);
  });

  test('los motivos exentos están entre los que se pueden elegir', () {
    expect(clientOnBoardCancelReasons, containsAll(clientExemptReasons));
    expect(driverOnBoardCancelReasons, containsAll(driverExemptReasons));
  });

  test('monto redondeado a 100 y texto según quién debe', () {
    expect(penaltyFor(11000), 1100);
    expect(penaltyFor(8700), 900);
    expect(penaltyFor(300), 0);
    expect(penaltyNote(1100), r'Incluye $1.100 por penalización');
    expect(penaltyNote(-1100), contains(r'un descuento de $1.100'));
    expect(penaltyNote(0), isNull);
  });
}
