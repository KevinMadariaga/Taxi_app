import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:provider/provider.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/casos_uso/buscar_destinos_usecase.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/presentacion/vistas/seleccionar_ubicacion_mapa_view.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/presentacion/vistas/widgets/etiqueta_favorito_dialog.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/ui/pickup_location/view_models/pickup_location_view_model.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// "¿Dónde te recogemos?": cambia el punto de recogida desde el inicio.
/// Devuelve un [PickupSelection] o `null` si se vuelve atrás.
class PickupLocationScreen extends StatelessWidget {
  const PickupLocationScreen({super.key, this.currentLocation});

  /// Posición que ya tiene el inicio (evita esperar al GPS).
  final Coordinates? currentLocation;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => PickupLocationViewModel(
        location: c.read(),
        favorites: c.read(),
        recentPlaces: c.read(),
        placeSearch: c.read(),
        currentLocation: currentLocation,
      )..load.execute(),
      child: const _PickupLocationView(),
    );
  }
}

class _PickupLocationView extends StatefulWidget {
  const _PickupLocationView();

  @override
  State<_PickupLocationView> createState() => _PickupLocationViewState();
}

class _PickupLocationViewState extends State<_PickupLocationView> {
  late final PickupLocationViewModel _vm = context.read();
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _finish(PickupSelection selection) =>
      Navigator.of(context).pop(selection);

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  LatLng get _mapStart {
    final here = _vm.currentLocation;
    return here == null
        ? BuscarDestinosUseCase.ocanaCenter
        : LatLng(here.latitude, here.longitude);
  }

  Future<({Coordinates position, String address})?> _pickOnMap(
    String title,
  ) async {
    FocusScope.of(context).unfocus();
    final picked = await Navigator.of(context).push<SeleccionUbicacionResult>(
      MaterialPageRoute(
        builder: (_) => SeleccionarUbicacionMapaView(
          ubicacionInicial: _mapStart,
          titulo: title,
        ),
      ),
    );
    if (picked == null) return null;
    final address = picked.direccion?.trim() ?? '';
    return (
      position: Coordinates(
        picked.position.latitude,
        picked.position.longitude,
      ),
      address: address.isNotEmpty ? address : textoSinDireccion,
    );
  }

  Future<void> _onMapTap() async {
    final picked = await _pickOnMap('Elige el punto de recogida');
    if (picked == null || !mounted) return;
    _finish((
      position: picked.position,
      name: picked.address,
      address: picked.address,
      isCurrentLocation: false,
    ));
  }

  Future<void> _onAddFavorite() async {
    final picked = await _pickOnMap('Elige la ubicación del favorito');
    if (picked == null || !mounted) return;
    final name = await mostrarEtiquetaFavoritoDialog(context);
    if (name == null || !mounted) return;
    await _vm.addFavorite.execute((
      name: name,
      address: picked.address,
      position: picked.position,
    ));
    _snack(
      _vm.addFavorite.result is Ok
          ? '"$name" guardado en favoritos.'
          : 'No se pudo guardar.',
    );
  }

