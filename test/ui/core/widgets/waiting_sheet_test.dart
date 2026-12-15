import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/core/widgets/waiting_sheet.dart';

class _Trip extends StatefulWidget {
  const _Trip(this.visible);

  final ValueNotifier<bool> visible;

  @override
  State<_Trip> createState() => _TripState();
}

class _TripState extends State<_Trip> with WaitingSheetHost {
  @override
  void initState() {
    super.initState();
    widget.visible.addListener(_sync);
  }

  void _sync() => syncWaitingSheet(
    visible: widget.visible.value,
    listenable: widget.visible,
    builder: (_) => WaitingSheet(
      title: 'Espera',
      message: 'Un momento',
      action: 'Seguir',
      secondsLeft: 65,
      error: 'Sin conexión',
      onAction: () {
        // Los dos caminos que la cierran a la vez: el botón y el estado.
        widget.visible.value = false;
        closeWaitingSheet();
      },
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    // La pantalla real también se redibuja con cada cambio del viaje.
    body: ValueListenableBuilder(
      valueListenable: widget.visible,
      builder: (_, _, _) => const Text('Viaje'),
    ),
  );
}

void main() {
  testWidgets('se abre, se cierra y nunca se lleva la pantalla del viaje', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final visible = ValueNotifier(false);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => _Trip(visible))),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    for (var i = 0; i < 2; i++) {
      visible.value = true;
      await tester.pumpAndSettle();
      expect(find.text('01:05'), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);

      await tester.tap(find.text('Seguir'));
      await tester.pumpAndSettle();
      expect(find.text('Espera'), findsNothing);
      expect(find.text('Viaje'), findsOneWidget);
    }

    // Se retiró antes de alcanzar a abrirse: no queda una hoja sin salida.
    visible.value = true;
    visible.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Espera'), findsNothing);
    expect(find.text('Viaje'), findsOneWidget);
  });

  testWidgets('con otra pantalla encima se quita solo la hoja', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final visible = ValueNotifier(false);
    await tester.pumpWidget(MaterialApp(home: _Trip(visible)));
    visible.value = true;
    await tester.pumpAndSettle();

    // El botón atrás no la cierra.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Espera'), findsOneWidget);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Chat')),
      ),
    );
    await tester.pumpAndSettle();
    visible.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Chat'), findsOneWidget);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('Espera'), findsNothing);
    expect(find.text('Viaje'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
