import 'dart:ui';

/// Cómo se dibuja una solicitud en el mapa: su valor encima o debajo del
/// punto, o solo el punto si el valor taparía a otro.
enum PriceTag { above, below, dot }

/// Reparte los valores para que no se encimen entre sí ni tapen al conductor.
///
/// [points] van por importancia, en píxeles y relativos al conductor. La
/// primera siempre muestra su valor; las que no están en [labeled] van solo
/// con el punto.
List<PriceTag> layoutPriceTags(List<Offset> points, Set<int> labeled) {
  // Tamaño de una pastilla de seis cifras; el carro va en (0, 0).
  const width = 82.0, height = 34.0, gap = 11.0;
  final taken = [Rect.fromCenter(center: Offset.zero, width: 26, height: 42)];
  Rect pill(Offset p, PriceTag tag) => Rect.fromLTWH(
    p.dx - width / 2,
    tag == PriceTag.above ? p.dy - gap - height : p.dy + gap,
    width,
    height,
  );
  bool isFree(int index, Rect rect) =>
      !taken.any(rect.overlaps) &&
      // Tampoco sobre el punto de otra: no se podría tocar.
      !points.indexed.any((p) => p.$1 != index && rect.contains(p.$2));

  return [
    for (final (i, point) in points.indexed)
      () {
        if (i > 0 && !labeled.contains(i)) return PriceTag.dot;
        for (final tag in const [PriceTag.above, PriceTag.below]) {
          final rect = pill(point, tag);
          if (!isFree(i, rect)) continue;
          taken.add(rect);
          return tag;
        }
        if (i > 0) return PriceTag.dot;
        taken.add(pill(point, PriceTag.above));
        return PriceTag.above;
      }(),
  ];
}
