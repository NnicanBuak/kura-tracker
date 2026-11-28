/// Показатели смены (ТЗ 8.1): одна строка = день + сервис.
class Shift {
  final int onHand; // копейки, итог дня
  final double hours;
  final int orders;
  const Shift({required this.onHand, required this.hours, required this.orders});

  /// ₽/час в копейках; null при нулевых часах.
  int? get perHour => hours <= 0 ? null : (onHand / hours).round();
  int? get perOrder => orders == 0 ? null : (onHand / orders).round();
  double? get ordersPerHour => hours <= 0 ? null : orders / hours;
}

/// Часы Доставки: конец − начало − пауза (часы).
double deliveryHours(DateTime start, DateTime end, {double pauseH = 0}) =>
    end.difference(start).inSeconds / 3600 - pauseH;

/// Часы Еды: сумма длительностей слотов − пауза.
double foodHours(Iterable<Duration> slots, {double pauseH = 0}) =>
    slots.fold<int>(0, (a, d) => a + d.inSeconds) / 3600 - pauseH;

/// Слот вида «20:00–00:00» -> длительность (переход через полночь учитывается).
Duration? slotDuration(String t) {
  final m = RegExp(r'^(\d\d):(\d\d)–(\d\d):(\d\d)$').firstMatch(t);
  if (m == null) return null;
  final a = int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  var b = int.parse(m.group(3)!) * 60 + int.parse(m.group(4)!);
  if (b <= a) b += 24 * 60;
  return Duration(minutes: b - a);
}

/// Начало заказа Доставки = завершение − длительность (5.6).
DateTime tripStart(DateTime end, int durationSec) => end.subtract(Duration(seconds: durationSec));

/// Смен с ₽/час ≥ порога (порог в копейках).
int shiftsAbove(Iterable<Shift> shifts, int thresholdKop) =>
    shifts.where((s) => (s.perHour ?? 0) >= thresholdKop).length;
