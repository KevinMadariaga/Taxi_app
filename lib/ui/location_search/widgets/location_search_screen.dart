import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:provider/provider.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/casos_uso/buscar_destinos_usecase.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/presentacion/vistas/seleccionar_ubicacion_mapa_view.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/ui/location_search/view_models/location_search_view_model.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'package:taxi_app/widgets/confirmar_dialog.dart';

import 'destination_panel.dart';
import 'favorite_name_dialog.dart';

/// Buscar un lugar: texto, favoritos, ubicación actual, mapa, pegar una
/// ubicación y recientes.
///
/// Sin [onPicked] se cierra devolviendo el [PlacePick]; con él, la pantalla
/// sigue abierta debajo (al volver de confirmar el viaje se regresa aquí).
class LocationSearchScreen extends StatelessWidget {
  const LocationSearchScreen({
    super.key,
    required this.title,
    required this.mapTitle,
    this.searchHint = 'Buscar ubicación',
    this.currentLocation,
    this.mapStart,
    this.showCurrentLocation = false,
    this.rememberPicks = false,
    this.destinationLayout = false,
    this.onPicked,
  });

  final String title;

  /// Título del mapa de "Elegir en el mapa".
  final String mapTitle;
  final String searchHint;

  /// Posición que ya se tiene (evita esperar al GPS).
  final Coordinates? currentLocation;

  /// Dónde arranca el mapa; por defecto, [currentLocation].
  final Coordinates? mapStart;

  /// Muestra "Ubicación actual" (volver al GPS): solo para la recogida.
  final bool showCurrentLocation;

  /// Guarda lo elegido en los recientes.
  final bool rememberPicks;

  /// Diseño de "¿A dónde vamos?": tarjeta con buscador y mapa, botones
  /// Favoritos / Pegar ubicación e historial. Sin él, lista de secciones.
  /// [searchHint] es la etiqueta de la tarjeta.
  final bool destinationLayout;

  final Future<void> Function(BuildContext context, PlacePick pick)? onPicked;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => LocationSearchViewModel(
        location: c.read(),
        favorites: c.read(),
        recentPlaces: c.read(),
        placeSearch: c.read(),
        currentLocation: currentLocation,
      )..load.execute(),
      child: _LocationSearchView(config: this),
    );
  }
}

class _LocationSearchView extends StatefulWidget {
  const _LocationSearchView({required this.config});

  final LocationSearchScreen config;

  @override
  State<_LocationSearchView> createState() => _LocationSearchViewState();
}

class _LocationSearchViewState extends State<_LocationSearchView> {
  late final LocationSearchViewModel _vm = context.read();
  final _search = TextEditingController();

  /// Una selección a la vez: un doble toque no abre dos pantallas.
  bool _busy = false;

