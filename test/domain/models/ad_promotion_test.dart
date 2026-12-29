import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/promotion.dart';

void main() {
  final now = DateTime(2026, 10, 12, 12);

  test('un anuncio sin vencimiento siempre está vigente', () {
    final forever = Ad(id: 'a', imageUrl: 'u', createdAt: now);
    final expired = Ad(
      id: 'b',
      imageUrl: 'u',
      createdAt: now,
      expiresAt: now.subtract(const Duration(minutes: 1)),
    );
    expect(forever.isActive(now), isTrue);
    expect(expired.isActive(now), isFalse);
    expect(forever.hasDetail, isFalse);
    expect(
      Ad(id: 'c', imageUrl: 'u', createdAt: now, title: 'x').hasDetail,
      isTrue,
    );
  });

  test('público guardado en Firestore; desconocido = todos', () {
    expect(PromotionAudience.from('conductores'), PromotionAudience.drivers);
    expect(PromotionAudience.clients.value, 'clientes');
    expect(PromotionAudience.from(null), PromotionAudience.everyone);
  });

  test('una prueba solo sale a sus elegidos del público marcado', () {
    Promotion test_({required bool forMe}) => Promotion(
      id: 't',
      title: 't',
      body: '',
      imageUrl: '',
      audience: PromotionAudience.clients,
      testers: const ['u1'],
      forMe: forMe,
    );
    Promotion? show(Promotion p) => promotionToShow(
      [p],
      audience: PromotionAudience.clients,
      seen: const {},
      now: now,
    );
    expect(show(test_(forMe: true))?.id, 't');
    expect(show(test_(forMe: false)), isNull);
  });

  group('promotionToShow', () {
    Promotion p(
      String id, {
      PromotionAudience a = PromotionAudience.everyone,
      DateTime? expires,
    }) => Promotion(
      id: id,
      title: id,
      body: '',
      imageUrl: '',
      audience: a,
      expiresAt: expires,
    );

    test('la más nueva para el público, vigente y sin ver', () {
      final chosen = promotionToShow(
        [
          p('vencida', expires: now.subtract(const Duration(hours: 1))),
          p('de-conductores', a: PromotionAudience.drivers),
          p('vista'),
          p('esta', a: PromotionAudience.clients),
          p('vieja'),
        ],
        audience: PromotionAudience.clients,
        seen: {'vista'},
        now: now,
      );
      expect(chosen?.id, 'esta');
    });

    test('"Todos" también le sale al conductor; nada si ya la vio', () {
      final list = [p('a')];
      expect(
        promotionToShow(
          list,
          audience: PromotionAudience.drivers,
          seen: const {},
          now: now,
        )?.id,
        'a',
      );
      expect(
        promotionToShow(
          list,
          audience: PromotionAudience.drivers,
          seen: {'a'},
          now: now,
        ),
        isNull,
      );
    });
  });
}
