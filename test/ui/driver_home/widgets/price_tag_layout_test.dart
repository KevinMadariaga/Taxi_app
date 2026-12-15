import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/driver_home/widgets/price_tag_layout.dart';

void main() {
  test('dos recogidas pegadas: uno arriba, otro abajo', () {
    expect(layoutPriceTags(const [Offset(100, -85), Offset(75, -66)], {0, 1}), [
      PriceTag.above,
      PriceTag.below,
    ]);
  });

  test('sin sitio ni arriba ni abajo queda el punto, menos la primera', () {
    expect(
      layoutPriceTags(
        const [Offset(2, 2), Offset(4, 4), Offset(6, 6)],
        {0, 1, 2},
      ),
      [PriceTag.above, PriceTag.dot, PriceTag.dot],
    );
  });

  test('las que no llevan valor van con el punto', () {
    expect(layoutPriceTags(const [Offset(0, -150), Offset(0, 150)], {0}), [
      PriceTag.above,
      PriceTag.dot,
    ]);
  });
}
