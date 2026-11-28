import 'device.dart';
import 'guard.dart';
import 'parsers.dart';
import 'screens.dart';

class CrawlStopped implements Exception {
  final String reason;
  CrawlStopped(this.reason);
  @override
  String toString() => reason;
}

/// Низкоуровневые операции обхода (ТЗ раздел 4): все нажатия идут через сторож.
class Crawler {
  final Device device;
  final void Function(String) log;
  /// Названия парка: в диалоге Еды и в диалоге Доставки они разные.
  final String parkFood;
  final String parkDelivery;
  bool stopRequested = false;
  /// Пауза после нажатия (анимации в приложении долгие).
  int settleMs = 1200;
  /// Пауза после переключения сервиса/парка.
  int slowMs = 4000;
  /// Внешняя остановка (кнопка в уведомлении), опрашивается между шагами.
  Future<bool> Function()? stopProbe;
  /// Журнал фактических нажатий (для приёмки раздела 10.2).
  final List<String> clicks = [];

  Crawler(this.device, this.log, {this.parkFood = 'Дарк Парк', this.parkDelivery = 'DARK PARK 🔥'});

  void _check() {
    if (stopRequested) throw CrawlStopped('Остановлено пользователем');
  }

  Future<List<SnapNode>> observe() async {
    if (stopProbe != null && await stopProbe!()) stopRequested = true;
    _check();
    await device.waitQuiet();
    return device.snapshot();
  }

  (double, double) _size(List<SnapNode> nodes) {
    final b = nodes.isEmpty ? const [0, 0, 1080, 2400] : nodes.first.bounds;
    return ((b[2] - b[0]).toDouble(), (b[3] - b[1]).toDouble());
  }

  /// Единственная точка нажатия. Бросает [ClickDenied] и останавливает обход.
  Future<void> tapNode(SnapNode n, {bool parkDialog = false, String? park, bool slow = false, bool gesture = false, List<RegExp> extraAllowed = const []}) async {
    _check();
    guardClick(n.label, parkDialog: parkDialog, parkName: park ?? parkFood, extraAllowed: extraAllowed);
    final b = n.bounds;
    clicks.add(n.label);
    log('Нажатие${gesture ? ' (жест)' : ''}: ${n.label.replaceAll('\n', ' ⏎ ')}');
    await device.tap((b[0] + b[2]) / 2, (b[1] + b[3]) / 2, gesture: gesture);
    await Future<void>.delayed(Duration(milliseconds: slow ? slowMs : settleMs));
  }

  /// «Назад» с паузой на отрисовку.
  Future<void> back() async {
    _check();
    await device.back();
    await Future<void>.delayed(Duration(milliseconds: settleMs));
  }

  /// Ждёт, пока экран станет известным (не unknown и не чужое приложение), до [maxMs].
  Future<bool> waitKnown({int maxMs = 15000}) async {
    final end = DateTime.now().millisecondsSinceEpoch + maxMs;
    while (DateTime.now().millisecondsSinceEpoch < end) {
      final s = classifyScreen(await observe());
      if (s != Screen.unknown && s != Screen.otherApp) return true;
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    return false;
  }

  SnapNode? find(List<SnapNode> nodes, RegExp re) {
    for (final n in nodes) {
      if (re.hasMatch(n.label)) return n;
    }
    return null;
  }

  /// Ожидаем один из экранов; при несовпадении — «Назад» до 2 раз (4.7).
  Future<Screen> expect(Set<Screen> want, {int backs = 2}) async {
    var nodes = await observe();
    var s = classifyScreen(nodes);
    for (var i = 0; i < backs && !want.contains(s); i++) {
      log('Экран $s вместо ожидаемого, «Назад»');
      await back();
      nodes = await observe();
      s = classifyScreen(nodes);
    }
    if (!want.contains(s)) throw CrawlStopped('Неожиданный экран: ${s.name}');
    return s;
  }

  Future<void> swipeUp(List<SnapNode> nodes) async {
    final (w, h) = _size(nodes);
    await device.swipe(w / 2, h * .75, w / 2, h * .35, 400);
  }

  Future<void> swipeDown(List<SnapNode> nodes) async {
    final (w, h) = _size(nodes);
    await device.swipe(w / 2, h * .35, w / 2, h * .75, 400);
  }

  /// Чтение дня (4.3): наверх, затем «снимок → свайп вверх» до стабилизации (макс. 16).
  /// Прокрутка к началу экрана (до появления полосы дней).
  Future<List<SnapNode>> scrollTop() async {
    var nodes = await observe();
    for (var i = 0; i < 6; i++) {
      final sig = nodes.map((n) => n.label).join('|');
      await swipeDown(nodes);
      final next = await observe();
      if (next.map((n) => n.label).join('|') == sig) break;
      nodes = next;
    }
    return nodes;
  }

  Future<DayData> readDay({required bool food}) async {
    var nodes = await scrollTop();
    final snaps = <List<String>>[];
    var prev = '';
    for (var i = 0; i < 16; i++) {
      final labels = nodes.map((n) => n.label).toList();
      final sig = labels.join('|');
      if (sig == prev) break;
      snaps.add(labels);
      prev = sig;
      await swipeUp(nodes);
      nodes = await observe();
    }
    return parseDay(snaps, food: food);
  }

  /// Горизонтальный свайп полосы дней на высоте [y]; right=true — к более старым.
  Future<void> swipeStrip(List<SnapNode> nodes, double y, {bool right = true}) async {
    final (w, _) = _size(nodes);
    if (right) {
      await device.swipe(w * .2, y, w * .8, y, 350);
    } else {
      await device.swipe(w * .8, y, w * .2, y, 350);
    }
  }

  bool visibleRow(List<SnapNode> nodes, SnapNode n) {
    final (_, h) = _size(nodes);
    final cy = (n.bounds[1] + n.bounds[3]) / 2;
    return cy > h * .12 && cy < h * .88;
  }

  /// Ищет узел по подписи: сначала в видимой части, иначе прокрутка к началу и поиск вниз (4.5).
  Future<SnapNode?> findRow(String label) async {
    var nodes = await observe();
    SnapNode? hit() {
      for (final n in nodes) {
        if (n.label == label && visibleRow(nodes, n)) return n;
      }
      return null;
    }
    var n = hit();
    if (n != null) return n;
    for (var i = 0; i < 8; i++) {
      final sig = nodes.map((x) => x.label).join('|');
      await swipeDown(nodes);
      final next = await observe();
      if (next.map((x) => x.label).join('|') == sig) break;
      nodes = next;
    }
    for (var i = 0; i < 16; i++) {
      n = hit();
      if (n != null) return n;
      final sig = nodes.map((x) => x.label).join('|');
      await swipeUp(nodes);
      final next = await observe();
      if (next.map((x) => x.label).join('|') == sig) break;
      nodes = next;
    }
    return null;
  }

  /// Два снимка одного экрана: до и после прокрутки вверх (детали заказа).
  Future<List<String>> readTwoScreens() async {
    final a = await observe();
    await swipeUp(a);
    final b = await observe();
    return [...a.map((n) => n.label), ...b.map((n) => n.label)];
  }
}
