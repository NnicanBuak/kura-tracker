import 'package:flutter_test/flutter_test.dart';
import 'package:kura_tracker/core/program.dart';
import 'package:kura_tracker/data/store.dart';

void main() {
  test('период программы: часы, заказы, нехватка до порога', () async {
    final st = MemStore();
    // 28.11: слот 4 ч, 6 заказов
    await st.upsert('day', 'food|2026-11-28', 'food', '2026-11-28', {
      'total': 100000, 'status': 'ok', 'plates': {},
      'rows': [{'type': 'slot', 'time': '10:00–14:00', 'title': 'Плановый слот', 'amount': 100000, 'cat': null}],
    });
    for (var i = 0; i < 6; i++) {
      await st.upsert('order', 'o$i', 'food', '2026-11-28', {'time': '1$i:00'});
    }
    await st.setKv('pro|0', '1');
    final r = await buildProgram(st, now: DateTime(2026, 11, 30));
    final p = r.periods.first;
    expect(p.current, isTrue);
    expect(p.hours, 4);
    expect(p.orders, 6);
    expect(p.ordersPerHour, 1.5);
    expect(p.ordersMissing(2), 2); // 2*4 - 6
    expect(p.ordersMissing(3), 6);
    expect(p.hoursMissing, 76);
    expect(p.pro, 1);
    expect(p.daysLeft, 10); // 30.11 -> 10.12 (период 27.11–10.12)
    expect(r.earnedKop, 100000);
    expect(r.periods.length, 6);
  });
}
