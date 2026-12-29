import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/admin_promotions/view_models/promotion_editor_view_model.dart';
import 'package:taxi_app/ui/admin_promotions/view_models/admin_promotions_view_model.dart';
import 'package:taxi_app/ui/admin_promotions/widgets/admin_promotions_screen.dart';
import 'package:taxi_app/ui/admin_promotions/widgets/promotion_editor_screen.dart';

import '../../../testing/fakes/fake_promotions_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';

Promotion _promo(String id) => Promotion(
  id: id,
  title: 'Viaja con 20% menos',
  body: 'Este fin de semana todos los viajes tienen descuento.',
  imageUrl: '',
  audience: PromotionAudience.everyone,
);

FakePromotionsRepository _repo() => FakePromotionsRepository(
  promotions: [
    _promo('p1'),
    Promotion(
      id: 'p2',
      title: 'Promo vencida con un título bastante largo para probar',
      body: 'Texto',
      imageUrl: '',
      audience: PromotionAudience.drivers,
      expiresAt: DateTime(2020),
      sentAt: DateTime(2020),
    ),
  ],
);

Widget _app(FakePromotionsRepository repo, Widget home) =>
    Provider<PromotionsRepository>.value(
      value: repo,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          theme: AppThemeConfig.lightTheme,
          // Letra grande de accesibilidad: el peor caso.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );

void _size(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(setupFirebaseForTests);

  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('lista, detalle y crear sin desbordes a ${width.toInt()} px', (
      tester,
    ) async {
      _size(tester, width);
      await tester.pumpWidget(_app(_repo(), const AdminPromotionsScreen()));
      await tester.pump();
      expect(find.text('Viaja con 20% menos'), findsOneWidget);
      expect(find.text('Vencida'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Viaja con 20% menos'));
      await tester.pumpAndSettle();
      expect(find.text('Detalle de la promoción'), findsOneWidget);
      expect(find.text('Ver como la ven los usuarios'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();
      final drivers = find.text('Conductores');
      expect(drivers, findsOneWidget);
      // Completo: ni cortado con "…" ni partido en dos líneas.
      expect(
        tester.renderObject<RenderParagraph>(drivers).didExceedMaxLines,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('enviar: pide título y mensaje; luego envía y limpia', (
    tester,
  ) async {
    _size(tester, 390);
    final repo = _repo();
    await tester.pumpWidget(
      _app(repo, const Scaffold(body: PromotionEditorScreen(embedded: true))),
    );
    await tester.ensureVisible(find.text('Enviar promoción'));
    await tester.tap(find.text('Enviar promoción'));
    await tester.pump();
    expect(find.text('Escribe el título y el mensaje.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Hola');
    await tester.enterText(find.widgetWithText(TextField, 'Mensaje'), 'Texto');
    await tester.ensureVisible(find.text('Conductores'));
    await tester.tap(find.text('Conductores'));
    await tester.ensureVisible(find.text('Enviar promoción'));
    await tester.tap(find.text('Enviar promoción'));
    await tester.pumpAndSettle();
    expect(repo.sent.single, (
      title: 'Hola',
      audience: PromotionAudience.drivers,
      days: 3,
    ));
    expect(find.text('Promoción enviada.'), findsOneWidget);
    expect(find.text('Hola'), findsNothing, reason: 'queda lista para otra');
  });

  testWidgets('desde el detalle se elimina con confirmación', (tester) async {
    _size(tester, 390);
    final repo = _repo();
    final vm = AdminPromotionsViewModel(promotions: repo);
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      _app(repo, PromotionDetailScreen(_promo('p1'), vm: vm)),
    );
    await tester.tap(find.byTooltip('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar').last);
    await tester.pumpAndSettle();
    expect(repo.deleted, ['p1']);
  });

  testWidgets('editar abre el formulario lleno y guarda los cambios', (
    tester,
  ) async {
    _size(tester, 390);
    final repo = _repo();
    final vm = AdminPromotionsViewModel(promotions: repo);
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      _app(repo, PromotionDetailScreen(_promo('p1'), vm: vm)),
    );
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    expect(find.text('Editar promoción'), findsOneWidget);
    expect(find.text('Viaja con 20% menos'), findsOneWidget);
    expect(find.text('Mantener'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Nuevo título');
    await tester.ensureVisible(find.text('Guardar cambios'));
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(repo.updated.single.title, 'Nuevo título');
    expect(repo.updated.single.days, isNull);
    expect(find.text('Detalle de la promoción'), findsOneWidget);
  });

  test(
    'guardar una prueba sin "Solo prueba" la envía a todos y la quita',
    () async {
      final repo = _repo();
      final vm = PromotionEditorViewModel(
        promotions: repo,
        editing: const Promotion(
          id: 't1',
          title: 'Prueba',
          body: 'Texto',
          imageUrl: 'https://x/a.webp',
          audience: PromotionAudience.clients,
          testers: ['u1'],
        ),
      );

      await vm.save.execute((title: 'Prueba', body: 'Texto'));
      expect(repo.updatedFor.single, ['u1']);
      expect(repo.sent, isEmpty);

      vm.setTesters(const []);
      await vm.save.execute((title: 'Prueba', body: 'Texto'));
      expect(vm.error, 'Elige al menos un usuario de prueba.');

      vm.setTesters(null);
      await vm.save.execute((title: 'Prueba', body: 'Texto'));
      expect(repo.sent.single.days, 3);
      expect(repo.sentFor.single, isEmpty);
      expect(repo.sentImageUrls.single, 'https://x/a.webp');
      // Conserva la imagen: la usa la que se envió.
      expect(repo.deletedTests, ['t1']);
      expect(repo.deleted, isEmpty);
    },
  );
}
