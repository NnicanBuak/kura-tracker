const monthsGen = ['января','февраля','марта','апреля','мая','июня','июля','августа','сентября','октября','ноября','декабря'];
const _abbr = ['янв','фев','мар','апр','май','июн','июл','авг','сен','окт','ноя','дек'];

String iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String ruDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
DateTime parseIso(String s) => DateTime.parse(s);

DateTime _withYear(int day, int month, DateTime now) {
  // месяц позже текущего -> прошлый год (ТЗ 4.2)
  final y = month > now.month ? now.year - 1 : now.year;
  return DateTime(y, month, day);
}

/// «27 ноября» / «26 ноября, 22:58» -> дата.
DateTime? parseRuDay(String s, DateTime now) {
  final m = RegExp(r'^(\d{1,2}) ([а-яё]+)', caseSensitive: false).firstMatch(s.trim());
  if (m == null) return null;
  final i = monthsGen.indexOf(m.group(2)!.toLowerCase());
  if (i < 0) return null;
  return _withYear(int.parse(m.group(1)!), i + 1, now);
}

/// Ячейка полосы: «[сумма⏎]день⏎Мес».
class StripCell {
  final DateTime date;
  final int? amount;
  StripCell(this.date, this.amount);
}

final _stripRe = RegExp(r'^(?:(.+?)\n)?(\d{1,2})\n([А-Яа-я]{3})$');

DateTime? parseStripDate(String label, DateTime now) {
  final m = _stripRe.firstMatch(label);
  if (m == null) return null;
  final i = _abbr.indexOf(m.group(3)!.toLowerCase());
  if (i < 0) return null;
  return _withYear(int.parse(m.group(2)!), i + 1, now);
}
