import 'package:flutter_test/flutter_test.dart';
import 'package:kura_tracker/core/guard.dart';
import 'package:kura_tracker/core/money.dart';
import 'package:kura_tracker/core/parsers.dart';
import 'package:kura_tracker/core/reconciler.dart' as rec;
import 'package:kura_tracker/core/screens.dart';

List<SnapNode> n(List<String> l) => l.map((e) => SnapNode(e)).toList();

void main() {
  test('money', () {
    expect(parseMoney('1 354,35 ₽'), 135435);
    expect(parseMoney('1354,35₽'), 135435);
    expect(parseMoney('−0,41 ₽'), -41);
    expect(parseMoney('470,4 ₽'), 47040);
    expect(parseMoney('245 ₽'), 24500);
    expect(parseMoney('abc'), isNull);
    expect(formatMoney(228168), '2 281,68 ₽');
  });

  test('classifier', () {
    expect(classifyScreen(n(['Найти существующие профили', 'Еда'])), Screen.services);
    expect(classifyScreen(n(['Поездка\n26 ноября, 22:58', 'Сообщить о проблеме'])), Screen.deliveryTrip);
    expect(classifyScreen(n(['День', 'Неделя'])), Screen.deliveryIncomeDay);
    expect(classifyScreen(n(['Слот: 1354,35₽\n358261842'])), Screen.foodSlot);
    expect(classifyScreen(n(['27 ноября', '2 044\n20\nНоя'])), Screen.foodIncomeDay);
    expect(classifyScreen([const SnapNode('x', package: 'com.other')]), Screen.otherApp);
    expect(classifyScreen(n(['что-то'])), Screen.unknown);
  });

  test('parsers + reconcile', () {
    final day = parseDay([
      ['Картой\n2 498 ₽', 'Бонусы\n63 ₽', 'Комиссия сервиса\n−0,41 ₽', 'Комиссии партнёра\n−76,83 ₽', 'В счёт уплаты налога\n−202,08 ₽', '22:58\nЗаказ 1\n222,91 ₽']
    ], food: false);
    expect(day.plates['Бонусы'], 6300);
    expect(day.rows.single.type, 'order');
    expect(rec.dayDelivery(228168, day.plates).ok, isTrue);
    expect(rec.dayFood(63888, {'Вознаграждение': 70000, 'Комиссия партнера': -1800, 'Налог': -4312}).ok, isTrue);

    final t = parseTrip([
      'Поездка\n26 ноября, 22:58',
      'Откуда\nA\nКуда\nB\nЦена\n218 ₽\nУспешное вручение посылки\n27 ₽\nУдержание в счёт уплаты налогов\n−14,70 ₽\nИтого\n222,91 ₽',
      'Заказ\n245 ₽', 'Сборы\n−7,39 ₽', 'Номер заказа\n4874443', 'Длительность поездки\n12:51',
    ]);
    expect(t.time, '22:58');
    expect(t.durationSec, 771);
    expect(rec.trip(t).every((c) => c.ok), isTrue);

    final o = parseFoodOrder(['Оплата за заказ\n137,90 ₽', 'Стоимость заказа\n107,32 ₽\nПлатное ожидание\n3 ₽\nДоплата 25%\n27,58 ₽']);
    expect(o.payment, 13790);
  });

  test('guard', () {
    expect(() => guardClick('Деньги'), returnsNormally);
    expect(() => guardClick('Включить поиск заказов'), throwsA(isA<ClickDenied>()));
    expect(() => guardClick('Баланс'), throwsA(isA<ClickDenied>()));
    expect(() => guardClick('Что-то ещё'), throwsA(isA<ClickDenied>()));
    expect(() => guardClick('Дарк Парк', parkDialog: true, parkName: 'Дарк Парк'), returnsNormally);
    expect(() => guardClick('DARK PARK 🔥', parkDialog: true, parkName: 'DARK PARK 🔥'), returnsNormally);
    expect(() => guardClick('Dark Park', parkDialog: true, parkName: 'DARK PARK 🔥'), returnsNormally);
    // в диалоге Доставки «Дарк Парк» (Еды) не подходит и наоборот
    expect(() => guardClick('Дарк Парк', parkDialog: true, parkName: 'DARK PARK 🔥'), throwsA(isA<ClickDenied>()));
    expect(() => guardClick('Чужой парк', parkDialog: true, parkName: 'Дарк Парк'), throwsA(isA<ClickDenied>()));
    expect(() => guardClick('Зарегистрироваться в другой парк', parkDialog: true, parkName: 'Дарк Парк'), throwsA(isA<ClickDenied>()));
  });
  test('подробности стоимости заказа: пары название → сумма', () {
    expect(parseMoneyPairs(['Стоимость заказа', 'Базовая стоимость\n80,00 ₽', 'За расстояние', '21,24 ₽', 'Понятно']),
        {'Базовая стоимость': 8000, 'За расстояние': 2124});
  });
}
