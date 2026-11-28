import 'package:flutter_test/flutter_test.dart';
import 'package:kura_tracker/core/report.dart';
import 'package:kura_tracker/core/summary.dart';

DayShift d(String svc, DateTime date, int onHand, double h, int o, Map<String, dynamic> plates, {int fixed = 0, double span = 0}) =>
    DayShift(svc, date, 'ok', onHand, h, o, {'plates': plates}, spanHours: span, fixedKop: fixed);

void main() {
  test('дневной и недельный отчёт', () {
    final l = [
      d('food', DateTime(2026, 11, 23), 100000, 4, 8, {'Вознаграждение': 120000, 'Комиссия партнера': -10000, 'Налог': -10000}, fixed: 110000, span: 5),
      d('delivery', DateTime(2026, 11, 23), 50000, 2, 4, {'Картой': 60000, 'Бонусы': 5000, 'В счёт уплаты налога': -15000}),
      d('food', DateTime(2026, 11, 29), 20000, 1, 2, {'Вознаграждение': 25000, 'Налог': -5000}),
    ];
    final day = dailyCsv(l).trim().split('\n');
    expect(day.length, 1 + 3 + 2); // заголовок; 23.11: Еда, Доставка, Всего; 29.11: Еда, Всего
    expect(day[3].startsWith('23.11.2026;Всего;1500,00;6,00;'), isTrue);
    final week = weeklyCsv(l).trim().split('\n');
    expect(week.length, 1 + 3); // одна неделя 23.11–29.11: Еда, Доставка, Всего
    expect(week[1].contains('1200,00'), isTrue); // Еда за неделю: 1000 + 200
    expect(week[1].contains('23.11.2026–29.11.2026'), isTrue);
  });
}
