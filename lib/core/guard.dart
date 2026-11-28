/// Сторож нажатий (ТЗ раздел 7): белый список + запрет по подписи.
final List<String> _forbidden = [
  'включить поиск', 'выбрать цель', 'сообщить о проблеме', 'поддержка', 'помощь', 'баланс',
  'автоуплата', 'сплит', 'чаевые', 'бесплатная карта', 'выберите вариант', 'регистр', 'вывести', 'вывод',
];

final List<RegExp> _allowed = [
  RegExp(r'^(Деньги|Главная|Профиль)$', caseSensitive: false),
  RegExp(r'^Сегодня', caseSensitive: false),
  RegExp(r'^Часы\n'),
  RegExp(r'^День$'),
  RegExp(r'^Мои сервисы$', caseSensitive: false),
  RegExp(r'^(Еда|Доставка)(\n|$)'),
  RegExp(r'^Заказы\n', dotAll: true),
  // ячейки полосы дней: «[сумма\n]день\nМес»
  RegExp(r'^(?:[\d  ,.−-]+\n)?\d{1,2}\n[А-Яа-я]{3}$'),
  // плашки-фильтры дня: «Картой 2 107 ₽» или «Картой⏎2 107 ₽» (4.4)
  RegExp(r'^[А-ЯЁа-яё][^\n₽\d]*[\s\n][−–-]?\d[\d  ]*(?:,\d{1,2})?\s?₽$'),
  // строки заказов/слотов: «HH:MM[–HH:MM]\n…»
  RegExp(r'^\d{2}:\d{2}(–\d{2}:\d{2})?\n', dotAll: true),
];

/// Подпись содержит запрещённое слово (для красных рамок в калибровке).
bool isForbiddenLabel(String label) {
  final low = label.toLowerCase();
  return _forbidden.any(low.contains);
}

class ClickDenied implements Exception {
  final String label;
  final String reason;
  ClickDenied(this.label, this.reason);
  @override
  String toString() => 'Нажатие запрещено ($reason): «${label.replaceAll('\n', ' ⏎ ')}»';
}

/// Диалоги парка: можно нажать только свой парк.
/// Для сравнения названий: нижний регистр, без эмодзи и знаков препинания.
String normPark(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-zа-яё0-9 ]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Название на кнопке диалога начинается с названия парка (эмодзи не важны).
bool isPark(String label, String parkName) {
  final n = normPark(parkName);
  return n.isNotEmpty && normPark(label).startsWith(n);
}

bool allowedParkTarget(String label, String parkName) => isPark(label, parkName);

/// Бросает [ClickDenied], если нажимать нельзя.
void guardClick(String label, {bool parkDialog = false, String parkName = 'Дарк Парк', List<RegExp> extraAllowed = const []}) {
  final low = label.toLowerCase();
  if (parkDialog) {
    if (!allowedParkTarget(label, parkName)) throw ClickDenied(label, 'чужой парк');
    return;
  }
  for (final f in _forbidden) {
    if (low.contains(f)) throw ClickDenied(label, 'запрещено «$f»');
  }
  if (![..._allowed, ...extraAllowed].any((re) => re.hasMatch(label))) {
    throw ClickDenied(label, 'вне белого списка');
  }
}
