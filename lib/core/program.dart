import '../data/store.dart';
import 'dates.dart';
import 'summary.dart';

/// Программа «Стабильный доход» (ТЗ 8.4). Параметры хранятся в настройках.
class ProgramParams {
  DateTime start;
  int goalKop;
  int periods, periodDays;
  double thr1, thr2; // заказов/час
  int rateKop; // ставка, коп./час
  int bonusPct;
  double minHours;
  int minPro;
  ProgramParams({DateTime? start, this.goalKop = 40000000, this.periods = 6, this.periodDays = 14, this.thr1 = 2, this.thr2 = 3, this.rateKop = 50000, this.bonusPct = 15, this.minHours = 80, this.minPro = 2})
      : start = start ?? DateTime(2026, 11, 27);

  static Future<ProgramParams> load(Store st) async {
    Future<String?> g(String k) => st.getKv('prog.$k');
    final p = ProgramParams();
    final s = await g('start');
    if (s != null) p.start = parseIso(s);
    p.goalKop = int.tryParse(await g('goal') ?? '') ?? p.goalKop;
    p.periods = int.tryParse(await g('periods') ?? '') ?? p.periods;
    p.periodDays = int.tryParse(await g('days') ?? '') ?? p.periodDays;
    p.thr1 = double.tryParse(await g('thr1') ?? '') ?? p.thr1;
    p.thr2 = double.tryParse(await g('thr2') ?? '') ?? p.thr2;
    p.rateKop = int.tryParse(await g('rate') ?? '') ?? p.rateKop;
    p.bonusPct = int.tryParse(await g('bonus') ?? '') ?? p.bonusPct;
    p.minHours = double.tryParse(await g('minH') ?? '') ?? p.minHours;
    p.minPro = int.tryParse(await g('minPro') ?? '') ?? p.minPro;
    return p;
  }

  Future<void> save(Store st) async {
    await st.setKv('prog.start', iso(start));
    await st.setKv('prog.goal', '$goalKop');
    await st.setKv('prog.periods', '$periods');
    await st.setKv('prog.days', '$periodDays');
    await st.setKv('prog.thr1', '$thr1');
    await st.setKv('prog.thr2', '$thr2');
    await st.setKv('prog.rate', '$rateKop');
    await st.setKv('prog.bonus', '$bonusPct');
    await st.setKv('prog.minH', '$minHours');
    await st.setKv('prog.minPro', '$minPro');
  }
}

class PeriodStat {
  final int index;
  final DateTime from, to;
  final double hours; // только Еда
  final int orders;
  final int pro; // «прошки», вводятся вручную
  final int daysLeft;
  final bool current, finished;
  final ProgramParams p;
  PeriodStat(this.index, this.from, this.to, this.hours, this.orders, this.pro, this.daysLeft, this.current, this.finished, this.p);

  double? get ordersPerHour => hours <= 0 ? null : orders / hours;
  double get hoursMissing => (p.minHours - hours) < 0 ? 0 : p.minHours - hours;
  int get proMissing => (p.minPro - pro) < 0 ? 0 : p.minPro - pro;

  /// Сколько заказов не хватает до порога при текущих часах.
  int ordersMissing(double thr) {
    final need = (thr * hours).ceil() - orders;
    return need < 0 ? 0 : need;
  }

  /// Достигнутый уровень: 0 — ниже порога 1, 1 — порог 1, 2 — порог 2.
  int get level {
    final v = ordersPerHour ?? 0;
    return v >= p.thr2 ? 2 : v >= p.thr1 ? 1 : 0;
  }

  bool get conditionsMet => hours >= p.minHours && pro >= p.minPro;

  // Формулы ТЗ 8.4 (как в таблице «Стабильный доход»):
  //   гарантия = условия И заказов/ч ≥ порог1 ? часы × ставка : 0
  //   бонус    = условия И заказов/ч ≥ порог2 ? гарантия × бонус% : 0
  //   уже получено = заказы × 100 ₽;  доплата = max(0, гарантия + бонус − уже получено)
  int get guaranteeKop => conditionsMet && level >= 1 ? (hours * p.rateKop).round() : 0;
  int get bonusKop => conditionsMet && level >= 2 ? (guaranteeKop * p.bonusPct / 100).round() : 0;
  int get receivedKop => orders * 10000;
  int get payoutKop {
    final v = guaranteeKop + bonusKop - receivedKop;
    return v < 0 ? 0 : v;
  }

  /// Статус по формуле таблицы.
  String get formulaStatus {
    if (!conditionsMet) return 'Условия не выполнены';
    if (guaranteeKop == 0) return 'Нет гарантии';
    if (bonusKop == 0) return 'Гарантия по ставке';
    return 'Гарантия + бонус';
  }

  String get status {
    if (!finished && !current) return 'впереди';
    return current ? 'идёт: $formulaStatus' : formulaStatus;
  }
}

class ProgramReport {
  final List<PeriodStat> periods;
  final int earnedKop; // на руки с даты старта
  final ProgramParams p;
  ProgramReport(this.periods, this.earnedKop, this.p);
  double get goalProgress => p.goalKop <= 0 ? 0 : earnedKop / p.goalKop;
}

Future<ProgramReport> buildProgram(Store st, {DateTime? now}) async {
  final p = await ProgramParams.load(st);
  final today0 = now ?? DateTime.now();
  final today = DateTime(today0.year, today0.month, today0.day);
  final end = DateTime(p.start.year, p.start.month, p.start.day + p.periods * p.periodDays - 1);
  final shifts = await buildShifts(st, p.start, end);
  final pros = await st.kvPrefix('pro|');
  var earned = 0;
  for (final s in shifts) {
    earned += s.onHand;
  }
  final out = <PeriodStat>[];
  for (var i = 0; i < p.periods; i++) {
    final from = DateTime(p.start.year, p.start.month, p.start.day + i * p.periodDays);
    final to = DateTime(from.year, from.month, from.day + p.periodDays - 1);
    var h = 0.0;
    var o = 0;
    for (final s in shifts.where((x) => x.service == 'food' && !x.date.isBefore(from) && !x.date.isAfter(to))) {
      h += s.hours;
      o += s.orders;
    }
    final cur = !today.isBefore(from) && !today.isAfter(to);
    final fin = today.isAfter(to);
    final left = cur ? to.difference(today).inDays : (fin ? 0 : p.periodDays);
    out.add(PeriodStat(i + 1, from, to, h, o, int.tryParse(pros['pro|$i'] ?? '') ?? 0, left, cur, fin, p));
  }
  return ProgramReport(out, earned, p);
}
