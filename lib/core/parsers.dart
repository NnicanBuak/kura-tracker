import 'money.dart';

/// Разбор экранов (ТЗ раздел 5). Вход — подписи узлов (label).

class DayRow {
  final String type; // order | slot | other
  final String time; // «22:58» или «20:00–00:00»
  final String title;
  final int amount; // копейки
  final String? category; // 4-я строка — признак фильтра
  DayRow(this.type, this.time, this.title, this.amount, this.category);
  String get key => '$time|$amount';
  @override
  String toString() => '$type $time $title $amount ${category ?? ''}';
}

class DayData {
  final Map<String, int> plates;
  final List<DayRow> rows;
  final bool filtered;
  DayData(this.plates, this.rows, this.filtered);
}

const foodPlates = ['Вознаграждение', 'Комиссия партнера', 'Налог'];
const deliveryPlates = ['Картой', 'Бонусы', 'Комиссия сервиса', 'Комиссии партнёра', 'В счёт уплаты налога'];

final _rowRe = RegExp(r'^(\d{2}:\d{2}(?:–\d{2}:\d{2})?)\n');

String rowType(String title) {
  final t = title.trim();
  if (t.startsWith('Заказ')) return 'order';
  if (t.toLowerCase().contains('слот')) return 'slot';
  return 'other';
}

/// Одна строка списка дня: «HH:MM[–HH:MM]⏎Заголовок⏎сумма[⏎категория]».
DayRow? parseDayRow(String label) {
  if (!_rowRe.hasMatch(label)) return null;
  final parts = label.split('\n');
  if (parts.length < 3) return null;
  final amount = parseMoney(parts[2]);
  if (amount == null) return null;
  return DayRow(rowType(parts[1]), parts[0], parts[1], amount, parts.length > 3 ? parts[3] : null);
}

final _pureMoneyRe = RegExp(r'^[−–-]?\s*\d[\d\s\u00a0\u202f]*(?:[,.]\d{1,2})?\s*₽$');
final _plateLineRe = RegExp(r'^([А-Яа-яЁёA-Za-z][^\n\d−–]*?)[\s,:]+([−–-]?\s*\d[\d\s\u00a0\u202f]*(?:[,.]\d{1,2})?\s*₽)$');

/// Подпись — только сумма («226,89 ₽»), без названия.
bool isPureMoney(String l) => _pureMoneyRe.hasMatch(l.trim());

/// Итог дня — первая подпись, состоящая только из суммы.
int? dayTotal(List<String> labels) {
  for (final l in labels) {
    if (isPureMoney(l)) return parseMoney(l);
  }
  return null;
}

/// Одна плашка: «Название⏎сумма» или «Название сумма ₽» в одну строку
/// (так плашки Еды выглядят на реальном телефоне: «Вознаграждение 271,68 ₽»).
MapEntry<String, int>? parsePlate(String l) {
  if (_rowRe.hasMatch(l)) return null;
  final p = l.split('\n');
  if (p.length == 2 && !RegExp(r'^\d').hasMatch(p[0])) {
    final v = parseMoney(p[1]);
    if (v != null && isPureMoney(p[1])) return MapEntry(p[0].trim(), v);
  }
  if (p.length == 1) {
    final m = _plateLineRe.firstMatch(l.trim());
    if (m != null) {
      final v = parseMoney(m.group(2)!);
      if (v != null) return MapEntry(m.group(1)!.trim(), v);
    }
  }
  return null;
}

Map<String, int> parsePlates(List<String> labels) {
  final out = <String, int>{};
  for (final l in labels) {
    final e = parsePlate(l);
    if (e != null) out[e.key] = e.value;
  }
  return out;
}

/// Объединение строк из нескольких снимков без повторов (ТЗ 4.3).
List<DayRow> mergeRows(Iterable<DayRow> rows) {
  final seen = <String>{};
  final out = <DayRow>[];
  for (final r in rows) {
    if (seen.add('${r.key}|${r.title}')) out.add(r);
  }
  return out;
}

DayData parseDay(List<List<String>> snapshots, {required bool food}) {
  final plates = <String, int>{};
  final rows = <DayRow>[];
  var first = true;
  for (final labels in snapshots) {
    if (first) {
      final p = parsePlates(labels);
      final known = food ? foodPlates : deliveryPlates;
      p.forEach((k, v) {
        if (known.contains(k) || !food) plates[k] = v;
      });
      first = false;
    }
    for (final l in labels) {
      final r = parseDayRow(l);
      if (r != null) rows.add(r);
    }
  }
  final merged = mergeRows(rows);
  return DayData(plates, merged, merged.any((r) => r.category != null));
}

