import 'package:flutter/material.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'app_button.dart';

/// No se pudieron leer los datos: se avisa en vez de mostrarlos vacíos.
class LoadError extends StatelessWidget {
  const LoadError({
    super.key,
    required this.title,
    required this.loading,
    required this.onRetry,
  });

  final String title;
  final bool loading;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        EncabezadoIcono(
          icono: Icons.wifi_off_rounded,
          titulo: title,
          descripcion: 'Revisa tu conexión e inténtalo de nuevo.',
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: AppButton(
            label: 'Reintentar',
            loading: loading,
            onPressed: onRetry,
          ),
        ),
      ],
    ),
  );
}
