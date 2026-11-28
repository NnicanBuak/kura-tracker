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

/// Плашка: «Название⏎сумма» (допускается «Название, сумма» на одной строке).
Map<String, int> parsePlates(List<String> labels) {
  final out = <String, int>{};
  for (final l in labels) {
    final p = l.split('\n');
    if (p.length == 2) {
      final v = parseMoney(p[1]);
      if (v != null && !_rowRe.hasMatch(l) && !RegExp(r'^\d').hasMatch(p[0])) out[p[0].trim()] = v;
    }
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

class FoodOrder {
  final String? number, from, to, status, start, end;
  final int? payment, cost, waiting, surcharge;
  final double? km, kg;
  final int? surchargePct;
  FoodOrder({this.number, this.from, this.to, this.status, this.start, this.end, this.payment, this.cost, this.waiting, this.surcharge, this.km, this.kg, this.surchargePct});
}

/// Заказ Еды: два экрана (до и после прокрутки) -> одна запись (ТЗ 5.4).
FoodOrder parseFoodOrder(List<String> labels) {
  final m = <String, String>{};
  int? surcharge;
  int? pct;
  for (final l in labels) {
    m.addAll(kv(l, known: _detailKeys));
    final d = RegExp(r'^Доплата (\d+)%\n(.+)$', dotAll: true).firstMatch(l);
    if (d != null) {
      pct = int.parse(d.group(1)!);
      surcharge = parseMoney(d.group(2)!);
    }
  }
  return FoodOrder(
    number: m['Номер заказа'], from: m['Откуда'], to: m['Куда'], status: m['Статус'],
    start: m['Начало'], end: m['Завершение'],
    payment: m['Оплата за заказ'] == null ? null : parseMoney(m['Оплата за заказ']!),
    cost: m['Стоимость заказа'] == null ? null : parseMoney(m['Стоимость заказа']!),
    waiting: m['Платное ожидание'] == null ? null : parseMoney(m['Платное ожидание']!),
    surcharge: surcharge, surchargePct: pct, km: _num(m['Расстояние']), kg: _num(m['Вес']),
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
