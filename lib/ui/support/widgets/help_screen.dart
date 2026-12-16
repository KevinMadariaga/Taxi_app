import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'faqs.dart';

/// Preguntas frecuentes con buscador. Misma pantalla para cliente y
/// conductor; cambian las preguntas.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, required this.isDriver});

  final bool isDriver;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String _query = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final query = _query.toLowerCase().trim();
    final results = (widget.isDriver ? driverFaqs : clientFaqs)
        .where(
          (p) =>
              query.isEmpty ||
              p.question.toLowerCase().contains(query) ||
              p.answer.toLowerCase().contains(query),
        )
        .toList();

    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: 'Ayuda'),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '¿En qué te ayudamos?',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _searchController,
                    focusNode: _searchFocusNode,
                    onTapOutside: (_) => _searchFocusNode.unfocus(),
                    onChanged: (v) => setState(() => _query = v),
                    style: TextStyle(color: palette.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Buscar una pregunta',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: palette.textSecondary,
                      ),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Borrar búsqueda',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (results.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        children: [
                          Icon(
                            Icons.search_off_rounded,
                            size: 40,
                            color: palette.textSecondary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No encontramos esa pregunta.',
                            style: TextStyle(color: palette.textSecondary),
                          ),
                        ],
                      ),
                    )
                  else
                    SeccionAgrupada(
                      titulo: 'Preguntas frecuentes',
                      children: [for (final p in results) _FaqTile(faq: p)],
                    ),
                  const SizedBox(height: 18),
                  SeccionAgrupada(
                    titulo: '¿Necesitas más ayuda?',
                    children: [
                      FilaOpcion(
                        icono: Icons.support_agent_rounded,
                        titulo: 'Hablar con soporte',
                        subtitulo: 'Escríbenos por el chat de la app',
                        destacado: true,
                        onTap: () => Navigator.of(context).pushNamed(
                          RutasApp.soporteChat,
                          arguments: {
                            'userType': widget.isDriver
                                ? 'conductor'
                                : 'cliente',
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.faq});

  final Faq faq;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Theme(
      // Sin las líneas que `ExpansionTile` dibuja arriba y abajo al abrirse:
      // la tarjeta ya separa las filas.
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        iconColor: AppColores.primary,
        collapsedIconColor: palette.textSecondary,
        expandedAlignment: Alignment.centerLeft,
        title: Text(
          faq.question,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
        children: [
          Text(
            faq.answer,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
