/// Каталог экранов Яндекс Про (ТЗ раздел 3). Первое совпавшее правило сверху вниз.
const yaProPackage = 'ru.yandex.taximeter';

enum Screen {
  dialogPartnership,
  dialogCooperation,
  services,
  deliveryTrip,
  deliveryIncomeDay,
  deliveryMoney,
  deliveryProfile,
  deliveryOrders,
  foodOrder,
  foodSlot,
  foodIncomeDay,
  foodMoney,
  foodProfile,
  foodHome,
  foodSchedule,
  foodDistricts,
  otherApp,
  unknown,
}

class SnapNode {
  final String label;
  final bool clickable;
  final bool scrollable;
  final List<int> bounds; // l,t,r,b
  final String package;
  const SnapNode(this.label, {this.clickable = false, this.scrollable = false, this.bounds = const [0, 0, 0, 0], this.package = yaProPackage});

  factory SnapNode.fromJson(Map<String, dynamic> j) => SnapNode(
        (j['label'] ?? '') as String,
        clickable: j['clickable'] == true,
        scrollable: j['scrollable'] == true,
        bounds: ((j['bounds'] ?? const [0, 0, 0, 0]) as List).cast<int>(),
        package: (j['package'] ?? yaProPackage) as String,
      );
  Map<String, dynamic> toJson() => {'label': label, 'clickable': clickable, 'scrollable': scrollable, 'bounds': bounds, 'package': package};
}

RegExp _r(String p) => RegExp(p, dotAll: true, caseSensitive: false);

const _months = 'января|февраля|марта|апреля|мая|июня|июля|августа|сентября|октября|ноября|декабря';

/// Правило = набор альтернатив; альтернатива = список признаков (все обязательны).
class _Rule {
  final Screen screen;
  final List<List<RegExp>> alts;
  _Rule(this.screen, this.alts);
}

final List<_Rule> _rules = [
  _Rule(Screen.dialogPartnership, [[_r(r'Выберите вариант партнёрства')]]),
  _Rule(Screen.dialogCooperation, [[_r(r'Выберите вариант сотрудничества')]]),
  _Rule(Screen.services, [[_r(r'Найти существующие профили')]]),
  _Rule(Screen.deliveryTrip, [[_r(r'^Поездка(?![А-Яа-яЁё])'), _r(r'Сообщить о проблеме')]]),
  _Rule(Screen.deliveryIncomeDay, [[_r(r'^День$'), _r(r'^Неделя$')]]),
  _Rule(Screen.deliveryMoney, [[_r(r'^Деньги$'), _r(r'^Слоты$'), _r(r'^Баланс')]]),
  _Rule(Screen.deliveryProfile, [[_r(r'Мои сервисы'), _r(r'^Слоты$')]]),
  _Rule(Screen.deliveryOrders, [[_r(r'Не на линии|Включить поиск заказов')]]),
  _Rule(Screen.foodOrder, [[_r(r'^Заказ$'), _r(r'^Оплата за заказ')]]),
  _Rule(Screen.foodSlot, [[_r(r'^Слот:')]]),
  _Rule(Screen.foodIncomeDay, [
    [_r('^\\d{1,2} ($_months)\$'), _r(r'\n\d{1,2}\n[А-Яа-я]{3}$')],
    [_r(r'\n\d{1,2}\n[А-Яа-я]{3}$'), _r(r'^0 ₽$|Нет данных')],
  ]),
  _Rule(Screen.foodMoney, [[_r(r'^Деньги\nПоддержка$'), _r(r'^Баланс')]]),
  _Rule(Screen.foodProfile, [[_r(r'Мои сервисы'), _r(r'^Главная$')]]),
  _Rule(Screen.foodSchedule, [[_r(r'^Расписание$'), _r(r'^Добавить слот$')]]),
  _Rule(Screen.foodDistricts, [[_r(r'^Районы$'), _r(r'^Поиск')]]),
  _Rule(Screen.foodHome, [[_r(r'Расписание'), _r(r'Часы|Задания для вас')]]),
];

Screen classifyScreen(List<SnapNode> nodes) {
  if (nodes.isEmpty) return Screen.unknown;
  if (nodes.first.package != yaProPackage) return Screen.otherApp;
  final labels = nodes.map((n) => n.label).toList();
  for (final r in _rules) {
    for (final alt in r.alts) {
      if (alt.every((re) => labels.any(re.hasMatch))) return r.screen;
    }
  }
  return Screen.unknown;
}

bool isDeliveryScreen(Screen s) => s.name.startsWith('delivery');
bool isFoodScreen(Screen s) => s.name.startsWith('food');

/// Название экрана по-русски — для оверлея и отчётов.
String screenTitle(Screen s) => const {
      Screen.dialogPartnership: 'Выбор парка при переходе в Еду',
      Screen.dialogCooperation: 'Выбор парка при переходе в Доставку',
      Screen.services: 'Мои сервисы',
      Screen.deliveryTrip: 'Доставка · карточка поездки',
      Screen.deliveryIncomeDay: 'Доставка · доход за день',
      Screen.deliveryMoney: 'Доставка · Деньги',
      Screen.deliveryProfile: 'Доставка · профиль',
      Screen.deliveryOrders: 'Доставка · экран заказов',
      Screen.foodOrder: 'Еда · карточка заказа',
      Screen.foodSlot: 'Еда · карточка слота',
      Screen.foodIncomeDay: 'Еда · доход за день',
      Screen.foodMoney: 'Еда · Деньги',
      Screen.foodProfile: 'Еда · профиль',
      Screen.foodHome: 'Еда · главный экран',
      Screen.foodSchedule: 'Еда · расписание',
      Screen.foodDistricts: 'Еда · выбор района',
      Screen.otherApp: 'другое приложение',
      Screen.unknown: 'экран не распознан',
    }[s]!;

/// Список районов с экрана «Районы» (Расписание → Добавить слот).
/// Подписи вида «Таганская» или «Таганская⏎Много заказов»; служебные строки отбрасываются.
List<String> parseDistricts(List<SnapNode> nodes) {
  final out = <String>[];
  final skip = RegExp(r'^(Районы|Поиск.*|Много заказов|Назад)$', caseSensitive: false);
  for (final n in nodes) {
    final first = n.label.split('\n').first.trim();
    if (first.isEmpty || skip.hasMatch(first) || first.length > 60) continue;
    if (RegExp(r'\d').hasMatch(first) || first.contains('₽')) continue;
    if (!RegExp(r'^[А-ЯЁA-Z]').hasMatch(first)) continue;
    if (!out.contains(first)) out.add(first);
  }
  return out;
}