  Future<void> _onSuggestionTap(PlaceSuggestion place) async {
    FocusScope.of(context).unfocus();
    await _vm.resolve.execute(place);
    if (!mounted) return;
    final position = switch (_vm.resolve.result) {
      Ok(:final value) => value,
      _ => null,
    };
    if (position == null) {
      _snack('No se pudo obtener esa ubicación. Prueba con otra.');
      return;
    }
    _finish((
      position: position,
      name: place.name,
      address: place.address,
      isCurrentLocation: false,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    final hPad = isTablet ? 32.0 : 20.0;
    return Scaffold(
      backgroundColor: palette.background,
      // Barra neutra: fija también el color de la barra de estado (con un
      // `AppBar` suelto salía el amarillo de marca del tema).
      appBar: appBarNeutra(context, titulo: '¿Dónde te recogemos?'),
      // Anclado arriba: con el teclado abierto solo se acorta la lista.
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 8),
                child: _SearchField(
                  controller: _search,
                  onChanged: (text) {
                    _vm.search(text);
                    setState(() {});
                  },
                  onClear: () {
                    _search.clear();
                    _vm.search('');
                    setState(() {});
                  },
                ),
              ),
              Selector<PickupLocationViewModel, bool>(
                selector: (_, vm) => vm.isSearching || vm.resolve.running,
                builder: (_, busy, _) => busy
                    ? const LinearProgressIndicator(
                        minHeight: 2,
                        color: AppColores.primary,
                      )
                    : const SizedBox(height: 2),
              ),
              Expanded(
                child: Consumer<PickupLocationViewModel>(
                  builder: (_, vm, _) => vm.query.isEmpty
                      ? _buildSections(vm, hPad)
                      : _buildSuggestions(vm, hPad),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuggestions(PickupLocationViewModel vm, double hPad) {
    if (vm.suggestions.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 0),
        child: Text(
          vm.isSearching ? 'Buscando…' : 'Sin resultados para "${vm.query}".',
          style: TextStyle(fontSize: 14, color: context.palette.textSecondary),
        ),
      );
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(hPad - 8, 8, hPad - 8, 24),
      children: [
        for (final place in vm.suggestions)
          _PlaceRow(
            icon: Icons.place_outlined,
            title: place.name,
            subtitle: place.address == place.name ? null : place.address,
            onTap: () => _onSuggestionTap(place),
          ),
      ],
    );
  }

  Widget _buildSections(PickupLocationViewModel vm, double hPad) {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(hPad - 8, 8, hPad - 8, 24),
      children: [
        const _SectionTitle('Favoritos'),
        for (final f in vm.favorites)
          _PlaceRow(
            icon: f.name.trim().toLowerCase() == 'casa'
                ? Icons.home_rounded
                : Icons.star_rounded,
            title: f.name,
            subtitle: f.address == f.name ? null : f.address,
            onTap: () => _finish((
              position: f.position,
              name: f.name,
              address: f.address,
              isCurrentLocation: false,
            )),
          ),
        _PlaceRow(
          icon: Icons.add_rounded,
          title: 'Agregar favorito',
          subtitle: 'Casa, trabajo o un sitio frecuente',
          highlighted: true,
          onTap: _onAddFavorite,
        ),
        const _Divider(),
        _PlaceRow(
          icon: Icons.my_location_rounded,
          title: 'Ubicación actual',
          subtitle: vm.currentAddress ?? 'Usar el GPS del teléfono',
          highlighted: true,
          onTap: () => _finish((
            position: vm.currentLocation,
            name: 'Ubicación actual',
            address: vm.currentAddress ?? '',
            isCurrentLocation: true,
          )),
        ),
        if (vm.recentPlaces.isNotEmpty) ...[
          const _Divider(),
          const _SectionTitle('Recientes'),
          for (final r in vm.recentPlaces)
            _PlaceRow(
              icon: Icons.history_rounded,
              title: r.name,
              subtitle: r.address == r.name ? null : r.address,
              onTap: () => _finish((
                position: r.position,
                name: r.name,
                address: r.address,
                isCurrentLocation: false,
              )),
            ),
        ],
        const _Divider(),
        _PlaceRow(
          icon: Icons.map_outlined,
          title: 'Elegir en el mapa',
          subtitle: 'Mueve el mapa hasta el punto exacto',
          highlighted: true,
          onTap: _onMapTap,
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: palette.grey300),
    );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      cursorColor: AppColores.primary,
      style: TextStyle(fontSize: 16, color: palette.textPrimary),
      decoration: InputDecoration(
        hintText: 'Buscar ubicación',
        hintStyle: TextStyle(color: palette.textSecondary),
        filled: true,
        fillColor: palette.surface,
        prefixIcon: const Icon(Icons.search_rounded, color: AppColores.primary),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Borrar',
                onPressed: onClear,
                icon: Icon(Icons.close_rounded, color: palette.textSecondary),
              ),
        border: border,
        enabledBorder: border,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColores.primary, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: context.palette.textPrimary,
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Divider(
    height: 20,
    indent: 8,
    endIndent: 8,
    color: context.palette.grey300.withValues(alpha: 0.7),
  );
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  /// Acción (agregar, GPS, mapa): ícono en color de marca.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: highlighted
                    ? AppColores.primary.withValues(alpha: 0.16)
                    : palette.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 22,
                color: highlighted ? AppColores.primary : palette.textPrimary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
