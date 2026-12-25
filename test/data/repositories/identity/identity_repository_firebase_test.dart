import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository_firebase.dart';
import 'package:taxi_app/data/services/identity/identity_service.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/functions_error.dart';

void main() {
  IdentityRepositoryFirebase repoWith(
    Future<Object?> Function(String name, Map<String, Object?> data) call,
  ) => IdentityRepositoryFirebase(
    service: IdentityService(
      firestore: FakeFirebaseFirestore(),
      call: call,
      upload: (_, _) async {},
      downloadUrl: (path) async => path,
    ),
  );

  final photo = Uint8List.fromList([1]);

  test('las acciones devuelven Result.ok', () async {
    final repo = repoWith((_, _) async => {'ok': true});
    expect(await repo.consent('v1'), isA<Ok<void>>());
    expect(
      await repo.submit(uid: 'd1', captures: [photo, photo, photo]),
      isA<Ok<void>>(),
    );
    expect(await repo.withdraw(), isA<Ok<void>>());
    expect(await repo.unlock('d1'), isA<Ok<void>>());
    expect(await repo.approveRegistration('d1'), isA<Ok<void>>());
    expect(
      await repo.rejectRegistration(
        'd1',
        reason: 'Placa',
        part: RejectedPart.card,
      ),
      isA<Ok<void>>(),
    );
    expect(await repo.setClientRequirement(true), isA<Ok<void>>());
  });

  test('aprobar devuelve IdentityApproval en Result.ok', () async {
    final repo = repoWith(
      (_, _) async => {
        'identidad': 'validada',
        'rol': 'conductor',
        'activado': true,
      },
    );
    final result = await repo.approve(
      driverId: 'd1',
      submissionId: 'e1',
      seenRole: AccountRole.driver,
    );
    final approval = (result as Ok<IdentityApproval>).value;
    expect(approval.activated, isTrue);
    expect(approval.role, AccountRole.driver);
  });

  test('cambiar la llave sin red: Result.error y nada más', () async {
    final repo = repoWith((_, _) async => throw functionsError('unavailable'));
    final result = await repo.setClientRequirement(true);
    expect((result as Error).error, isA<NoConnectionException>());
  });

  test(
    '"ya se resolvió" es Result.error con el mensaje del servidor',
    () async {
      final repo = repoWith(
        (_, _) async => throw functionsError(
          'failed-precondition',
          message: 'Otro administrador ya resolvió esta revisión.',
          details: {'motivo': 'ya_resuelto'},
        ),
      );
      final result = await repo.reject(
        driverId: 'd1',
        submissionId: 'e1',
        byPhotos: true,
        reason: 'Borrosa',
      );
      expect(
        '${(result as Error).error}',
        'Otro administrador ya resolvió esta revisión.',
      );
    },
  );

  test('sin red es Result.error en español', () async {
    final repo = repoWith((_, _) async => throw functionsError('unavailable'));
    final result = await repo.submit(
      uid: 'd1',
      captures: [photo, photo, photo],
    );
    expect((result as Error).error, isA<NoConnectionException>());
  });

  test('una excepción inesperada tampoco se escapa', () async {
    final repo = repoWith((_, _) async => throw StateError('roto'));
    final result = await repo.withdraw();
    expect('${(result as Error).error}', isNot(contains('roto')));
  });
}
