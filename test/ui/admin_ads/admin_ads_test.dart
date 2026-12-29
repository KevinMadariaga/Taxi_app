import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/ads/ads_repository.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/ui/admin_ads/view_models/ad_editor_view_model.dart';
import 'package:taxi_app/ui/admin_ads/widgets/ad_editor_screen.dart';
import 'package:taxi_app/ui/admin_ads/widgets/admin_ads_screen.dart';

import '../../../testing/fakes/fake_ads_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';

final _full = Ad(
  id: 'a1',
  imageUrl: 'https://x/a.jpg',
  createdAt: DateTime(2026),
  title: 'Panadería La Espiga',
  detail: 'Pan caliente todo el día.',
  whatsapp: '3001234567',
  instagram: '@laespiga',
);

Widget _app(FakeAdsRepository repo, Widget home) =>
    Provider<AdsRepository>.value(
      value: repo,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) =>
            MaterialApp(theme: AppThemeConfig.lightTheme, home: home),
      ),
    );

void _size(WidgetTester tester, double width, [double height = 844]) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(setupFirebaseForTests);

  for (final width in [320.0, 360.0, 1200.0]) {
    testWidgets('anuncios del admin sin desbordes a ${width.toInt()} px', (
      tester,
    ) async {
      _size(tester, width, 800);
      await tester.pumpWidget(
        _app(FakeAdsRepository(), const AdminAdsScreen()),
      );
      await tester.pump();
      expect(find.text('Aún no hay anuncios.'), findsOneWidget);
      expect(find.text('Publicados'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // La pestaña "Crear" tiene el editor con la vista previa.
      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();
      expect(find.text('Así se verá en el inicio'), findsOneWidget);
      expect(find.text('Publicar anuncio'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('lista: vencido marcado y eliminar con confirmación', (
    tester,
  ) async {
    _size(tester, 390);
    final repo = FakeAdsRepository(
      ads: [
        _full,
        Ad(
          id: 'old',
          imageUrl: 'https://x/o.jpg',
          createdAt: DateTime(2020),
          expiresAt: DateTime(2020, 2),
        ),
      ],
    );
    await tester.pumpWidget(_app(repo, const AdminAdsScreen()));
    await tester.pump();
    expect(find.textContaining('Vencido: ya no se muestra'), findsOneWidget);

    await tester.tap(find.byTooltip('Eliminar').first);
    await tester.pumpAndSettle();
    expect(find.text('Deja de verse en el inicio.'), findsOneWidget);
    await tester.tap(find.text('Eliminar').last);
    await tester.pumpAndSettle();
    expect(repo.deleted, ['a1']);
    expect(find.text('Anuncio eliminado.'), findsOneWidget);
  });

  testWidgets('el editor pide la imagen y valida el WhatsApp', (tester) async {
    _size(tester, 360, 800);
    final repo = FakeAdsRepository();
    await tester.pumpWidget(_app(repo, const AdEditorScreen()));
    await tester.enterText(find.widgetWithText(TextField, 'WhatsApp'), '12');
    await tester.pump();
    expect(find.text('Número no válido (ej. 300 123 4567).'), findsOneWidget);

    await tester.ensureVisible(find.text('Publicar anuncio'));
    await tester.tap(find.text('Publicar anuncio'));
    await tester.pump();
    expect(find.text('Elige la imagen del anuncio.'), findsOneWidget);
    expect(repo.created, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('publicar con imagen recortada y 7 días', (tester) async {
    _size(tester, 390);
    final repo = FakeAdsRepository();
    final vm = AdEditorViewModel(
      ads: repo,
      pickImage: () async => '/foto.jpg',
      // PNG de 1×1: la vista previa la dibuja.
      crop: (_) async => base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
      ),
    );
    await tester.pumpWidget(_app(repo, AdEditorScreen(viewModel: vm)));
    await tester.tap(find.text('Elegir imagen'));
    await tester.pump();
    expect(find.text('Ajustar recorte'), findsOneWidget);

    await tester.ensureVisible(find.text('7 días'));
    await tester.tap(find.text('7 días'));
    await tester.ensureVisible(find.text('Publicar anuncio'));
    await tester.tap(find.text('Publicar anuncio'));
    await tester.pump();
    expect(repo.created.single.days, 7);
    vm.dispose();
  });

  testWidgets('editar un anuncio guarda sin tocar la imagen ni la duración', (
    tester,
  ) async {
    _size(tester, 390);
    final repo = FakeAdsRepository();
    await tester.pumpWidget(_app(repo, AdEditorScreen(editing: _full)));
    expect(find.text('Panadería La Espiga'), findsOneWidget);
    expect(find.text('Mantener'), findsOneWidget);
    expect(find.text('Ver detalle'), findsOneWidget, reason: 'vista previa');

    await tester.ensureVisible(find.text('Guardar cambios'));
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    final saved = repo.updated.single;
    expect(saved.text.title, 'Panadería La Espiga');
    expect(saved.text.whatsapp, '3001234567');
    expect(saved.days, isNull);
    expect(saved.newImage, isFalse);
  });

  test('una prueba vencida no se publica sin elegir vigencia', () async {
    final repo = FakeAdsRepository();
    final vm = AdEditorViewModel(
      ads: repo,
      editing: Ad(
        id: 't',
        imageUrl: 'https://x/a.webp',
        createdAt: DateTime(2020),
        expiresAt: DateTime(2020),
        testers: const ['u1'],
      ),
    );
    const text = (
      title: '',
      detail: '',
      whatsapp: '',
      instagram: '',
      place: null,
    );

    vm.setTesters(null);
    await vm.save.execute(text);
    expect(vm.error, 'La prueba ya venció: elige cuánto tiempo se muestra.');
    expect(repo.updated, isEmpty);

    vm.setDays(3);
    await vm.save.execute(text);
    expect(repo.updated.single.days, 3);
  });
}
