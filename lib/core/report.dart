import 'dates.dart';
import 'summary.dart';

/// Сводные выгрузки в CSV: по дням и по неделям, Еда и Доставка раздельно + «Всего».
class _Agg {
  int onHand = 0, orders = 0, fixed = 0, bonus = 0, tips = 0, base = 0, commission = 0, tax = 0;
  double hours = 0, span = 0, pause = 0;
  void add(DayShift d) {
    onHand += d.onHand;
    orders += d.orders;
    fixed += d.fixedKop;
    hours += d.hours;
    span += d.spanHours;
    pause += d.pauseHours;
    final p = ((d.day['plates'] as Map?) ?? {}).cast<String, dynamic>();
    p.forEach((k, v) {
      final n = k.toLowerCase();
      final x = v as int;
      if (n.contains('бонус')) {
        bonus += x;
      } else if (n.contains('чаев')) {
        tips += x;
      } else if (n.contains('комисс')) {
        commission += x;
      } else if (n.contains('налог')) {
        tax += x;
      } else {
        base += x; // «Вознаграждение» (Еда) / «Картой» (Доставка)
      }
    });
  }
}

String _rub(int kop) => (kop / 100).toStringAsFixed(2).replaceAll('.', ',');
String _h(double h) => h.toStringAsFixed(2).replaceAll('.', ',');
String _opt(num? v, String Function(num) f) => v == null ? '' : f(v);

const _header = 'Период;Сервис;На руки, ₽;Часы в работе;Часы всего (с перерывами);Пауза, ч;Заказы;₽/час;₽/заказ;Заказов/час;'
    'Фиксированная оплата (слоты), ₽;Базовый доход до удержаний, ₽;Бонусы, ₽;Чаевые, ₽;Комиссии, ₽;Налог, ₽;Дней';

String _row(String period, String svc, _Agg a, int days) {
  final perH = a.hours > 0 ? (a.onHand / a.hours).round() : null;
  final perO = a.orders > 0 ? (a.onHand / a.orders).round() : null;
  final oph = a.hours > 0 ? a.orders / a.hours : null;
  return [
    period, svc, _rub(a.onHand), _h(a.hours), _h(a.span), _h(a.pause), '${a.orders}',
    _opt(perH, (v) => _rub(v.toInt())), _opt(perO, (v) => _rub(v.toInt())), _opt(oph, (v) => _h(v.toDouble())),
    _rub(a.fixed), _rub(a.base), _rub(a.bonus), _rub(a.tips), _rub(a.commission), _rub(a.tax), '$days',
  ].join(';');
}

String _svcName(String s) => s == 'food' ? 'Яндекс Еда' : 'Яндекс Доставка';

DateTime weekStart(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

String _weekLabel(DateTime ws) {
  final we = DateTime(ws.year, ws.month, ws.day + 6);
  return '${ruDate(ws)}–${ruDate(we)}';
}

String _build(List<DayShift> shifts, String Function(DateTime) periodOf, String Function(DateTime) sortKey) {
  final groups = <String, Map<String, _Agg>>{}; // sortKey|label -> svc -> agg
  final days = <String, Map<String, int>>{};
  for (final d in shifts) {
    final k = '${sortKey(d.date)}|${periodOf(d.date)}';
    final g = groups.putIfAbsent(k, () => {});
    g.putIfAbsent(d.service, _Agg.new).add(d);
    g.putIfAbsent('all', _Agg.new).add(d);
    final c = days.putIfAbsent(k, () => {});
    c[d.service] = (c[d.service] ?? 0) + 1;
    c['all'] = (c['all'] ?? 0) + 1;
  }
  final keys = groups.keys.toList()..sort();
  final b = StringBuffer('$_header\n');
  for (final k in keys) {
    final label = k.split('|').last;
    for (final svc in ['food', 'delivery']) {
      final a = groups[k]![svc];
      if (a != null) b.writeln(_row(label, _svcName(svc), a, days[k]![svc]!));
    }
    b.writeln(_row(label, 'Всего', groups[k]!['all']!, days[k]!['all']!));
  }
  return b.toString();
}

/// По дням: по строке на сервис + «Всего» на каждую дату.
String dailyCsv(List<DayShift> shifts) => _build(shifts, (d) => ruDate(d), (d) => iso(d));

/// По неделям (пн–вс).
String weeklyCsv(List<DayShift> shifts) => _build(shifts, (d) => _weekLabel(weekStart(d)), (d) => iso(weekStart(d)));
