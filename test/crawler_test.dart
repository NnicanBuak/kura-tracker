import 'package:flutter_test/flutter_test.dart';
import 'package:kura_tracker/core/analytics.dart';
import 'package:kura_tracker/core/crawler.dart';
import 'package:kura_tracker/core/device.dart';
import 'package:kura_tracker/core/guard.dart';
import 'package:kura_tracker/core/screens.dart';

class FakeDevice implements Device {
  final List<List<String>> frames;
  int i = 0;
  int taps = 0, backs = 0;
  FakeDevice(this.frames);
  @override
  Future<List<SnapNode>> snapshot() async => [
        const SnapNode('root', bounds: [0, 0, 1080, 2400]),
        ...frames[i.clamp(0, frames.length - 1)].map((l) => SnapNode(l, bounds: const [0, 100, 1080, 200])),
      ];
  @override
  Future<void> waitQuiet() async {}
  @override
  Future<bool> tap(double x, double y, {bool gesture = false}) async { taps++; return true; }
  @override
  Future<bool> swipe(double x1, double y1, double x2, double y2, int ms) async {
    if (y2 < y1) { i++; } else if (i > 0) { i--; }
    return true;
  }
  @override
  Future<bool> back() async { backs++; return true; }
}

void main() {
  test('readDay склеивает строки без повторов', () async {
    final d = FakeDevice([
      ['Бонусы\n63 ₽', '22:58\nЗаказ 1\n222,91 ₽', '21:10\nЗаказ 2\n100 ₽'],
      ['21:10\nЗаказ 2\n100 ₽', '20:05\nЗаказ 3\n50 ₽'],
    ]);
    final r = await (Crawler(d, (_) {})..settleMs = 0..slowMs = 0).readDay(food: false);
    expect(r.rows.length, 3);
    expect(r.plates['Бонусы'], 6300);
  });

  test('tapNode: запрещённое не нажимается', () async {
    final d = FakeDevice([['x']]);
    final c = Crawler(d, (_) {})..settleMs = 0..slowMs = 0;
    await expectLater(c.tapNode(const SnapNode('Включить поиск заказов')), throwsA(isA<ClickDenied>()));
    expect(d.taps, 0);
    await c.tapNode(const SnapNode('Деньги', bounds: [0, 0, 10, 10]));
    expect(d.taps, 1);
    expect(c.clicks, ['Деньги']);
  });

  test('expect: «Назад» и остановка', () async {
    final d = FakeDevice([['что-то'], ['что-то']]);
    await expectLater((Crawler(d, (_) {})..settleMs = 0..slowMs = 0).expect({Screen.services}), throwsA(isA<CrawlStopped>()));
    expect(d.backs, 2);
  });

  test('analytics', () {
    expect(slotDuration('20:00–00:00'), const Duration(hours: 4));
    final s = Shift(onHand: 200000, hours: 4, orders: 8);
    expect(s.perHour, 50000);
    expect(s.perOrder, 25000);
    expect(s.ordersPerHour, 2.0);
    expect(shiftsAbove([s], 50000), 1);
  });

  test('сторож: плашки-фильтры можно, баланс нельзя', () {
    guardClick('Картой 2 107 ₽');
    guardClick('Вознаграждение\n2 192,54 ₽');
    guardClick('Налог -36,64 ₽');
    expect(() => guardClick('Баланс 1 000 ₽'), throwsA(isA<ClickDenied>()));
    expect(() => guardClick('Выполните задание\nдо 03.12.2026\n1199 ₽'), throwsA(isA<ClickDenied>()));
  });
}
