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

  test('формулы доплаты 8.4', () {
    final p = ProgramParams();
    PeriodStat st(double h, int o, int pro) => PeriodStat(1, DateTime(2026, 11, 27), DateTime(2026, 12, 10), h, o, pro, 0, false, true, p);
    // 80 ч, 200 заказов (2,5/ч), 2 прошки: гарантия 40 000, бонуса нет, получено 20 000 → доплата 20 000
    final a = st(80, 200, 2);
    expect(a.guaranteeKop, 4000000);
    expect(a.bonusKop, 0);
    expect(a.payoutKop, 2000000);
    expect(a.formulaStatus, 'Гарантия по ставке');
    // 80 ч, 240 заказов (3/ч): бонус 15% = 6 000, получено 24 000 → 22 000
    final b = st(80, 240, 2);
    expect(b.bonusKop, 600000);
    expect(b.payoutKop, 2200000);
    expect(b.formulaStatus, 'Гарантия + бонус');
    expect(st(79, 240, 2).formulaStatus, 'Условия не выполнены');
    expect(st(80, 100, 2).formulaStatus, 'Нет гарантии');
    expect(st(80, 100, 2).payoutKop, 0);
  });

  test('режим: стабильный по заказам ровно 100 ₽, динамический — без доплат', () {
    expect(detectMode([10000, 10000, 10000], 10000), PayMode.stable);
    expect(detectMode([13790, 9850, 10000], 10000), PayMode.dynamic);
    expect(detectMode([], 10000), isNull);
    expect(detectMode([11694], 10000, marks: ['stable', 'stable']), PayMode.stable);
    expect(detectMode([10000], 10000, marks: ['dynamic']), PayMode.dynamic);
    final p = ProgramParams();
    final dyn = PeriodStat(1, DateTime(2026, 11, 27), DateTime(2026, 12, 10), 80, 240, 2, 0, false, true, p,
        detected: PayMode.dynamic, ordersPaidKop: 3000000);
    expect(dyn.mode, PayMode.dynamic);
    expect(dyn.payoutKop, 0);
    expect(dyn.formulaStatus, 'Динамический: без доплат');
    // ручной выбор режима и свои условия периода
    final t = PeriodTerms.from(p)
      ..mode = PayMode.stable
      ..rateKop = 60000
      ..thr1 = 1.5;
    final st = PeriodStat(1, DateTime(2026, 11, 27), DateTime(2026, 12, 10), 80, 160, 2, 0, false, true, p, terms: t, detected: PayMode.dynamic);
    expect(st.mode, PayMode.stable);
    expect(st.guaranteeKop, 4800000); // 80 ч × 600 ₽
    expect(st.payoutKop, 3200000); // 48 000 − 160 × 100
  });
}
