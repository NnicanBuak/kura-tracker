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
  final String parkName;
  bool stopRequested = false;
  /// Журнал фактических нажатий (для приёмки раздела 10.2).
  final List<String> clicks = [];

  Crawler(this.device, this.log, {this.parkName = 'дарк парк'});

  void _check() {
    if (stopRequested) throw CrawlStopped('Остановлено пользователем');
  }

  Future<List<SnapNode>> observe() async {
    _check();
    await device.waitQuiet();
    return device.snapshot();
  }

  (double, double) _size(List<SnapNode> nodes) {
    final b = nodes.isEmpty ? const [0, 0, 1080, 2400] : nodes.first.bounds;
    return ((b[2] - b[0]).toDouble(), (b[3] - b[1]).toDouble());
  }

  /// Единственная точка нажатия. Бросает [ClickDenied] и останавливает обход.
  Future<void> tapNode(SnapNode n, {bool parkDialog = false}) async {
    _check();
    guardClick(n.label, parkDialog: parkDialog, parkName: parkName);
    final b = n.bounds;
    clicks.add(n.label);
    log('Нажатие: ${n.label.replaceAll('\n', ' ⏎ ')}');
    await device.tap((b[0] + b[2]) / 2, (b[1] + b[3]) / 2);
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
      await device.back();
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
  Future<DayData> readDay({required bool food}) async {
    var nodes = await observe();
    for (var i = 0; i < 6; i++) {
      final sig = nodes.map((n) => n.label).join('|');
      await swipeDown(nodes);
      final next = await observe();
      if (next.map((n) => n.label).join('|') == sig) break;
      nodes = next;
    }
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
}
