import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/dominio/conductores_presentes_repository.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/dominio/disponibilidad_conductores.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/presentacion/aviso_disponibilidad_en_vivo.dart';
import 'package:taxi_app/core/theme/app_theme.dart';

const _lat = 8.2375;
const _lng = -73.3560;
final _ahora = DateTime(2026, 11, 7, 12);

ConductorPresente _c({
  double lat = _lat,
  bool moto = false,
  Duration hace = Duration.zero,
}) => ConductorPresente(
  lat: lat,
  lng: _lng,
  esMoto: moto,
  visto: _ahora.subtract(hace),
);

DisponibilidadConductores _d(List<ConductorPresente> lista) =>
    calcularDisponibilidad(lista, lat: _lat, lng: _lng, ahora: _ahora);

class _Presentes implements ConductoresPresentesRepository {
  _Presentes(this.lista);
  final List<ConductorPresente> lista;
  @override
  Stream<List<ConductorPresente>> watch() => Stream.value(lista);
}

Widget _app(Widget hijo) => ScreenUtilInit(
  designSize: const Size(390, 844),
  builder: (_, _) => MaterialApp(
    theme: AppThemeConfig.lightTheme,
    home: Scaffold(body: SingleChildScrollView(child: hijo)),
  ),
);

void main() {
  group('disponibilidad', () {
    test('cuenta por tipo solo a los frescos y dentro de 4 km', () {
      final d = _d([
        _c(),
        _c(moto: true),
        _c(moto: true),
        _c(hace: const Duration(minutes: 31)), // se fue
        _c(lat: _lat + 0.037), // ~4,1 km
      ]);
      expect(d.carros, 1);
      expect(d.motos, 2);
    });

    test('guarda la distancia del más cercano de cada tipo', () {
      final d = _d([_c(lat: _lat + 0.01), _c()]);
      expect(d.metrosCarroMasCercano, closeTo(0, 1));
      expect(d.metrosMotoMasCercana, isNull);
    });
  });

  group('aviso antes de pedir', () {
    AvisoDisponibilidad? aviso(int carros, int motos, {bool moto = false}) =>
        avisoDisponibilidad(
          DisponibilidadConductores(carros: carros, motos: motos),
          esMoto: moto,
        );

    test('con conductores de sobra no molesta', () {
      expect(aviso(3, 0), isNull);
    });

    test('con pocos advierte la espera, sin ofrecer cambio', () {
      final a = aviso(2, 5)!;
      expect(a.mensaje, contains('Pocos conductores'));
      expect(a.ofrecerMoto, isNull);
    });

    test('sin carros pero con motos ofrece moto', () {
      final a = aviso(0, 2)!;
      expect(a.mensaje, contains('2 motos'));
      expect(a.ofrecerMoto, isTrue);
    });

    test('y al revés: sin motos pero con carros ofrece carro', () {
      expect(aviso(1, 0, moto: true)!.ofrecerMoto, isFalse);
    });

    test('sin nadie lo dice, sin nada a qué cambiar', () {
      final a = aviso(0, 0)!;
      expect(a.critico, isTrue);
      expect(a.ofrecerMoto, isNull);
    });
  });

  group('progreso de la búsqueda', () {
    test('sigue el reparto y lo que los conductores hacen', () {
      String t(int? n, int v) =>
          textoProgresoBusqueda(notificados: n, vistas: v);
      expect(t(null, 0), 'Notificando a conductores cercanos…');
      expect(t(0, 0), contains('Aún no hay conductores'));
      expect(t(4, 0), 'Avisamos a 4 conductores cercanos');
      expect(t(4, 1), '1 conductor vio tu solicitud');
      expect(t(4, 3), '3 conductores vieron tu solicitud');
    });

    test('el tiempo estimado es un rango, y nada si no hay a quién medir', () {
      expect(textoTiempoEstimado(null), isNull);
      // 800 m a 25 km/h ≈ 2 min, +1 de aceptar.
      expect(textoTiempoEstimado(800), '3–5 min');
    });
  });

  for (final ancho in [320.0, 390.0]) {
    testWidgets('aviso en vivo: cambia a moto de un toque a ${ancho.toInt()}', (
      tester,
    ) async {
      tester.view.physicalSize = Size(ancho, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      bool? elegido;
      await tester.pumpWidget(
        _app(
          AvisoDisponibilidadEnVivo(
            lat: _lat,
            lng: _lng,
            esMoto: false,
            repositorio: _Presentes([
              ConductorPresente(
                lat: _lat,
                lng: _lng,
                esMoto: true,
                visto: DateTime.now(),
              ),
            ]),
            onCambiarVehiculo: (moto) => elegido = moto,
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('No hay carros cerca'), findsOneWidget);
      await tester.tap(find.text('Pedir moto'));
      expect(elegido, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('sobre el mapa el aviso va con fondo opaco y sin margen', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        AvisoDisponibilidadEnVivo(
          lat: _lat,
          lng: _lng,
          esMoto: false,
          sobreMapa: true,
          repositorio: _Presentes(const []),
          onCambiarVehiculo: (_) {},
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('cerca'), findsOneWidget);
    expect(find.byType(DecoratedBox), findsWidgets);
    expect(
      find.byType(Padding).evaluate().where((e) {
        final p = (e.widget as Padding).padding;
        return p == const EdgeInsets.only(top: 8);
      }),
      isEmpty,
    );
  });

  testWidgets('mientras carga no dice que no hay conductores', (tester) async {
    await tester.pumpWidget(
      _app(
        AvisoDisponibilidadEnVivo(
          lat: _lat,
          lng: _lng,
          esMoto: false,
          repositorio: _SinDatos(),
          onCambiarVehiculo: (_) {},
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(Icon), findsNothing);
  });
}

class _SinDatos implements ConductoresPresentesRepository {
  @override
  Stream<List<ConductorPresente>> watch() => const Stream.empty();
}
