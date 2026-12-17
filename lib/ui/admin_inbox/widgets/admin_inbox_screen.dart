import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/domain/models/app_suggestion.dart';
import 'package:taxi_app/domain/models/support_chat_summary.dart';
import 'package:taxi_app/domain/models/trip_report.dart';
import 'package:taxi_app/ui/admin_home/widgets/pending_list.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/widgets/completed_trips_body.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/admin_inbox_view_model.dart';
import 'admin_chat_screen.dart';
import 'inbox_tile.dart';

/// Reportes, mensajes de soporte y sugerencias. Pestañas: 0, 1 y 2.
class AdminInboxScreen extends StatefulWidget {
  const AdminInboxScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<AdminInboxScreen> createState() => _AdminInboxScreenState();
}

class _AdminInboxScreenState extends State<AdminInboxScreen> {
  late final _vm = AdminInboxViewModel(
    inbox: context.read(),
    chats: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    initialIndex: widget.initialTab.clamp(0, 2),
    child: Scaffold(
      backgroundColor: context.palette.background,
      appBar: appBarNeutra(
        context,
        titulo: 'Gestión',
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListenableBuilder(
                listenable: _vm,
                builder: (context, _) => tabBarNeutra(
                  context,
                  tabs: [
                    for (final (kind, label) in const [
                      (InboxKind.reports, 'Reportes'),
                      (InboxKind.messages, 'Mensajes'),
                      (InboxKind.suggestions, 'Sugerencias'),
                    ])
                      _CountTab(label: label, count: _vm.unread(kind)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => TabBarView(
            children: [
              _list(
                InboxKind.reports,
                _vm.reports,
                empty: (
                  'Sin reportes',
                  'Aquí llegan los problemas que reporten en un viaje.',
                ),
                icon: Icons.flag_outlined,
                tile: _report,
              ),
              _list(
                InboxKind.messages,
                _vm.conversations,
                empty: ('Sin mensajes', 'Aquí llegan los chats con soporte.'),
                icon: Icons.chat_bubble_outline_rounded,
                tile: _conversation,
              ),
              _list(
                InboxKind.suggestions,
                _vm.suggestions,
                empty: (
                  'Sin sugerencias',
                  'Aquí llegan las opiniones sobre Ride.',
                ),
                icon: Icons.lightbulb_outline_rounded,
                tile: _suggestion,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _list<T>(
    InboxKind kind,
    List<T>? items, {
    required (String, String) empty,
    required IconData icon,
    required Widget Function(T) tile,
  }) {
    if (_vm.failed(kind)) {
      return SingleChildScrollView(
        child: LoadError(
          title: 'No se pudo cargar',
          loading: false,
          onRetry: () => _vm.listen(kind),
        ),
      );
    }
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) {
      return SingleChildScrollView(
        child: EmptyTrips(icon: icon, title: empty.$1, message: empty.$2),
      );
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (_, i) => tile(items[i]),
        ),
      ),
    );
  }

  /// Las hojas muestran lo que se tocó: no cambian con la bandeja.
  static final _still = Listenable.merge(const []);

  String _date(DateTime? date) => date == null ? '' : dateText(date);

  Widget _report(TripReport report) => InboxTile(
    icon: Icons.flag_rounded,
    accent: AppColores.error,
    unread: !report.seen,
    when: _date(report.createdAt),
    title: _reportTitle(report),
    lines: [
      if (report.reasons.isNotEmpty) report.reasons.join(', '),
      if (report.comment.isNotEmpty) report.comment,
    ],
    onTap: () {
      _vm.openReport(report);
      showAdminSheet(
        context,
        title: 'Detalle del reporte',
        listenable: _still,
        builder: (_) => SeccionAgrupada(
          titulo: report.fromDriver
              ? 'Lo envió un conductor'
              : 'Lo envió un cliente',
          children: [
            FilaDato(
              icono: Icons.local_taxi_outlined,
              etiqueta: 'Conductor',
              valor: _reportTitle(report),
            ),
            if (report.reasons.isNotEmpty)
              FilaDato(
                icono: Icons.flag_outlined,
                etiqueta: 'Motivos',
                valor: report.reasons.join(', '),
              ),
            if (report.comment.isNotEmpty)
              FilaDato(
                icono: Icons.notes_rounded,
                etiqueta: 'Comentario',
                valor: report.comment,
              ),
            if (report.createdAt case final date?)
              FilaDato(
                icono: Icons.event_rounded,
                etiqueta: 'Fecha',
                valor: dateText(date),
              ),
          ],
        ),
      );
    },
  );

  String _reportTitle(TripReport report) => report.fromDriver
      ? 'Un conductor reportó un problema'
      : report.driverName.isEmpty
      ? 'Conductor desconocido'
      : report.driverName;

  Widget _conversation(SupportChatSummary chat) => InboxTile(
    icon: chat.isDriver ? Icons.local_taxi_rounded : Icons.person_rounded,
    accent: AppColores.primary,
    unread: chat.unread,
    when: chat.lastMessageAt == null
        ? ''
        : agoText(chat.lastMessageAt!, _vm.now),
    title: chat.displayName,
    lines: [if (chat.lastMessage.isNotEmpty) chat.lastMessage],
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            AdminChatScreen(userId: chat.userId, userName: chat.displayName),
      ),
    ),
  );

  Widget _suggestion(AppSuggestion suggestion) {
    final who = suggestion.fromDriver ? 'Conductor' : 'Cliente';
    return InboxTile(
      icon: suggestion.fromDriver
          ? Icons.local_taxi_rounded
          : Icons.person_rounded,
      accent: AppColores.primary,
      unread: !suggestion.seen,
      when: _date(suggestion.createdAt),
      title: who,
      stars: suggestion.stars,
      lines: [if (suggestion.message.isNotEmpty) suggestion.message],
      onTap: () {
        _vm.openSuggestion(suggestion);
        if (suggestion.message.isEmpty) return;
        showAdminSheet(
          context,
          title: 'Sugerencia',
          listenable: _still,
          builder: (_) => SeccionAgrupada(
            titulo: suggestion.fromDriver ? 'De un conductor' : 'De un cliente',
            children: [
              if (suggestion.stars > 0)
                FilaDato(
                  icono: Icons.star_rounded,
                  etiqueta: 'Calificación',
                  valor: '${suggestion.stars} de 5',
                ),
              FilaDato(
                icono: Icons.notes_rounded,
                etiqueta: 'Mensaje',
                valor: suggestion.message,
              ),
              if (suggestion.createdAt case final date?)
                FilaDato(
                  icono: Icons.event_rounded,
                  etiqueta: 'Fecha',
                  valor: dateText(date),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CountTab extends StatelessWidget {
  const _CountTab({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) => Tab(
    // Con tres pestañas fijas en un teléfono angosto, el número no cabía.
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Badge.count(
        count: count,
        isLabelVisible: count > 0,
        offset: const Offset(14, -4),
        child: Text(label),
      ),
    ),
  );
}
