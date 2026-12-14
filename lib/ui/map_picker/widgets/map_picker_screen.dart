import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/map_picker/view_models/map_picker_view_model.dart';
import 'package:taxi_app/widgets/MapaGoogle.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Elegir un punto moviendo el mapa bajo un pin fijo. Devuelve un
/// [MapPick] o `null` si se vuelve atrás.
class MapPickerScreen extends StatelessWidget {
  const MapPickerScreen({
    super.key,
    required this.initial,
    this.title = 'Elige la ubicación',
    this.initialAddress,
  });

  final Coordinates initial;
  final String title;
  final String? initialAddress;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => MapPickerViewModel(
        location: c.read(),
        initial: initial,
        initialAddress: initialAddress,
      ),
      child: _MapPickerView(title: title),
    );
  }
}

class _MapPickerView extends StatefulWidget {
  const _MapPickerView({required this.title});

  final String title;

  @override
  State<_MapPickerView> createState() => _MapPickerViewState();
}

class _MapPickerViewState extends State<_MapPickerView> {
  late final MapPickerViewModel _vm = context.read();
  GoogleMapController? _map;

  @override
  void dispose() {
    _map?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final start = _vm.center;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: widget.title, toolbarHeight: 68),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      RepaintBoundary(
                        child: Mapagoogle(
                          // Zoom de calle: el objetivo es el punto exacto.
                          initialTarget: LatLng(
                            start.latitude,
                            start.longitude,
                          ),
                          initialZoom: 17,
                          onMapCreated: (c) => _map = c,
                          onCameraMove: (p) => _vm.onCameraMove(
                            Coordinates(p.target.latitude, p.target.longitude),
                          ),
                          onCameraIdle: _vm.onCameraIdle,
                          myLocationEnabled: true,
                          myLocationButtonEnabled: true,
                        ),
                      ),
                      const IgnorePointer(child: _CenterPin()),
                    ],
                  ),
                ),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Mueve el mapa hasta el punto exacto',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const _AddressRow(),
                      const SizedBox(height: 16),
                      AppButton(
                        label: 'Confirmar ubicación',
                        onPressed: () =>
                            Navigator.of(context).pop(_vm.confirm()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddressRow extends StatelessWidget {
  const _AddressRow();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (address, resolving) = context
        .select<MapPickerViewModel, (String, bool)>(
          (vm) => (vm.address, vm.isResolving),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Row(
        children: [
          const Icon(Icons.place_rounded, color: AppColores.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              resolving
                  ? 'Buscando dirección…'
                  : (address.isNotEmpty ? address : 'Punto sin dirección'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: resolving ? palette.textSecondary : palette.textPrimary,
              ),
            ),
          ),
          if (resolving) ...[
            const SizedBox(width: 10),
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColores.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pin fijo: la punta (el punto de sombra) queda exactamente en el centro
/// del mapa, que es la coordenada que se confirma.
class _CenterPin extends StatelessWidget {
  const _CenterPin();

  static const double _size = 44;
  static const double _gap = 2;
  static const double _dot = 6;

  @override
  Widget build(BuildContext context) {
    // Sobre el mapa oscuro el punto negro no se veía: va en color de marca.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Transform.translate(
      offset: const Offset(0, -(_size + _gap + _dot) / 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.location_on, size: _size, color: AppColores.primary),
          const SizedBox(height: _gap),
          Container(
            width: _dot,
            height: _dot,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? AppColores.primary : context.palette.overlayDark,
            ),
          ),
        ],
      ),
    );
  }
}
