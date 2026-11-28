/// Разбор сумм (ТЗ 5.1). Суммы хранятся в копейках (int).
final RegExp _moneyRe = RegExp(r'^([-−]?)\s*(\d[\d    ]*)(?:[.,](\d{1,2}))?\s*₽$');

/// "1 354,35 ₽", "1354,35₽", "−0,41 ₽", "470,4 ₽" -> копейки. null, если не сумма.
int? parseMoney(String s) {
  final m = _moneyRe.firstMatch(s.trim());
  if (m == null) return null;
  final neg = m.group(1)!.isNotEmpty;
  final whole = int.parse(m.group(2)!.replaceAll(RegExp(r'[\s   ]'), ''));
  var frac = m.group(3) ?? '0';
  if (frac.length == 1) frac = '${frac}0';
  final v = whole * 100 + int.parse(frac);
  return neg ? -v : v;
}

bool looksLikeMoney(String s) => parseMoney(s) != null;

/// Копейки -> "2 281,68 ₽".
String formatMoney(int kop) {
  final neg = kop < 0;
  final a = kop.abs();
  final whole = (a ~/ 100).toString();
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(' ');
    buf.write(whole[i]);
  }
  final f = a % 100;
  final frac = f == 0 ? '' : ',${f.toString().padLeft(2, '0')}';
  return '${neg ? '−' : ''}$buf$frac ₽';
}

/// Нормализация подписи (ТЗ раздел 2): NBSP/узкие пробелы -> пробел, trim, \n сохраняется.
String normalizeLabel(String s) =>
    s.replaceAll(RegExp(r'[   ]'), ' ').trim();