  LocationSearchScreen get _config => widget.config;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _guarded(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } finally {
      _busy = false;
    }
  }

  Future<void> _finish(PlacePick pick) async {
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    if (_config.rememberPicks) _vm.remember(pick);
    final onPicked = _config.onPicked;
    if (onPicked == null) {
      Navigator.of(context).pop(pick);
    } else {
      await onPicked(context, pick);
    }
  }

  Future<PlacePick?> _pickOnMap(String title, {Coordinates? start}) async {
    FocusScope.of(context).unfocus();
    final from = start ?? _config.mapStart ?? _vm.currentLocation;
    final picked = await Navigator.of(context).push<SeleccionUbicacionResult>(
      MaterialPageRoute(
        builder: (_) => SeleccionarUbicacionMapaView(
          ubicacionInicial: from == null
              ? BuscarDestinosUseCase.ocanaCenter
              : LatLng(from.latitude, from.longitude),
          titulo: title,
        ),
      ),
    );
    if (picked == null) return null;
    final address = picked.direccion?.trim() ?? '';
    final text = address.isNotEmpty ? address : textoSinDireccion;
    return (
      position: Coordinates(
        picked.position.latitude,
        picked.position.longitude,
      ),
      name: text,
      address: text,
      isCurrentLocation: false,
    );
  }

  Future<void> _onMapTap() => _guarded(() async {
    final pick = await _pickOnMap(_config.mapTitle);
    if (pick != null) await _finish(pick);
  });

  /// Lee el portapapeles directo (sin modal): link de Google Maps o
  /// coordenadas; el punto se confirma en el mapa.
  Future<void> _onPasteTap() => _guarded(() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (text.trim().isEmpty) {
      _snack('Copia primero la ubicación o el link de Google Maps.');
      return;
    }
    await _vm.pastePosition.execute(text.trim());
    final position = switch (_vm.pastePosition.result) {
      Ok(:final value) => value,
      _ => null,
    };
    if (!mounted) return;
    if (position == null) {
      _snack('No encontramos una ubicación en lo que copiaste.');
      return;
    }
    final pick = await _pickOnMap(
      'Confirma la ubicación pegada',
      start: position,
    );
    if (pick != null) await _finish(pick);
  });

  Future<void> _onAddFavorite() => _guarded(() async {
    final picked = await _pickOnMap('Elige la ubicación del favorito');
    if (picked == null || !mounted) return;
    final name = await showFavoriteNameDialog(context);
    if (name == null || !mounted) return;
    await _vm.addFavorite.execute((
      name: name,
      address: picked.address,
      position: picked.position!,
    ));
    _snack(
      _vm.addFavorite.result is Ok
          ? '"$name" guardado en favoritos.'
          : 'No se pudo guardar.',
    );
  });

  Future<void> _onSuggestionTap(PlaceSuggestion place) => _guarded(() async {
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
    await _finish((
      position: position,
      name: place.name,
      address: place.address,
      isCurrentLocation: false,
    ));
  });

  Future<void> _onPlaceTap(PlacePick pick) => _guarded(() => _finish(pick));

  /// Hoja de favoritos del diseño de destino: elegir, quitar o agregar.
  Future<void> _onFavoritesTap() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final choice = await showFavoritesSheet(
      context,
      favorites: () => _vm.favorites,
      changes: _vm,
      onRemove: _confirmRemoveFavorite,
    );
    if (!mounted) return;
    switch (choice) {
      case PickFavorite(:final place):
        await _onPlaceTap((
          position: place.position,
          name: place.name,
          address: place.address,
          isCurrentLocation: false,
        ));
      case AddFavorite():
        await _onAddFavorite();
      case null:
        break;
    }
  }

  Future<bool> _confirmRemoveFavorite(FavoritePlace place) async {
    final ok = await mostrarConfirmacion(
      context,
      titulo: 'Eliminar favorito',
      mensaje: '¿Eliminar "${place.name}" de tus favoritos?',
      accion: 'Eliminar',
      peligro: true,
    );
    if (!ok || !mounted) return false;
    await _vm.removeFavorite.execute(place.id);
    final removed = _vm.removeFavorite.result is Ok;
    if (!removed) _snack('No se pudo eliminar el favorito.');
    return removed;
  }

  void _onSearchChanged(String text) {
    _vm.search(text);
    setState(() {});
  }

  void _onSearchCleared() {
    _search.clear();
    _vm.search('');
    setState(() {});
  }

  Widget get _progress => Selector<LocationSearchViewModel, bool>(
    selector: (_, vm) => vm.isBusy,
    builder: (_, busy, _) => busy
        ? const LinearProgressIndicator(minHeight: 2, color: AppColores.primary)
        : const SizedBox(height: 2),
  );

  Widget _buildDestinationLayout(double hPad) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DestinationHint(),
              const SizedBox(height: 12),
              DestinationSearchCard(
                label: _config.searchHint,
                controller: _search,
                onChanged: _onSearchChanged,
                onClear: _onSearchCleared,
                onMapTap: _onMapTap,
              ),
            ],
          ),
        ),
        _progress,
        Expanded(
          child: Consumer<LocationSearchViewModel>(
            builder: (_, vm, _) => vm.query.isNotEmpty
                ? _buildSuggestions(vm, hPad)
                : ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 24),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: DestinationActionButton(
                              icon: Icons.star_rounded,
                              label: 'Favoritos',
                              onTap: _onFavoritesTap,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DestinationActionButton(
                              icon: Icons.content_paste_rounded,
                              label: 'Pegar ubicación',
                              onTap: _onPasteTap,
                            ),
                          ),
                        ],
                      ),
                      if (vm.recentPlaces.isNotEmpty) ...[
                        // Línea de borde a borde: esta lista no tiene el
                        // margen de 8 de la de secciones.
                        const SizedBox(height: 14),
                        Divider(
                          height: 1,
                          color: context.palette.grey300.withValues(alpha: 0.7),
                        ),
                        const _SectionTitle('Recientes'),
                      ],
                      RecentDestinationsList(
                        places: vm.recentPlaces,
                        onTap: (r) => _onPlaceTap((
                          position: r.position,
                          name: r.name,
                          address: r.address,
                          isCurrentLocation: false,
                        )),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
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
      // Más alta: el título no queda pegado a la barra de estado.
      appBar: appBarNeutra(context, titulo: _config.title, toolbarHeight: 68),
      // Anclado arriba: con el teclado abierto solo se acorta la lista.
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: _config.destinationLayout
              ? _buildDestinationLayout(hPad)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 8),
                      child: _SearchField(
                        controller: _search,
                        hint: _config.searchHint,
                        onChanged: _onSearchChanged,
                        onClear: _onSearchCleared,
                      ),
                    ),
                    _progress,
                    Expanded(
                      child: Consumer<LocationSearchViewModel>(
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

  Widget _buildSuggestions(LocationSearchViewModel vm, double hPad) {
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

  Widget _buildSections(LocationSearchViewModel vm, double hPad) {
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
            onTap: () => _onPlaceTap((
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
        if (_config.showCurrentLocation)
          _PlaceRow(
            icon: Icons.my_location_rounded,
            title: 'Ubicación actual',
            subtitle: vm.currentAddress ?? 'Usar el GPS del teléfono',
            highlighted: true,
            onTap: () => _onPlaceTap((
              position: vm.currentLocation,
              name: 'Ubicación actual',
              address: vm.currentAddress ?? '',
              isCurrentLocation: true,
            )),
          ),
        _PlaceRow(
          icon: Icons.map_outlined,
          title: 'Elegir en el mapa',
          subtitle: 'Mueve el mapa hasta el punto exacto',
          highlighted: true,
          onTap: _onMapTap,
        ),
        _PlaceRow(
          icon: Icons.content_paste_rounded,
          title: 'Pegar ubicación',
          subtitle: 'Link de Google Maps o coordenadas copiadas',
          highlighted: true,
          onTap: _onPasteTap,
        ),
        if (vm.recentPlaces.isNotEmpty) ...[
          const _Divider(),
          const _SectionTitle('Recientes'),
          for (final r in vm.recentPlaces)
            _PlaceRow(
              icon: Icons.history_rounded,
              title: r.name,
              subtitle: r.address == r.name ? null : r.address,
              onTap: () => _onPlaceTap((
                position: r.position,
                name: r.name,
                address: r.address,
                isCurrentLocation: false,
              )),
            ),
        ],
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String hint;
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
      style: TextStyle(fontSize: 15, color: palette.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: palette.textSecondary),
        filled: true,
        fillColor: palette.surface,
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 20,
          color: AppColores.primary,
        ),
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
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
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
    height: 16,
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: highlighted
                    ? AppColores.primary.withValues(alpha: 0.16)
                    : palette.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 18,
                color: highlighted ? AppColores.primary : palette.textPrimary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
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
                        fontSize: 12,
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
