import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

// Diseño de "¿A dónde vamos?": tarjeta "Tu destino" con buscador y mapa,
// botones Favoritos / Pegar ubicación e historial debajo.

/// Línea corta que explica las formas de elegir el destino.
class DestinationHint extends StatelessWidget {
  const DestinationHint({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: AppColores.primary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Escribe la dirección y elígela de la lista, márcala en el mapa '
            'o toca un favorito o un destino reciente.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: context.palette.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Tarjeta con el campo de dirección y "Elegir en el mapa".
class DestinationSearchCard extends StatelessWidget {
  const DestinationSearchCard({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    required this.onClear,
    required this.onMapTap,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onMapTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: controlColors(context).border,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: palette.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: controller,
                    onChanged: onChanged,
                    textInputAction: TextInputAction.search,
                    style: TextStyle(fontSize: 14, color: palette.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Escribe una dirección (ej. Carrera 10 # 5-20)',
                      hintStyle: TextStyle(
                        fontSize: 13,
                        color: palette.textSecondary,
                      ),
                      // El tema define bordes por estado para todo TextField:
                      // sin pisarlos todos, dibuja su recuadro dentro del gris.
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                if (controller.text.isNotEmpty)
                  IconButton(
                    tooltip: 'Borrar',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: palette.textSecondary,
                    ),
                    onPressed: onClear,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          DestinationActionButton(
            icon: Icons.map_rounded,
            label: 'Elegir en el mapa',
            filled: true,
            onTap: onMapTap,
          ),
        ],
      ),
    );
  }
}

/// Botón con borde y el ícono en color de marca.
class DestinationActionButton extends StatelessWidget {
  const DestinationActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Fondo gris (dentro de la tarjeta) en vez del de superficie.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: filled ? palette.grey100 : palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 46,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: AppColores.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Historial: una línea por destino, con reloj.
class RecentDestinationsList extends StatelessWidget {
  const RecentDestinationsList({
    super.key,
    required this.places,
    required this.onTap,
  });

  final List<RecentPlace> places;
  final ValueChanged<RecentPlace> onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final place in places)
          InkWell(
            onTap: () => onTap(place),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: palette.grey100,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.history_rounded,
                      size: 18,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      place.address.isNotEmpty ? place.address : place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Lo que se eligió en la hoja de favoritos.
sealed class FavoritesSheetChoice {
  const FavoritesSheetChoice();
}

final class PickFavorite extends FavoritesSheetChoice {
  const PickFavorite(this.place);
  final FavoritePlace place;
}

final class AddFavorite extends FavoritesSheetChoice {
  const AddFavorite();
}

/// Hoja "Favoritos guardados": elegir, quitar o agregar.
Future<FavoritesSheetChoice?> showFavoritesSheet(
  BuildContext context, {
  required List<FavoritePlace> Function() favorites,
  required Listenable changes,
  required Future<bool> Function(FavoritePlace) onRemove,
}) {
  return showModalBottomSheet<FavoritesSheetChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => ListenableBuilder(
      // Se redibuja al quitar un favorito sin cerrar la hoja.
      listenable: changes,
      builder: (sheetContext, _) =>
          _FavoritesSheet(places: favorites(), onRemove: onRemove),
    ),
  );
}

class _FavoritesSheet extends StatelessWidget {
  const _FavoritesSheet({required this.places, required this.onRemove});

  final List<FavoritePlace> places;
  final Future<bool> Function(FavoritePlace) onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.grey300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Favoritos guardados',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColores.primary,
                    ),
                    onPressed: () =>
                        Navigator.of(context).pop(const AddFavorite()),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text(
                      'Agregar',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (places.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No tienes favoritos guardados todavía.',
                    style: TextStyle(
                      fontSize: 14,
                      color: palette.textSecondary,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: places.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: palette.borderSubtle),
                    itemBuilder: (context, i) {
                      final place = places[i];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.star_rounded,
                          color: AppColores.primary,
                        ),
                        title: Text(
                          place.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          place.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: palette.textSecondary),
                        ),
                        trailing: IconButton(
                          tooltip: 'Eliminar favorito',
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColores.error,
                          ),
                          onPressed: () => onRemove(place),
                        ),
                        onTap: () =>
                            Navigator.of(context).pop(PickFavorite(place)),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
