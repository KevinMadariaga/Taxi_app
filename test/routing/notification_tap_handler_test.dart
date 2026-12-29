import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_navigator.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/ui/app_update/widgets/mandatory_update_screen.dart';
import 'package:taxi_app/ui/admin_inbox/widgets/admin_inbox_screen.dart';
import 'package:taxi_app/routing/notification_tap_handler.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';

import 'package:taxi_app/data/services/notifications/notification_inbox_service.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/inbox_notification.dart';
import 'package:taxi_app/widgets/campana_notificaciones.dart';

import '../../testing/fakes/fake_session_repository.dart';
import '../test_helpers/firebase_test_setup.dart';

class _Pushed extends NavigatorObserver {
  final routes = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.add(route);
}

void main() {
  setUpAll(setupFirebaseForTests);

  testWidgets('cada notificación abre su pantalla', (tester) async {
    final pushed = _Pushed();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigatorKey,
        navigatorObservers: [pushed],
        home: const Text('inicio'),
      ),
    );
    final context = tester.element(find.text('inicio'));
    // Sin `pump` no se construye: basta con saber qué pantalla es.
    Widget? open(String? payload) {
      pushed.routes.clear();
      handleNotificationTap(payload);
      if (pushed.routes.isEmpty) return null;
      return (pushed.routes.single as MaterialPageRoute<dynamic>).builder(
        context,
      );
    }

    expect((open('admin_hub:2')! as AdminInboxScreen).initialTab, 2);
    final chat = open('viaje_chat:v1:u1:conductor')! as TripChatScreen;
    expect(chat.tripId, 'v1');
    expect(chat.currentUserId, 'u1');
    expect(chat.otherPartyLabel, 'conductor');

    for (final payload in [null, '', 'desconocido', 'viaje_chat:v1']) {
      expect(open(payload), isNull, reason: '$payload');
    }

    appNavigatorKey.currentState!.popUntil((route) => route.isFirst);
  });

  testWidgets('tocar un push abre su pantalla sin sacar a nadie de un viaje', (
    tester,
  ) async {
    final session = FakeSessionRepository()..activeTrip = 'v1';
    await tester.pumpWidget(
      Provider<SessionRepository>.value(
        value: session,
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          home: const Text('inicio'),
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Text('${settings.name} ${settings.arguments}'),
          ),
        ),
      ),
    );
    final nav = appNavigatorKey.currentState!;
    Future<void> tap(Map<String, dynamic> data) async {
      handlePushTap(data);
      await tester.pumpAndSettle();
    }

    for (final (type, tab) in [
      ('reporte', 0),
      ('emergencia', 0),
      ('soporte_chat', 1),
      ('sugerencia', 2),
    ]) {
      await tap({'type': type});
      expect(find.text('${RutasApp.adminHub} {initialTab: $tab}'), findsOne);
      nav.pop();
      await tester.pumpAndSettle();
    }

    nav.push(MaterialPageRoute<void>(builder: (_) => const Text('viaje')));
    await tester.pumpAndSettle();
    for (final type in [
      'trip_status_change',
      'contraoferta',
      'completar_perfil',
      'completar_fotos',
      'completar_conductor',
      null,
    ]) {
      await tap({'type': type});
      expect(find.text('viaje'), findsOne, reason: '$type');
    }
    for (final type in [
      'nueva_solicitud',
      'membresia_por_vencer',
      'membresia_activada',
    ]) {
      await tap({'type': type});
      expect(find.text('viaje'), findsOne, reason: type);
    }
    session.activeTrip = null;
    // Los avisos viejos de membresía llevan al inicio, sin pantalla de
    // membresía (spec 001 RF-3).
    for (final type in [
      'nueva_solicitud',
      'membresia_por_vencer',
      'membresia_activada',
    ]) {
      await tap({'type': type});
      expect(find.text('inicio'), findsOne, reason: type);
    }

    // Registro a medias: a las fotos que faltan.
    await tap({'type': 'completar_fotos'});
    expect(find.text('${RutasApp.validarIdentidad} null'), findsOne);
    nav.pop();
    await tester.pumpAndSettle();

    // Recarga acreditada: a "Mis comisiones", por push o por el aviso local.
    await tap({'type': 'recarga_acreditada', 'referencia': 'r1'});
    expect(find.text('${RutasApp.saldoConductor} null'), findsOne);
    nav.pop();
    await tester.pumpAndSettle();
    final payload = payloadFor({'type': 'recarga_acreditada'});
    expect(payload, 'recarga_acreditada');
    handleNotificationTap(payload);
    await tester.pumpAndSettle();
    expect(find.text('${RutasApp.saldoConductor} null'), findsOne);
    // Ya en "Mis comisiones", ni el aviso ni el push apilan otra.
    handleNotificationTap(payload);
    await tap({'type': 'recarga_acreditada'});
    // Con movimientos y su detalle encima, vuelve a la que ya estaba.
    for (var i = 0; i < 2; i++) {
      nav.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: RutasApp.saldoConductorDetalle),
          builder: (_) => const Text('movimientos'),
        ),
      );
    }
    await tester.pumpAndSettle();
    await tap({'type': 'recarga_acreditada'});
    expect(find.text('movimientos'), findsNothing);
    expect(find.text('${RutasApp.saldoConductor} null'), findsOne);
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('inicio'), findsOne);

    // Identidad rechazada o desbloqueada: a "Validar identidad" (spec 002).
    for (final type in ['identidad_rechazada', 'identidad_desbloqueada']) {
      await tap({'type': type, 'entidad': 'c1'});
      expect(find.text('${RutasApp.validarIdentidad} null'), findsOne);
      nav.pop();
      await tester.pumpAndSettle();
    }

    // Con la app abierta el aviso lo dibuja la app: el payload lleva al
    // mismo lugar que el push.
    for (final type in ['identidad_rechazada', 'identidad_desbloqueada']) {
      final payload = payloadFor({'type': type, 'entidad': 'c1'});
      expect(payload, type);
      handleNotificationTap(payload);
      await tester.pumpAndSettle();
      expect(find.text('${RutasApp.validarIdentidad} null'), findsOne);
      nav.pop();
      await tester.pumpAndSettle();
    }
    // Nuevo conductor por validar: a la lista del administrador, por push o
    // por el aviso con la app abierta.
    await tap({'type': 'identidad_por_revisar', 'entidad': 'c1'});
    expect(find.text('${RutasApp.adminIdentidad} null'), findsOne);
    nav.pop();
    await tester.pumpAndSettle();
    handleNotificationTap(payloadFor({'type': 'identidad_por_revisar'}));
    await tester.pumpAndSettle();
    expect(find.text('${RutasApp.adminIdentidad} null'), findsOne);
    nav.pop();
    await tester.pumpAndSettle();

    // El de un cliente, en su pestaña.
    const client = {'type': 'identidad_por_revisar', 'rol': 'cliente'};
    await tap(client);
    expect(find.text('${RutasApp.adminIdentidad} {clients: true}'), findsOne);
    nav.pop();
    await tester.pumpAndSettle();
    handleNotificationTap(payloadFor(client));
    await tester.pumpAndSettle();
    expect(find.text('${RutasApp.adminIdentidad} {clients: true}'), findsOne);
    nav.pop();
    await tester.pumpAndSettle();
    // Las solicitudes, al inicio del panel.
    for (final type in ['solicitud_admin', 'solicitud_sin_aceptar']) {
      expect(
        payloadFor({'type': type, 'solicitudId': 's1'}),
        'admin_conductores',
      );
    }

    final approved = payloadFor({'type': 'identidad_aprobada'});
    expect(approved, 'identidad_aprobada');
    nav.push(MaterialPageRoute<void>(builder: (_) => const Text('otra')));
    await tester.pumpAndSettle();
    handleNotificationTap(approved);
    await tester.pumpAndSettle();
    // Aprobada: al inicio del conductor (la raíz).
    expect(find.text('otra'), findsNothing);

    // Registro y tarjeta (004 D-30): a la raíz, donde están sus avisos; por
    // push o por el aviso con la app abierta.
    for (final type in [
      'identidad_registro_aprobado',
      'identidad_registro_rechazado',
      'identidad_tarjeta_aprobada',
      'identidad_tarjeta_rechazada',
    ]) {
      nav.push(MaterialPageRoute<void>(builder: (_) => const Text('otra')));
      await tester.pumpAndSettle();
      await tap({'type': type});
      expect(find.text('otra'), findsNothing, reason: type);
      nav.push(MaterialPageRoute<void>(builder: (_) => const Text('otra')));
      await tester.pumpAndSettle();
      handleNotificationTap(payloadFor({'type': type}));
      await tester.pumpAndSettle();
      expect(find.text('otra'), findsNothing, reason: type);
    }
    session.activeTrip = 'v1';
    nav.push(MaterialPageRoute<void>(builder: (_) => const Text('viaje')));
    await tester.pumpAndSettle();
    await tap({'type': 'identidad_tarjeta_rechazada'});
    expect(find.text('viaje'), findsOne);
  });

  testWidgets('el aviso viejo de "Ser conductor" no abre el formulario a un '
      'conductor', (tester) async {
    final session = FakeSessionRepository();
    final pushed = _Pushed();
    await tester.pumpWidget(
      Provider<SessionRepository>.value(
        value: session,
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          navigatorObservers: [pushed],
          home: const Scaffold(body: CampanaNotificaciones()),
        ),
      ),
    );
    pushed.routes.clear();

    session.cached = const CachedSession(role: UserRole.driver);
    handlePushTap({'type': 'completar_conductor'});
    await tester.pumpAndSettle();
    expect(pushed.routes, isEmpty);

    // Desde la campana: solo se cierra la lista.
    NotificationInboxService.instance.items.value = [
      InboxNotification(
        id: 'n1',
        title: 'Termina tu registro de conductor',
        body: '',
        type: 'completar_conductor',
        date: DateTime(2026, 12, 25),
      ),
    ];
    addTearDown(() => NotificationInboxService.instance.items.value = const []);
    await tester.tap(find.byType(CampanaNotificaciones));
    await tester.pumpAndSettle();
    pushed.routes.clear();
    await tester.tap(find.text('Termina tu registro de conductor'));
    await tester.pumpAndSettle();
    expect(pushed.routes, isEmpty);
    expect(find.text('Notificaciones'), findsNothing);

    // A un cliente sí. Sin `pump`: basta con saber que se abre.
    session.cached = const CachedSession(role: UserRole.client);
    handlePushTap({'type': 'completar_conductor'});
    await tester.idle();
    expect(pushed.routes, hasLength(1));
    appNavigatorKey.currentState!.pop();
  });

  testWidgets(
    'con la actualización obligatoria abierta ningún toque la quita ni la tapa',
    (tester) async {
      final session = FakeSessionRepository();
      final pushed = _Pushed();
      await tester.pumpWidget(
        Provider<SessionRepository>.value(
          value: session,
          child: MaterialApp(
            navigatorKey: appNavigatorKey,
            navigatorObservers: [pushed],
            builder: (_, child) => MandatoryUpdateOverlay(child: child!),
            home: const Text('inicio'),
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              builder: (_) => Text('${settings.name}'),
            ),
          ),
        ),
      );
      addTearDown(() => mandatoryUpdate.value = null);
      showMandatoryUpdate(
        const AppUpdate(
          installedVersion: '1.0.0',
          hasUpdate: true,
          isMandatory: true,
        ),
        onUpdate: () async => true,
      );
      await tester.pumpAndSettle();
      expect(find.byType(MandatoryUpdateScreen), findsOne);
      pushed.routes.clear();

      for (final payload in [
        'admin_hub:1',
        'admin_conductores',
        'nueva_solicitud:v1',
        'membresia_por_vencer',
        'promo:p1',
        'soporte_chat',
        'recarga_acreditada',
        'identidad_rechazada',
        'identidad_aprobada',
        'identidad_por_revisar',
        'viaje_chat:v1:u1:conductor',
      ]) {
        handleNotificationTap(payload);
        await tester.pumpAndSettle();
        expect(find.byType(MandatoryUpdateScreen), findsOne, reason: payload);
      }
      for (final type in [
        'solicitud_conductor',
        'nuevo_cliente',
        'solicitud_activacion',
        'solicitud_admin',
        'solicitud_sin_aceptar',
        'nueva_solicitud',
        'promo',
        'soporte_chat_respuesta',
        'membresia_activada',
        'membresia_por_vencer',
        'recarga_acreditada',
        'identidad_rechazada',
        'identidad_desbloqueada',
        'identidad_aprobada',
        'identidad_por_revisar',
        'reporte',
        'emergencia',
        'soporte_chat',
        'sugerencia',
      ]) {
        handlePushTap({'type': type, 'promocionId': 'p1'});
        await tester.pumpAndSettle();
        expect(find.byType(MandatoryUpdateScreen), findsOne, reason: type);
      }
      expect(pushed.routes, isEmpty);
      expect(PushService.instance.promotionToOpen.value, isNull);
    },
  );
}
