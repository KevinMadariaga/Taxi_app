import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

class LegalDocumentsScreen extends StatelessWidget {
  const LegalDocumentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBarNeutra(context, titulo: 'Documentos legales'),
      backgroundColor: context.palette.background,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        children: const [
          _LegalCard(
            title: 'Términos y condiciones',
            content:
                'Condiciones de uso de Ride para pasajeros y conductores: viajes, pagos, cancelaciones y responsabilidades.',
            asset: 'assets/legal/terminos_condiciones.txt',
          ),
          SizedBox(height: 12),
          _LegalCard(
            title: 'Política de privacidad',
            content:
                'Cómo recopilamos, usamos, compartimos y protegemos tu información personal.',
            asset: 'assets/legal/politica_privacidad.txt',
          ),
        ],
      ),
    );
  }
}

class _LegalDocumentScreen extends StatelessWidget {
  const _LegalDocumentScreen({required this.title, required this.asset});

  final String title;
  final String asset;

  static final _heading = RegExp(r'^(\d+(\.\d+)*\.?\s|[A-ZÁÉÍÓÚÑ ]{8,}$)');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBarNeutra(context, titulo: title),
      backgroundColor: context.palette.background,
      body: FutureBuilder<String>(
        future: rootBundle.loadString(asset),
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('No se pudo cargar el documento.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final lines = snap.data!
              .split('\n')
              .map((l) => l.trim())
              .where((l) => l.isNotEmpty)
              .toList();
          return SelectionArea(
            child: ListView.builder(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                32 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              itemCount: lines.length,
              itemBuilder: (context, i) {
                final line = lines[i];
                final isHeading = line.length < 60 && _heading.hasMatch(line);
                return Padding(
                  padding: EdgeInsets.only(
                    top: isHeading && i > 0 ? 14 : 0,
                    bottom: 6,
                    left: line.startsWith('•') ? 8 : 0,
                  ),
                  child: Text(
                    line,
                    style: TextStyle(
                      fontSize: isHeading ? 16 : 14,
                      fontWeight: isHeading
                          ? FontWeight.w700
                          : FontWeight.normal,
                      color: isHeading
                          ? context.palette.textPrimary
                          : context.palette.textSecondary,
                      height: 1.4,
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _LegalCard extends StatelessWidget {
  const _LegalCard({
    required this.title,
    required this.content,
    required this.asset,
  });

  final String title;
  final String content;
  final String asset;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.palette.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _LegalDocumentScreen(title: title, asset: asset),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: context.palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      content,
                      style: TextStyle(
                        fontSize: 14,
                        color: context.palette.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: context.palette.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
