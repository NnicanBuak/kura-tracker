import '../data/store.dart';
import 'analytics.dart';
import 'dates.dart';

class DayShift {
  final String service;
  final DateTime date;
  final String status; // ok | mismatch | incomplete
  final int onHand;
  final double hours;
  final int orders;
  final Map<String, dynamic> day;
  final double spanHours; // от начала до конца, с перерывами
  final double pauseHours;
  final int fixedKop; // сумма слотов (фиксированная оплата)
  DayShift(this.service, this.date, this.status, this.onHand, this.hours, this.orders, this.day, {this.spanHours = 0, this.pauseHours = 0, this.fixedKop = 0});
  Shift get shift => Shift(onHand: onHand, hours: hours, orders: orders);
}

class PeriodSummary {
  final String label;
  final int onHand, orders;
  final double hours;
  final int shiftsOver;
  PeriodSummary(this.label, this.onHand, this.hours, this.orders, this.shiftsOver);
  int? get perHour => hours <= 0 ? null : (onHand / hours).round();
  int? get perOrder => orders == 0 ? null : (onHand / orders).round();
  double? get ordersPerHour => hours <= 0 ? null : orders / hours;
}

double pauseOf(Map<String, String> kv, String svc, String date) => double.tryParse(kv['pause|$svc|$date'] ?? '') ?? 0;

Future<List<DayShift>> buildShifts(Store st, DateTime from, DateTime to) async {
  final days = await st.list('day', from: iso(from), to: iso(to));
  final pauses = await st.kvPrefix('pause|');
  final out = <DayShift>[];
  for (final r in days) {
    final svc = r.service;
    final rows = (r.data['rows'] as List? ?? []).cast<Map>();
    final base = rows.where((x) => x['cat'] == null).toList();
    var onHand = (r.data['total'] as int?) ?? base.fold<int>(0, (a, x) => a + (x['amount'] as int));
    final pause = pauseOf(pauses, svc, r.date);
    double hours;
    int orders;
    double span = 0;
    var fixed = 0;
    if (svc == 'food') {
      final durs = base.where((x) => x['type'] == 'slot').map((x) => slotDuration(x['time'] as String)).whereType<Duration>();
      hours = foodHours(durs, pauseH: pause);
      int? mn, mx;
      for (final x in base.where((x) => x['type'] == 'slot')) {
        final m = RegExp(r'^(\d\d):(\d\d)–(\d\d):(\d\d)$').firstMatch(x['time'] as String);
        if (m == null) continue;
        final a = int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
        var b = int.parse(m.group(3)!) * 60 + int.parse(m.group(4)!);
        if (b <= a) b += 1440;
        if (mn == null || a < mn) mn = a;
        if (mx == null || b > mx) mx = b;
        fixed += x['amount'] as int;
      }
      if (mn != null && mx != null) span = (mx - mn) / 60;
      final os = await st.list('order', service: 'food', from: r.date, to: r.date);
      orders = os.length;
    } else {
      final trips = await st.list('trip', service: 'delivery', from: r.date, to: r.date);
      orders = trips.isNotEmpty ? trips.length : base.where((x) => x['type'] == 'order').length;
      DateTime? first, last;
      for (final t in trips) {
        final hm = RegExp(r'^(\d\d):(\d\d)').firstMatch(t.data['time'] as String? ?? '');
        if (hm == null) continue;
        final d = parseIso(r.date);
        final end = DateTime(d.year, d.month, d.day, int.parse(hm.group(1)!), int.parse(hm.group(2)!));
        final start = tripStart(end, (t.data['durationSec'] as int?) ?? 0);
        if (first == null || start.isBefore(first)) first = start;
        if (last == null || end.isAfter(last)) last = end;
      }
      hours = first == null || last == null ? 0 : deliveryHours(first, last, pauseH: pause);
      span = first == null || last == null ? 0 : last.difference(first).inSeconds / 3600;
    }
    out.add(DayShift(svc, parseIso(r.date), (r.data['status'] as String?) ?? 'ok', onHand, hours < 0 ? 0 : hours, orders, r.data,
        spanHours: span, pauseHours: pause, fixedKop: fixed));
  }
  out.sort((a, b) => b.date.compareTo(a.date));
  return out;
}

PeriodSummary summarize(String label, Iterable<DayShift> d, int thresholdKop) {
  var m = 0, o = 0;
  var h = 0.0;
  for (final x in d) {
    m += x.onHand;
    h += x.hours;
    o += x.orders;
  }
  return PeriodSummary(label, m, h, o, shiftsAbove(d.map((x) => x.shift), thresholdKop));
}
