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
  // строки заказов/слотов: «HH:MM[–HH:MM]\n…»
  RegExp(r'^\d{2}:\d{2}(–\d{2}:\d{2})?\n', dotAll: true),
];

class ClickDenied implements Exception {
  final String label;
  final String reason;
  ClickDenied(this.label, this.reason);
  @override
  String toString() => 'Нажатие запрещено ($reason): «${label.replaceAll('\n', ' ⏎ ')}»';
}

/// Диалоги парка: можно нажать только свой парк.
const parkAliases = ['дарк парк', 'dark park'];

/// Название парка из настроек + «Дарк Парк» / «DARK PARK».
RegExp parkRegex(String parkName) =>
    RegExp('^(${[parkName, ...parkAliases].where((e) => e.trim().isNotEmpty).map(RegExp.escape).join('|')})', caseSensitive: false);

bool allowedParkTarget(String label, String parkName) => parkRegex(parkName).hasMatch(label.trim());

/// Бросает [ClickDenied], если нажимать нельзя.
void guardClick(String label, {bool parkDialog = false, String parkName = 'дарк парк', List<RegExp> extraAllowed = const []}) {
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
