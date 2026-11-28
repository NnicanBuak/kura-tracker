import 'parsers.dart';

/// Сверка (ТЗ раздел 6). Допуск ±0,02 ₽ = 2 копейки.
const tolerance = 2;

class Check {
  final String name;
  final bool ok;
  final int diff; // копейки
  Check(this.name, this.ok, this.diff);
  @override
  String toString() => '${ok ? '✓' : '!'} $name${ok ? '' : ' ($diff коп.)'}';
}

Check _cmp(String name, int a, int b) => Check(name, (a - b).abs() <= tolerance, a - b);

/// День Доставки: итог = сумма всех плашек.
Check dayDelivery(int total, Map<String, int> plates) =>
    _cmp('День Доставки', total, plates.values.fold(0, (a, b) => a + b));

/// День Еды: итог = Вознаграждение + Комиссия + Налог.
Check dayFood(int total, Map<String, int> p) =>
    _cmp('День Еды', total, (p['Вознаграждение'] ?? 0) + (p['Комиссия партнера'] ?? 0) + (p['Налог'] ?? 0));

/// Слоты дня Еды: сумма строк слотов = Вознаграждение + Комиссия.
Check slotsFood(List<DayRow> rows, Map<String, int> p) => _cmp('Слоты дня',
    rows.where((r) => r.type == 'slot' && r.category == null).fold(0, (a, r) => a + r.amount),
    (p['Вознаграждение'] ?? 0) + (p['Комиссия партнера'] ?? 0));

/// Налог Еды: сумма отрицательных строк «Другое» = плашка «Налог».
Check taxFood(List<DayRow> rows, Map<String, int> p) => _cmp('Налог',
    rows.where((r) => r.type == 'other' && r.amount < 0 && r.category == null).fold(0, (a, r) => a + r.amount),
    p['Налог'] ?? 0);

/// Фильтр: сумма сверху = плашка = сумма строк фильтра.
Check filter(int top, int plate, List<DayRow> rows) => _cmp('Фильтр', top, plate).ok
    ? _cmp('Фильтр (строки)', rows.fold(0, (a, r) => a + r.amount), plate)
    : _cmp('Фильтр', top, plate);

/// Слот: Итого = сумма заказов; N из шапки = число строк.
List<Check> slot(int total, List<int> orderAmounts, int? headerCount) => [
      _cmp('Слот: итого', total, orderAmounts.fold(0, (a, b) => a + b)),
      if (headerCount != null) Check('Слот: число заказов', headerCount == orderAmounts.length, headerCount - orderAmounts.length),
    ];

/// Заказ Еды: оплата = стоимость + платное ожидание + доплата.
Check foodOrder(FoodOrder o) => _cmp('Заказ Еды', o.payment ?? 0, (o.cost ?? 0) + (o.waiting ?? 0) + (o.surcharge ?? 0));

/// Поездка: состав и «на руки» (+ совпадение со строкой дня).
List<Check> trip(Trip t, {int? dayRowAmount}) {
  final extras = t.extras.values.fold(0, (a, b) => a + b);
  return [
    _cmp('Поездка: состав', t.orderSum ?? 0, (t.price ?? 0) + extras),
    _cmp('Поездка: на руки', t.total ?? 0, (t.orderSum ?? 0) + (t.fees ?? 0) + (t.tax ?? 0)),
    if (dayRowAmount != null) _cmp('Поездка и день', t.total ?? 0, dayRowAmount),
  ];
}