/// Слот Еды и подобные подписи «Ключ⏎Значение⏎Ключ⏎…» (ТЗ 5.3).
Map<String, String> kv(String label, {Set<String> known = const {}}) {
  final lines = label.split('\n');
  final out = <String, String>{};
  var i = 0;
  while (i < lines.length) {
    final key = lines[i].trim();
    final isKey = known.contains(key) || (i + 1 < lines.length && looksLikeMoney(lines[i + 1]) && parseMoney(key) == null);
    if (isKey && i + 1 < lines.length) {
      out[key] = lines[i + 1].trim();
      i += 2;
    } else {
      i++;
    }
  }
  return out;
}

const _detailKeys = {
  'Расстояние', 'Вес', 'Статус', 'Номер заказа', 'Начало', 'Завершение', 'Откуда', 'Куда', 'Оплата за заказ',
  'Стоимость заказа', 'Платное ожидание', 'Цена', 'Итого', 'Пробег', 'Оплата', 'Тариф', 'Чей заказ',
};

double? _num(String? s) {
  if (s == null) return null;
  final m = RegExp(r'[\d]+(?:[.,]\d+)?').firstMatch(s);
  return m == null ? null : double.parse(m.group(0)!.replaceAll(',', '.'));
}

/// Строка заказа в слоте Еды: «14:17⏎Вкусно – и точка⏎100,00 ₽⏎коэф 1.0»
/// (стабильный режим) или «21:00⏎Why Not Sushi⏎116,94 ₽⏎доплата 85%» (динамический).
class SlotOrderRow {
  final String time;
  final String? place;
  final int? amount;
  final double? coef; // «коэф 1.0» — признак стабильного режима
  final int? pct; // «доплата 85%» — признак динамического режима
  SlotOrderRow(this.time, this.place, this.amount, this.coef, this.pct);
  /// Режим по надписи в строке: «коэф» — стабильный; иначе динамический
  /// («доплата N%» бывает не у всех заказов динамического режима).
  String get mode => coef != null ? 'stable' : 'dynamic';
}

SlotOrderRow? parseSlotOrderRow(String label) {
  final parts = label.split('\n').map((e) => e.trim()).toList();
  if (parts.length < 2 || !RegExp(r'^\d{2}:\d{2}$').hasMatch(parts[0])) return null;
  String? place;
  int? amount;
  double? coef;
  int? pct;
  for (final x in parts.skip(1)) {
    final c = RegExp(r'^коэф\.?\s*([\d.,]*)', caseSensitive: false).firstMatch(x);
    final d = RegExp(r'^доплата\s*(\d+)\s*%', caseSensitive: false).firstMatch(x);
    if (c != null) {
      coef = double.tryParse(c.group(1)!.replaceAll(',', '.')) ?? 1.0;
    } else if (d != null) {
      pct = int.parse(d.group(1)!);
    } else if (amount == null && isPureMoney(x)) {
      amount = parseMoney(x);
    } else {
      place ??= x;
    }
  }
  return SlotOrderRow(parts[0], place, amount, coef, pct);
}

class FoodOrder {
  final String? number, from, to, status, start, end;
  final int? payment, cost, waiting, surcharge;
  final double? km, kg;
  final int? surchargePct;
  /// Все пары «поле → значение» с экрана, в том числе незнакомые (чтобы ничего не терять).
  final Map<String, String> fields;
  FoodOrder({this.number, this.from, this.to, this.status, this.start, this.end, this.payment, this.cost, this.waiting, this.surcharge, this.km, this.kg, this.surchargePct, this.fields = const {}});
}

/// Пары «название → сумма» из потока строк (подробности стоимости заказа и т. п.).
Map<String, int> parseMoneyPairs(List<String> labels) {
  final lines = <String>[
    for (final l in labels)
      for (final x in l.split('\n'))
        if (x.trim().isNotEmpty) x.trim(),
  ];
  final out = <String, int>{};
  for (var i = 0; i + 1 < lines.length; i++) {
    final k = lines[i];
    if (isPureMoney(k) || !isPureMoney(lines[i + 1])) continue;
    out.putIfAbsent(k, () => parseMoney(lines[i + 1])!);
    i++;
  }
  return out;
}

