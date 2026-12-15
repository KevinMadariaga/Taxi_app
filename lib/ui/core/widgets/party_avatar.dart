import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/widgets/visor_foto_pantalla_completa.dart';

/// Foto del cliente o del conductor, que se amplía al tocarla; sin foto, sus
/// iniciales.
class PartyAvatar extends StatelessWidget {
  const PartyAvatar({super.key, required this.name, required this.photoUrl});

  final String name;
  final String photoUrl;

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final last = parts.length > 1 ? parts.last[0] : '';
    return (parts.first[0] + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = photoUrl.isNotEmpty;
    return GestureDetector(
      onTap: hasPhoto
          ? () => mostrarFotoPantallaCompleta(context, photoUrl)
          : null,
      child: CircleAvatar(
        radius: 28,
        backgroundColor: AppColores.brand200,
        backgroundImage: hasPhoto ? NetworkImage(photoUrl) : null,
        child: hasPhoto
            ? null
            : Text(
                _initials(name),
                style: const TextStyle(
                  color: AppColores.brand900,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
      ),
    );
  }
}
