import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserFirestoreService service;
  DocumentReference<Map<String, dynamic>> ref() =>
      db.collection('usuarios').doc('c1');

  setUp(() {
    db = FakeFirebaseFirestore();
    service = UserFirestoreService(firestore: db);
  });

  test('watchDriver espera al perfil: el token FCM solo no cuenta', () async {
    await ref().set({'fcmToken': 't'});
    final first = service.watchDriver('c1').first;
    await Future<void>.delayed(Duration.zero);
    await ref().set({
      'rol': 'conductor',
      'nombre': 'Ana',
      'apellido': 'Ruiz',
      'placa': 'ABC123',
      'foto': 'f1',
      'fotoUrl': 'f2',
      'tipoVehiculo': 'Moto',
      'modeloVehiculo': 'Honda CB 125',
      'disponible': true,
      'membresia': 'activa',
      'calificacionPromedio': 4.5,
      'totalCalificaciones': 10,
    });
    final driver = await first;
    expect(driver.name, 'Ana Ruiz');
    expect(driver.plate, 'ABC123');
    expect(driver.photoUrl, 'f1');
    expect(driver.isMoto, isTrue);
    expect(driver.vehicleModel, 'Honda CB 125');
    expect(driver.isConnected, isTrue);
    expect(driver.rating, 4.5);
    expect(driver.ratingCount, 10);
  });

  test('perfil viejo: al añadir el carro, la moto de la raíz se conserva y se '
      'ven los dos', () async {
    await ref().set({
      'tipoVehiculo': 'moto',
      'placa': 'ABC12D',
      'fotoVehiculo': 'f',
      'modeloVehiculo': 'Pulsar',
      'colorVehiculo': 'Negro',
      'vehiculos': {
        'carro': {'placa': 'CAR123', 'foto': 'c', 'modelo': 'Spark'},
      },
    });
    final account = await service.getAccount('c1');
    expect(account.vehicles.map((v) => v.type), ['carro', 'moto']);
    expect(account.vehicles.last.plate, 'ABC12D');

    // Guardar la misma moto no la copia; guardar el carro, sí.
    Future<Map<String, dynamic>> saved() async =>
        (await ref().get()).data()!['vehiculos'] as Map<String, dynamic>;
    await service.keepRootVehicle('c1', 'moto');
    expect((await saved()).keys, ['carro']);
    await service.keepRootVehicle('c1', 'carro');
    expect((await saved())['moto'], {
      'foto': 'f',
      'placa': 'ABC12D',
      'modelo': 'Pulsar',
      'color': 'Negro',
    });
    expect((await saved())['carro']['placa'], 'CAR123');
  });

  test('el que está en uso muestra la foto y el modelo de la raíz, lo que ve '
      'el cliente; el otro, los suyos', () async {
    await ref().set({
      'tipoVehiculo': 'moto',
      'placa': 'ABC12D',
      'fotoVehiculo': 'raiz',
      'modeloVehiculo': 'NS 200',
      'vehiculos': {
        'moto': {'placa': 'ABC12D', 'foto': 'm', 'modelo': 'Pulsar'},
        'carro': {'placa': 'CAR123', 'foto': 'c', 'modelo': 'Spark'},
      },
    });
    final byType = {
      for (final v in (await service.getAccount('c1')).vehicles)
        v.type: (v.photoUrl, v.model),
    };
    expect(byType, {'moto': ('raiz', 'NS 200'), 'carro': ('c', 'Spark')});

    // Sin `tipoVehiculo`, el de la misma placa, como en el servidor.
    await ref().update({'tipoVehiculo': '', 'placa': 'abc 12d'});
    final moto = (await service.getAccount(
      'c1',
    )).vehicles.firstWhere((v) => v.type == 'moto');
    expect((moto.photoUrl, moto.model), ('raiz', 'NS 200'));
  });

  test('conectar y volver a cliente escriben las claves de siempre', () async {
    await ref().set({'nombre': 'Ana', 'solicitudConductor': true});
    await service.setDriverAvailable('c1', true);
    var data = (await ref().get()).data()!;
    expect(data['disponible'], isTrue);
    expect(data['rol'], 'conductor');
    expect(data['tipoUsuario'], 'conductor');
    expect(data['nombre'], 'Ana');

    await service.switchToClient('c1');
    data = (await ref().get()).data()!;
    expect(data['rol'], 'cliente');
    expect(data['solicitudConductor'], isTrue);
  });
}
