import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/domain/models/app_suggestion.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/domain/models/support_chat_summary.dart';
import 'package:taxi_app/domain/models/trip_report.dart';
import 'package:taxi_app/ui/admin_inbox/view_models/admin_chat_view_model.dart';
import 'package:taxi_app/ui/admin_inbox/view_models/admin_inbox_view_model.dart';
import 'package:taxi_app/ui/admin_inbox/widgets/admin_chat_screen.dart';
import 'package:taxi_app/ui/admin_inbox/widgets/admin_inbox_screen.dart';

import '../../../testing/fakes/fake_admin_inbox_repository.dart';
import '../../../testing/fakes/fake_support_chat_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';

const _report = TripReport(
  id: 'r1',
  driverName: 'Luis Pérez',
  reasons: ['Manejo peligroso'],
  comment: 'Iba muy rápido',
);
const _suggestion = AppSuggestion(
  id: 's1',
  fromDriver: true,
  message: 'Me gusta la app',
  stars: 4,
);
const _chat = SupportChatSummary(
  userId: 'u7',
  userName: 'Ana Gómez',
  lastMessage: '¿Cómo cambio mi foto?',
  unread: true,
);

void main() {
  late FakeAdminInboxRepository inbox;
  late FakeSupportChatRepository chats;

  setUpAll(setupFirebaseForTests);

  setUp(() {
    inbox = FakeAdminInboxRepository();
    chats = FakeSupportChatRepository();
  });

  group('AdminInboxViewModel', () {
    test('cuenta lo no revisado y marca visto al abrir', () async {
      inbox.counts.addAll({
        InboxKind.reports: 1,
        InboxKind.messages: 1,
        InboxKind.suggestions: 1,
      });
      final vm = AdminInboxViewModel(inbox: inbox, chats: chats);
      addTearDown(vm.dispose);
      inbox.reports.add([_report, const TripReport(id: 'r2', seen: true)]);
      inbox.suggestions.add([_suggestion]);
      chats.conversations.add([_chat]);
      await Future<void>.delayed(Duration.zero);

      expect(vm.unread(InboxKind.reports), 1);
      expect(vm.unread(InboxKind.messages), 1);
      expect(vm.unread(InboxKind.suggestions), 1);

      vm.openReport(_report);
      vm.openReport(const TripReport(id: 'r2', seen: true));
      vm.openSuggestion(_suggestion);
      expect(inbox.seen, ['reporte r1', 'sugerencia s1']);
    });

    test('sin red: lo dice y reintenta', () async {
      inbox.fail = true;
      final vm = AdminInboxViewModel(inbox: inbox, chats: chats);
      addTearDown(vm.dispose);
      await Future<void>.delayed(Duration.zero);
      expect(vm.failed(InboxKind.reports), isTrue);

      inbox.fail = false;
      vm.listen(InboxKind.reports);
      expect(vm.failed(InboxKind.reports), isFalse);
      inbox.reports.add([_report]);
      await Future<void>.delayed(Duration.zero);
      expect(vm.reports, hasLength(1));
    });
  });

  group('AdminChatViewModel', () {
    test('queda leído al abrir, no con cada mensaje', () async {
      final vm = AdminChatViewModel(userId: 'u7', chats: chats);
      addTearDown(vm.dispose);
      expect(chats.readBySupport, ['u7'], reason: 'al abrir');

      // Con el teléfono bloqueado lo nuevo debe seguir avisando.
      chats.emit([const ChatMessage(id: 'm1', senderId: 'u7', text: 'hola')]);
      await Future<void>.delayed(Duration.zero);
      expect(chats.readBySupport, ['u7']);

      chats.emit([
        const ChatMessage(id: 'm1', senderId: 'u7', text: 'hola'),
        const ChatMessage(id: 'm2', senderId: '', text: 'Dime'),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(chats.readBySupport, ['u7']);

      expect((await vm.reply('Con gusto')).runtimeType.toString(), 'Ok<void>');
      expect(chats.replies.single, (userId: 'u7', text: 'Con gusto'));
    });

    test('avisa si el usuario lleva 10 minutos sin escribir', () async {
      var now = DateTime(2026, 12, 17, 10);
      final vm = AdminChatViewModel(userId: 'u7', chats: chats, now: () => now);
      addTearDown(vm.dispose);
      chats.emit([
        ChatMessage(id: 'm1', senderId: 'u7', text: 'hola', sentAt: now),
        ChatMessage(id: 'm2', senderId: '', text: 'Dime', sentAt: now),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(vm.userIdle, isFalse);

      now = now.add(const Duration(minutes: 10));
      expect(vm.userIdle, isTrue);
    });
  });

  group('AdminInboxScreen', () {
    late ScreenFakes fakes;

    setUp(() => fakes = ScreenFakes());

    for (final variant in screenVariants) {
      testWidgets('pestañas, detalle y chat (${variant.size.width}, '
          'oscuro: ${variant.dark})', (tester) async {
        await fakes.pump(
          tester,
          const AdminInboxScreen(),
          variant: variant,
          settle: false,
          providers: [Provider<AdminInboxRepository>.value(value: inbox)],
        );
        inbox.reports.add([_report]);
        inbox.suggestions.add([_suggestion]);
        fakes.support.conversations.add([_chat]);
        await tester.pumpAndSettle();

        expect(find.text('Luis Pérez'), findsOneWidget);
        await tester.tap(find.text('Luis Pérez'));
        await tester.pumpAndSettle();
        expect(find.text('Detalle del reporte'), findsOneWidget);
        expect(inbox.seen, ['reporte r1']);
        expect(tester.takeException(), isNull);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Sugerencias'));
        await tester.pumpAndSettle();
        expect(find.text('Me gusta la app'), findsOneWidget);

        await tester.tap(find.text('Mensajes'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ana Gómez'));
        // El chat queda cargando: no se asienta.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(AdminChatScreen), findsOneWidget);
        fakes.support.emit([
          const ChatMessage(id: 'm1', senderId: 'u7', text: 'hola'),
        ]);
        await tester.pump();
        expect(fakes.support.readBySupport, ['u7']);
        expect(find.text('hola'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
