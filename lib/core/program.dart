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

/// Режим оплаты Еды за период.
///  • stable — «Стабильный доход»: сразу 100 ₽ за заказ, в конце периода доплата
///    до ставки за час слота (+ бонус при высоком темпе);
///  • dynamic — динамический: платится стоимость заказа, доплат нет.
enum PayMode { auto, stable, dynamic }

const payModeRu = {PayMode.auto: 'Авто', PayMode.stable: 'Стабильный', PayMode.dynamic: 'Динамический'};

/// Условия одного периода: могут меняться от периода к периоду, по умолчанию — из общих параметров.
class PeriodTerms {
  PayMode mode;
  int rateKop; // ставка за час слота
  int perOrderKop; // сколько платят сразу за заказ на стабильном (100 ₽)
  double thr1; // заказов/ч, чтобы доплатили до ставки
  double thr2; // заказов/ч, чтобы добавили бонус
  int bonusPct;
  double minHours;
  int minPro;
  PeriodTerms({this.mode = PayMode.auto, required this.rateKop, this.perOrderKop = 10000, required this.thr1, required this.thr2,
      required this.bonusPct, required this.minHours, required this.minPro});

  factory PeriodTerms.from(ProgramParams p) =>
      PeriodTerms(rateKop: p.rateKop, thr1: p.thr1, thr2: p.thr2, bonusPct: p.bonusPct, minHours: p.minHours, minPro: p.minPro);

  static Future<PeriodTerms> load(Store st, ProgramParams p, int i) async {
    final t = PeriodTerms.from(p);
    final kv = await st.kvPrefix('prog.p$i.');
    String? g(String k) => kv['prog.p$i.$k'];
    t.mode = PayMode.values.firstWhere((m) => m.name == g('mode'), orElse: () => PayMode.auto);
    t.rateKop = int.tryParse(g('rate') ?? '') ?? t.rateKop;
    t.perOrderKop = int.tryParse(g('perOrder') ?? '') ?? t.perOrderKop;
    t.thr1 = double.tryParse(g('thr1') ?? '') ?? t.thr1;
    t.thr2 = double.tryParse(g('thr2') ?? '') ?? t.thr2;
    t.bonusPct = int.tryParse(g('bonus') ?? '') ?? t.bonusPct;
    t.minHours = double.tryParse(g('minH') ?? '') ?? t.minHours;
    t.minPro = int.tryParse(g('minPro') ?? '') ?? t.minPro;
    return t;
  }

  Future<void> save(Store st, int i) async {
    await st.setKv('prog.p$i.mode', mode.name);
    await st.setKv('prog.p$i.rate', '$rateKop');
    await st.setKv('prog.p$i.perOrder', '$perOrderKop');
    await st.setKv('prog.p$i.thr1', '$thr1');
    await st.setKv('prog.p$i.thr2', '$thr2');
    await st.setKv('prog.p$i.bonus', '$bonusPct');
    await st.setKv('prog.p$i.minH', '$minHours');
    await st.setKv('prog.p$i.minPro', '$minPro');
  }
}

/// Режим по собранным заказам. Главный признак — отметка в строке слота:
/// «коэф 1.0» = стабильный, «доплата N%» = динамический. Если отметок нет —
/// по сумме: почти все оплаты ровно «за заказ» (100 ₽) — стабильный.
PayMode? detectMode(List<int> payments, int perOrderKop, {List<String> marks = const []}) {
  final st = marks.where((m) => m == 'stable').length;
  final dy = marks.where((m) => m == 'dynamic').length;
  if (st + dy > 0) return st >= dy ? PayMode.stable : PayMode.dynamic;
  if (payments.isEmpty) return null;
  final fixed = payments.where((x) => x == perOrderKop).length;
  return fixed >= payments.length * 0.8 ? PayMode.stable : PayMode.dynamic;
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
  final PeriodTerms t;
  final PayMode? detected; // по заказам; null — заказов с оплатой нет
  final int ordersPaidKop; // сумма оплат заказов Еды за период
  PeriodStat(this.index, this.from, this.to, this.hours, this.orders, this.pro, this.daysLeft, this.current, this.finished, this.p,
      {PeriodTerms? terms, this.detected, this.ordersPaidKop = 0})
      : t = terms ?? PeriodTerms.from(p);

  /// Действующий режим: выбранный вручную, иначе определённый по заказам, иначе стабильный.
  PayMode get mode => t.mode != PayMode.auto ? t.mode : (detected ?? PayMode.stable);
  bool get stable => mode == PayMode.stable;

  double? get ordersPerHour => hours <= 0 ? null : orders / hours;
  double get hoursMissing => (t.minHours - hours) < 0 ? 0 : t.minHours - hours;
  int get proMissing => (t.minPro - pro) < 0 ? 0 : t.minPro - pro;

  /// Сколько заказов не хватает до порога при текущих часах.
  int ordersMissing(double thr) {
    final need = (thr * hours).ceil() - orders;
    return need < 0 ? 0 : need;
  }

  /// Достигнутый уровень: 0 — ниже порога 1, 1 — порог 1, 2 — порог 2.
  int get level {
    final v = ordersPerHour ?? 0;
    return v >= t.thr2 ? 2 : v >= t.thr1 ? 1 : 0;
  }

  bool get conditionsMet => hours >= t.minHours && pro >= t.minPro;

  // Формулы ТЗ 8.4 (как в таблице «Стабильный доход»):
  //   гарантия = условия И заказов/ч ≥ порог1 ? часы × ставка : 0
  //   бонус    = условия И заказов/ч ≥ порог2 ? гарантия × бонус% : 0
  //   уже получено = заказы × 100 ₽;  доплата = max(0, гарантия + бонус − уже получено)
  //   на динамическом режиме доплат нет: платится стоимость заказа.
  int get guaranteeKop => stable && conditionsMet && level >= 1 ? (hours * t.rateKop).round() : 0;
  int get bonusKop => stable && conditionsMet && level >= 2 ? (guaranteeKop * t.bonusPct / 100).round() : 0;
  int get receivedKop => stable ? orders * t.perOrderKop : ordersPaidKop;
  int get payoutKop {
    final v = guaranteeKop + bonusKop - receivedKop;
    return v < 0 ? 0 : v;
  }

  /// Статус по формуле таблицы.
  String get formulaStatus {
    if (!stable) return 'Динамический: без доплат';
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
    final terms = await PeriodTerms.load(st, p, i);
    final pays = <int>[];
    final marks = <String>[];
    for (final r in await st.list('order', service: 'food', from: iso(from), to: iso(to))) {
      final v = r.data['payment'] ?? r.data['rowAmount'];
      if (v is int) pays.add(v);
      final m = r.data['mode'];
      if (m is String) marks.add(m);
    }
    out.add(PeriodStat(i + 1, from, to, h, o, int.tryParse(pros['pro|$i'] ?? '') ?? 0, left, cur, fin, p,
        terms: terms, detected: detectMode(pays, terms.perOrderKop, marks: marks), ordersPaidKop: pays.fold(0, (a, b) => a + b)));
  }
  return ProgramReport(out, earned, p);
}
