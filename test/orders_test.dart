import 'package:flutter_test/flutter_test.dart';
import 'package:kura_tracker/core/dates.dart';
import 'package:kura_tracker/core/export.dart';
import 'package:kura_tracker/core/orders.dart';
import 'package:kura_tracker/data/store.dart';

void main() {
  test('dates', () {
    final now = DateTime(2026, 11, 28);
    expect(parseRuDay('27 ноября', now), DateTime(2026, 11, 27));
    expect(parseStripDate('2 044\n20\nНоя', now), DateTime(2026, 11, 20));
    expect(parseStripDate('28\nДек', now), DateTime(2025, 12, 28));
    expect(parseStripDate('мусор', now), isNull);
  });

  test('orders, cuts, export', () async {
    final st = MemStore();
    await st.upsert('trip', 'delivery|2026-11-26|22:58', 'delivery', '2026-11-26',
        {'time': '22:58', 'total': 22291, 'distance': '3 км', 'from': 'Кафе', 'durationSec': 771, 'number': '4874443', 'extras': {'Ожидание': 2700}});
    await st.upsert('order', 'food|2026-11-21|20:00–00:00|135435|20:24', 'food', '2026-11-21',
        {'time': '20:24', 'payment': 13790, 'km': 1.5, 'from': 'Бургер', 'start': '2026.11.21 19:59', 'end': '2026.11.21 20:24', 'number': '261121-8076799', 'surcharge': 2758});
    final items = await loadOrders(st);
    expect(items.length, 2);
    final trip = items.firstWhere((o) => o.kind == 'trip');
    expect(trip.start, '22:45');
    expect(trip.km, 3);
    expect(trip.coef, 2700);
    final food = items.firstWhere((o) => o.kind == 'order');
    expect(food.start, '19:59');
    expect(food.end, '20:24');
    expect(cutBy(items, 'hour').length, 2);
    final csv = ordersCsv(items);
    expect(csv.contains('Яндекс Доставка'), isTrue);
    expect(csv.contains('222,91'), isTrue);
    expect(sheetRows(items).first['id'], isNotEmpty);
  });
}
