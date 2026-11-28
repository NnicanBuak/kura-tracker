import 'package:flutter_test/flutter_test.dart';
import 'package:kura_tracker/core/analyze.dart';
import 'package:kura_tracker/core/parsers.dart';
import 'package:kura_tracker/core/screens.dart';

void main() {
  test('analyzeScreen: поездка, нераспознанные суммы', () {
    final nodes = [
      'Поездка\n26 ноября, 22:58', 'Сообщить о проблеме',
      'Откуда\nA\nКуда\nB\nЦена\n218 ₽\nУспешное вручение посылки\n27 ₽\nУдержание в счёт уплаты налогов\n−14,70 ₽\nИтого\n222,91 ₽',
      'Заказ\n245 ₽', 'Сборы\n−7,39 ₽', 'Загадка ₽ 5',
    ].map((l) => SnapNode(l, bounds: const [0, 0, 10, 10])).toList();
    final a = analyzeScreen(nodes);
    expect(a.screen, Screen.deliveryTrip);
    expect(a.missed, 1);
    expect(a.checks.every((c) => c.ok), isTrue);
    expect(a.boxes.where((b) => b.ok).length, 3);
  });

  // Как выглядит день Еды на реальном телефоне: плашки — одной строкой.
  final foodDay = [
    '226,89 ₽',
    '2 044\n20\nНоя', '227\n26\nНоя',
    'Вознаграждение 271,68 ₽', 'Комиссия партнера -8,15 ₽', 'Налог -36,64 ₽',
    '26 ноября',
    '19:42\nДругое\n-6,76 ₽', '19:34\nДругое\n-6,76 ₽',
    '18:57–20:57\nПлановый слот\n263,53 ₽',
    '00:49\nДругое\n-11,16 ₽', '00:40\nДругое\n-11,96 ₽',
  ];

  test('плашки Еды в одну строку и итог дня', () {
    final p = parsePlates(foodDay);
    expect(p, {'Вознаграждение': 27168, 'Комиссия партнера': -815, 'Налог': -3664});
    expect(dayTotal(foodDay), 22689);
    expect(dayTotal(['Вознаграждение 271,68 ₽', '226,89 ₽']), 22689);
  });

  test('analyzeScreen: день Еды — всё распознано и сходится', () {
    final a = analyzeScreen(foodDay.map((l) => SnapNode(l, bounds: const [0, 0, 10, 10])).toList());
    expect(a.screen, Screen.foodIncomeDay);
    expect(a.missed, 0);
    expect(a.checks.single.ok, isTrue);
    expect(a.boxes.first.label, contains('Итог дня'));
    expect(a.boxes.any((b) => b.label.startsWith('Слот 18:57–20:57')), isTrue);
  });

  test('главная Еды: задания и акции не выделяются', () {
    final a = analyzeScreen([
      'Расписание', 'Задания для вас', 'Выполните задание\nдо 03.12.2026\n1199 ₽\n9/70 заказов',
      'До 80 000 ₽ за приглашение новичка', 'Сегодня\n0 ₽',
    ].map((l) => SnapNode(l, bounds: const [0, 0, 10, 10])).toList());
    expect(a.screen, Screen.foodHome);
    expect(a.boxes, isEmpty);
    expect(a.missed, 0);
  });

  test('слот: стабильный (коэф 1.0) и динамический (доплата %)', () {
    final st = parseSlotOrderRow('14:17\nВкусно – и точка\n100,00 ₽\nкоэф 1.0')!;
    expect(st.amount, 10000);
    expect(st.place, 'Вкусно – и точка');
    expect(st.mode, 'stable');
    final dy = parseSlotOrderRow('21:00\nWhy Not Sushi\n116,94 ₽\nдоплата 85%')!;
    expect(dy.amount, 11694);
    expect(dy.pct, 85);
    expect(dy.mode, 'dynamic');
    final a = analyzeScreen([
      'Слот: 1096,67₽\n359682321',
      'Пропущено время 41,00 мин.\nКорректировки нет, пока вы новичок в «Прогрессе»\n-102,50 ₽',
      'Заказы\n1096,67 ₽',
      '21:00\nWhy Not Sushi\n116,94 ₽\nдоплата 85%', '21:29\nПятёрочка\n267,16 ₽\nдоплата 90%',
    ].map((l) => SnapNode(l, bounds: const [0, 0, 10, 10])).toList());
    expect(a.screen, Screen.foodSlot);
    expect(a.missed, 0);
    expect(a.lines.first, contains('динамический'));
  });

  test('расписание и список районов', () {
    SnapNode n(String l) => SnapNode(l, bounds: const [0, 0, 10, 10]);
    expect(classifyScreen([n('Расписание'), n('сб\n28'), n('12:00 – 20:00\nПражская - Аннино\nДоставки на районе'), n('Добавить слот')]), Screen.foodSchedule);
    final nodes = [n('Районы'), n('Поиск...'), n('Таганская\nМного заказов'), n('Коммунарка'), n('Пражская - Аннино'), n('Много заказов'), n('Бирюлёво Западное')];
    expect(classifyScreen(nodes), Screen.foodDistricts);
    expect(parseDistricts(nodes), ['Таганская', 'Коммунарка', 'Пражская - Аннино', 'Бирюлёво Западное']);
  });

  test('заказ Еды: поля отдельными узлами (как на телефоне)', () {
    final labels = [
      'Заказ', 'Откуда', 'Варшавское шоссе, 135Б', 'Куда', 'Дорожная улица, 46к5',
      'Оплата за заказ', '157,49 ₽', 'Стоимость заказа', '101,24 ₽', 'Платное ожидание', '30,00 ₽',
      'Доплата 20%', '26,25 ₽', 'Детали', 'Расстояние', '1,3 км', 'Вес', '0,5 кг', 'Статус', 'Завершён',
    ];
    final o = parseFoodOrder(labels);
    expect(o.payment, 15749);
    expect(o.cost, 10124);
    expect(o.waiting, 3000);
    expect(o.surcharge, 2625);
    expect(o.surchargePct, 20);
    expect(o.km, 1.3);
    expect(o.kg, 0.5);
    expect(o.from, 'Варшавское шоссе, 135Б');
    expect(o.status, 'Завершён');
    final a = analyzeScreen(labels.map((l) => SnapNode(l, bounds: const [0, 0, 10, 10])).toList());
    expect(a.screen, Screen.foodOrder);
    expect(a.missed, 0);
    expect(a.checks.single.ok, isTrue);
    // и одной подписью тоже
    final b = parseFoodOrder(['Заказ', 'Оплата за заказ\n157,49 ₽', 'Стоимость заказа\n101,24 ₽', 'Доплата 20%\n26,25 ₽']);
    expect(b.payment, 15749);
    expect(b.surcharge, 2625);
  });
}
