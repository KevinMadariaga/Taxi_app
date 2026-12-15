import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

import 'incoming_requests_list.dart';

/// Hoja inferior del inicio: conectarse, esperar o elegir una solicitud.
class DriverSheet extends StatefulWidget {
  const DriverSheet({
    super.key,
    required this.isConnected,
    required this.isLoading,
    required this.isMoto,
    required this.requests,
    required this.isNew,
    required this.onToggleConnection,
    required this.onOpenRequest,
  });

  final bool isConnected;
  final bool isLoading;
  final bool isMoto;
  final List<OpenTripRequest> requests;
  final bool Function(OpenTripRequest request) isNew;
  final VoidCallback onToggleConnection;
  final ValueChanged<OpenTripRequest> onOpenRequest;

  @override
  State<DriverSheet> createState() => _DriverSheetState();
}

class _DriverSheetState extends State<DriverSheet> {
  /// Listado bajado: deja a mano el interruptor para desconectarse aunque
  /// siempre haya solicitudes cerca.
  bool _collapsed = false;

  bool get _hasRequests => widget.isConnected && widget.requests.isNotEmpty;

  @override
  void didUpdateWidget(DriverSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    // La próxima solicitud vuelve a abrir el listado.
    if (!_hasRequests) _collapsed = false;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity != 0) setState(() => _collapsed = velocity > 0);
  }

  @override
  Widget build(BuildContext context) {
    return SheetSurface(
      child: AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _hasRequests
              ? _withRequests(context)
              : [
                  const SizedBox(height: 20),
                  widget.isConnected
                      ? _connected(
                          'Aquí aparecerán las solicitudes a menos '
                          'de ${nearbyRequestsRadiusKm.round()} km.',
                        )
                      : _disconnected(),
                  const SizedBox(height: 16),
                ],
        ),
      ),
    );
  }

  List<Widget> _withRequests(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final count = widget.requests.length;
    final order = widget.requests.any(widget.isNew)
        ? 'La nueva primero'
        : 'La más cercana primero';
    final title = count == 1 ? '1 solicitud cerca' : '$count solicitudes cerca';
    return [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragEnd: _onDragEnd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              label: _collapsed ? 'Ver solicitudes' : 'Bajar el listado',
              excludeSemantics: true,
              child: InkWell(
                onTap: () => setState(() => _collapsed = !_collapsed),
                child: SizedBox(
                  height: 28,
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: context.palette.grey400,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_collapsed)
              _connected('Baja el interruptor para dejar de recibir.')
            else
              RequestsTitle(title: title, order: count > 1 ? order : null),
            const SizedBox(height: 12),
          ],
        ),
      ),
      if (_collapsed)
        AppButton(
          label: 'Ver $title',
          onPressed: () => setState(() => _collapsed = false),
        )
      else
        ConstrainedBox(
          constraints: BoxConstraints(
            // Con tope, para que el mapa siga a la vista también en
            // teléfonos pequeños.
            maxHeight: math.max(
              150,
              math.min(screenHeight * 0.41, screenHeight - 420),
            ),
          ),
          child: IncomingRequestsList(
            requests: widget.requests,
            isNew: widget.isNew,
            onTap: widget.onOpenRequest,
          ),
        ),
      const SizedBox(height: 16),
    ];
  }

  Widget _disconnected() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Expanded(
            child: _Status(
              title: 'Estás desconectado',
              message: 'Conéctate para recibir solicitudes cerca de ti.',
            ),
          ),
          const SizedBox(width: 12),
          Image.asset(
            widget.isMoto ? 'assets/img/moto.png' : 'assets/img/carro.png',
            width: 84,
            height: 84,
            cacheWidth: 252,
            excludeFromSemantics: true,
          ),
        ],
      ),
      const SizedBox(height: 12),
      AppButton(
        label: 'Conectarme',
        loading: widget.isLoading,
        onPressed: widget.onToggleConnection,
      ),
    ],
  );

  Widget _connected(String message) => Row(
    children: [
      Expanded(
        child: _Status(title: 'Estás conectado', message: message),
      ),
      const SizedBox(width: 12),
      if (widget.isLoading)
        const SizedBox.square(
          dimension: 48,
          child: Padding(
            padding: EdgeInsets.all(12),
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        )
      else
        Semantics(
          label: 'Recibir solicitudes',
          child: Transform.scale(
            scale: 1.15,
            child: Switch(
              value: true,
              activeThumbColor: Colors.white,
              activeTrackColor: AppColores.success,
              onChanged: (_) => widget.onToggleConnection(),
            ),
          ),
        ),
    ],
  );
}

class _Status extends StatelessWidget {
  const _Status({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: TextStyle(
          fontSize: 22,
          height: 1.15,
          fontWeight: FontWeight.w800,
          color: context.palette.textPrimary,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        message,
        style: TextStyle(
          fontSize: 15,
          height: 1.35,
          color: context.palette.textSecondary,
        ),
      ),
    ],
  );
}

/// Fondo de las hojas que suben sobre el mapa, con el contenido centrado en
/// pantallas anchas.
class SheetSurface extends StatelessWidget {
  const SheetSurface({super.key, required this.child});

  static const _radius = BorderRadius.vertical(top: Radius.circular(24));

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: _radius,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.14),
          blurRadius: 20,
          offset: const Offset(0, -4),
        ),
      ],
    ),
    child: Material(
      color: context.palette.surface,
      borderRadius: _radius,
      clipBehavior: Clip.antiAlias,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: child,
          ),
        ),
      ),
    ),
  );
}
