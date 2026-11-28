import '../data/store.dart';
import 'dates.dart';
import 'analytics.dart';

const defaultDistricts = ['Чертаново Южное', 'Чертаново Центральное', 'ЗИЛ', 'Тульская', 'Другое'];

class OrderItem {
  final String kind; // order | trip
  final String key;
  final String service;
  final String date; // ISO
  final String end; // HH:MM
  final String? start;
  final int amount; // коп.
  final double? km;
  final String place;
  final String? number;
  final int coef; // коп.: доплата / коэффициент
  String? district;
  OrderItem(this.kind, this.key, this.service, this.date, this.end, this.start, this.amount, this.km, this.place, this.number, this.coef, {this.district});

  String get distKey => 'district|$kind|$key';
  int get hour => int.tryParse(end.split(':').first) ?? 0;
  int get weekday => parseIso(date).weekday;
}

String? _hm(String? dt) {
  if (dt == null) return null;
  final m = RegExp(r'(\d{1,2}):(\d\d)\s*$').firstMatch(dt.trim());
  return m == null ? null : '${m.group(1)!.padLeft(2, '0')}:${m.group(2)}';
}

double? _km(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) {
    final m = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(v);
    return m == null ? null : double.parse(m.group(1)!.replaceAll(',', '.'));
  }
  return null;
}

OrderItem? itemFrom(Rec r) {
  final d = r.data;
  if (r.kind == 'order') {
    final end = _hm(d['end'] as String?) ?? (d['time'] as String? ?? '');
    return OrderItem('order', r.key, 'food', r.date, end, _hm(d['start'] as String?), (d['payment'] as int?) ?? 0, _km(d['km']),
        (d['place'] as String?) ?? (d['from'] as String?) ?? '', d['number'] as String?, (d['surcharge'] as int?) ?? 0);
  }
  if (r.kind == 'trip') {
    final end = (d['time'] as String?) ?? '';
    String? start;
    final hm = RegExp(r'^(\d\d):(\d\d)').firstMatch(end);
    final dur = d['durationSec'] as int?;
    if (hm != null && dur != null) {
      final day = parseIso(r.date);
      final e = DateTime(day.year, day.month, day.day, int.parse(hm.group(1)!), int.parse(hm.group(2)!));
      final s = tripStart(e, dur);
      start = '${s.hour.toString().padLeft(2, '0')}:${s.minute.toString().padLeft(2, '0')}';
    }
    final extras = ((d['extras'] as Map?) ?? {}).values.fold<int>(0, (a, b) => a + (b as int));
    return OrderItem('trip', r.key, 'delivery', r.date, end, start, (d['total'] as int?) ?? (d['amount'] as int?) ?? 0, _km(d['distance']),
        (d['from'] as String?) ?? '', d['number'] as String?, extras);
  }
  return null;
}

Future<List<String>> loadDistricts(Store st) async {
  final v = await st.getKv('districts');
  if (v == null || v.trim().isEmpty) return List.of(defaultDistricts);
  return v.split('\n').where((e) => e.trim().isNotEmpty).toList();
}

Future<List<OrderItem>> loadOrders(Store st, {String? service, String? from, String? to}) async {
  final recs = [
    if (service == null || service == 'food') ...await st.list('order', from: from, to: to),
    if (service == null || service == 'delivery') ...await st.list('trip', from: from, to: to),
  ];
  final dist = await st.kvPrefix('district|');
  final def = await st.getKv('defaultDistrict');
  final out = <OrderItem>[];
  for (final r in recs) {
    final it = itemFrom(r);
    if (it == null) continue;
    it.district = dist[it.distKey] ?? (def == null || def.isEmpty ? null : def);
    out.add(it);
  }
  out.sort((a, b) {
    final c = b.date.compareTo(a.date);
    return c != 0 ? c : b.end.compareTo(a.end);
  });
  return out;
}

class CutRow {
  final String label;
  int income = 0, orders = 0;
  double km = 0;
  CutRow(this.label);
  int? get perOrder => orders == 0 ? null : (income / orders).round();
  int? get perKm => km <= 0 ? null : (income / km).round();
}

const weekdayNames = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

/// Разрезы (8.2): hour | weekday | district | place.
List<CutRow> cutBy(List<OrderItem> items, String cut) {
  final m = <String, CutRow>{};
  String label(OrderItem o) {
    switch (cut) {
      case 'hour':
        return '${o.hour.toString().padLeft(2, '0')}:00';
      case 'weekday':
        return '${o.weekday}|${weekdayNames[o.weekday - 1]}';
      case 'district':
        return o.district ?? 'Без района';
      default:
        return o.place.isEmpty ? '—' : o.place;
    }
  }

  for (final o in items) {
    final r = m.putIfAbsent(label(o), () => CutRow(label(o)));
    r.income += o.amount;
    r.orders++;
    r.km += o.km ?? 0;
  }
  final list = m.values.toList();
  if (cut == 'hour' || cut == 'weekday') {
    list.sort((a, b) => a.label.compareTo(b.label));
  } else {
    list.sort((a, b) => b.income.compareTo(a.income));
  }
  return list;
}

String cutLabel(CutRow r) => r.label.contains('|') ? r.label.split('|').last : r.label;