/// Заказ Еды: два экрана (до и после прокрутки) -> одна запись (ТЗ 5.4).
/// На телефоне ключ и значение бывают как одной подписью («Стоимость заказа⏎101,24 ₽»),
/// так и отдельными узлами («Стоимость заказа», «101,24 ₽») — поэтому разбираем
/// сплошной поток строк всех подписей подряд.
FoodOrder parseFoodOrder(List<String> labels) {
  final lines = <String>[
    for (final l in labels)
      for (final x in l.split('\n'))
        if (x.trim().isNotEmpty) x.trim(),
  ];
  final m = <String, String>{};
  int? surcharge;
  int? pct;
  for (var i = 0; i < lines.length; i++) {
    final key = lines[i];
    final next = i + 1 < lines.length ? lines[i + 1] : null;
    final d = RegExp(r'^Доплата\s*(\d+)\s*%$').firstMatch(key);
    if (d != null && next != null && isPureMoney(next)) {
      pct = int.parse(d.group(1)!);
      surcharge = parseMoney(next);
      i++;
      continue;
    }
    if (next == null || m.containsKey(key)) continue;
    if (_detailKeys.contains(key) || (isPureMoney(next) && parseMoney(key) == null && !RegExp(r'^\d').hasMatch(key))) {
      m[key] = next;
      i++;
    }
  }
  return FoodOrder(
    number: m['Номер заказа'], from: m['Откуда'], to: m['Куда'], status: m['Статус'],
    start: m['Начало'], end: m['Завершение'],
    payment: m['Оплата за заказ'] == null ? null : parseMoney(m['Оплата за заказ']!),
    cost: m['Стоимость заказа'] == null ? null : parseMoney(m['Стоимость заказа']!),
    waiting: m['Платное ожидание'] == null ? null : parseMoney(m['Платное ожидание']!),
    surcharge: surcharge, surchargePct: pct, km: _num(m['Расстояние']), kg: _num(m['Вес']),
    fields: m,
  );
}

class Trip {
  final String? date, time, number, from, to, distance, tariff, payment, owner;
  final int? orderSum, price, fees, tax, total;
  final Map<String, int> extras; // доплаты
  final int? durationSec;
  Trip({this.date, this.time, this.number, this.from, this.to, this.distance, this.tariff, this.payment, this.owner,
      this.orderSum, this.price, this.fees, this.tax, this.total, this.extras = const {}, this.durationSec});
}

/// Поездка Доставки (ТЗ 5.5).
Trip parseTrip(List<String> labels) {
  String? date, time, number;
  int? orderSum, fees, durationSec;
  final big = <String, String>{};
  for (final l in labels) {
    final h = RegExp(r'^Поездка\n(.+?), (\d\d:\d\d)$', dotAll: true).firstMatch(l);
    if (h != null) {
      date = h.group(1);
      time = h.group(2);
      continue;
    }
    final p = l.split('\n');
    if (p.length == 2) {
      if (p[0] == 'Заказ') { orderSum = parseMoney(p[1]); continue; }
      if (p[0] == 'Сборы') { fees = parseMoney(p[1]); continue; }
      if (p[0] == 'Номер заказа') { number = p[1]; continue; }
      if (p[0] == 'Длительность поездки') {
        final d = RegExp(r'^(\d+):(\d\d)$').firstMatch(p[1]);
        if (d != null) durationSec = int.parse(d.group(1)!) * 60 + int.parse(d.group(2)!);
        continue;
      }
    }
    if (l.contains('\nИтого\n') || l.startsWith('Откуда\n')) {
      big.addAll(kv(l, known: _detailKeys));
    }
  }
  int? mv(String k) => big[k] == null ? null : parseMoney(big[k]!);
  const nonExtra = {'Цена', 'Итого', 'Удержание в счёт уплаты налогов'};
  final extras = <String, int>{};
  big.forEach((k, v) {
    final x = parseMoney(v);
    if (x != null && !nonExtra.contains(k) && !_detailKeys.contains(k)) extras[k] = x;
  });
  final taxRaw = mv('Удержание в счёт уплаты налогов');
  return Trip(
    date: date, time: time, number: number, from: big['Откуда'], to: big['Куда'], distance: big['Пробег'],
    tariff: big['Тариф'], payment: big['Оплата'], owner: big['Чей заказ'], orderSum: orderSum, price: mv('Цена'),
    fees: fees, tax: taxRaw, total: mv('Итого'), extras: extras, durationSec: durationSec,
  );
}
