import 'crawler.dart';
import 'dates.dart';
import 'parsers.dart';
import 'reconciler.dart' as rec;
import 'screens.dart';
import '../data/store.dart';
import 'guard.dart';
import 'money.dart';

class CollectOptions {
  final Set<String> services; // food, delivery
  final int daysBack;
  final bool force;
  final bool switchService;
  final List<DateTime>? dates; // явный список дат (перечитать день)
  const CollectOptions({required this.services, this.daysBack = 7, this.force = false, this.switchService = true, this.dates});
}

class CollectSummary {
  int days = 0, orders = 0, mismatches = 0;
  String? stoppedBecause;
  @override
  String toString() => 'Дней $days, заказов $orders, расхождений $mismatches';
}

/// Полный обход: Деньги → Сегодня → день → строки → детали (ТЗ раздел 4).
class Collector {
  final Crawler c;
  final Store store;
  final void Function(String) log;
  final void Function(String)? onProgress;
  final DateTime Function() now;
  Collector(this.c, this.store, this.log, {this.onProgress, DateTime Function()? now}) : now = now ?? DateTime.now;

  static final _bottom = RegExp(r'^(Деньги|Главная|Профиль)$');

  Future<CollectSummary> run(CollectOptions o) async {
    final sum = CollectSummary();
    try {
      final first = classifyScreen(await c.observe());
      if (first == Screen.unknown || first == Screen.otherApp) {
        throw CrawlStopped('Яндекс Про не открыт или неизвестный экран (возможно, идёт заказ). Откройте раздел «Деньги» и повторите.');
      }
      for (final svc in ['delivery', 'food']) {
        if (!o.services.contains(svc)) continue;
        await _service(svc, o, sum);
      }
    } on CrawlStopped catch (e) {
      sum.stoppedBecause = e.reason;
      log('СТОП: ${e.reason}');
    } catch (e) {
      sum.stoppedBecause = '$e';
      log('СТОП: $e');
    }
    return sum;
  }

  bool _isSvc(Screen s, String svc) => svc == 'food' ? isFoodScreen(s) : isDeliveryScreen(s);

  Future<void> _service(String svc, CollectOptions o, CollectSummary sum) async {
    await _toIncomeDay(svc, o);
    final today = now();
    final dates = o.dates ?? [for (var i = 0; i < o.daysBack; i++) DateTime(today.year, today.month, today.day - i)];
    for (final d in dates) {
      final isTodayD = d == DateTime(today.year, today.month, today.day);
      if (!o.force && !isTodayD) {
        final ex = await store.get('day', '$svc|${iso(d)}');
        if (ex != null && ex.data['status'] == 'ok') {
          log('${ruDate(d)}: уже собран, пропуск');
          continue;
        }
      }
      onProgress?.call('${svc == 'food' ? 'Еда' : 'Доставка'}: ${ruDate(d)}');
      var ok = false;
      for (var attempt = 0; attempt < 2 && !ok; attempt++) {
        try {
          await _selectDay(svc, d);
          await _readDay(svc, d, o, sum, isToday: d == DateTime(today.year, today.month, today.day));
          ok = true;
        } on CrawlStopped {
          rethrow;
        } catch (e) {
          log('Ошибка дня ${iso(d)} (попытка ${attempt + 1}): $e');
          await _toIncomeDay(svc, o);
        }
      }
      if (!ok) throw CrawlStopped('Не удалось прочитать день ${ruDate(d)}');
      sum.days++;
    }
  }

  // ---- навигация ----

  SnapNode? _bottomTab(List<SnapNode> nodes, String name) {
    for (final n in nodes) {
      if (n.label == name && n.bounds[1] > 0 && n.bounds[1] > _h(nodes) * .9 - 1) return n;
    }
    return null;
  }

  int _h(List<SnapNode> nodes) => nodes.isEmpty ? 2400 : nodes.first.bounds[3];

  Future<void> _toIncomeDay(String svc, CollectOptions o) async {
    final want = svc == 'food' ? Screen.foodIncomeDay : Screen.deliveryIncomeDay;
    var prevSig = '';
    var stuck = 0; // сколько раз подряд экран не изменился после нажатия
    for (var step = 0; step < 24; step++) {
      var nodes = await c.observe();
      var s = classifyScreen(nodes);
      if (s == Screen.unknown || s == Screen.otherApp) {
        // идёт загрузка (смена сервиса, анимации) — ждём, а не жмём «Назад»
        log('Экран ещё грузится, жду…');
        if (await c.waitKnown()) {
          nodes = await c.observe();
          s = classifyScreen(nodes);
        }
      }
      final sig = '${s.name}|${nodes.length}|${nodes.map((n) => n.label).take(12).join('|')}';
      stuck = sig == prevSig ? stuck + 1 : 0;
      prevSig = sig;
      final gesture = stuck >= 1; // первое нажатие не сработало -> пробуем жестом
      log('Экран: ${s.name}${stuck > 0 ? ' (без изменений: $stuck)' : ''}');
      if (stuck >= 5) {
        log('Экран не меняется, «Назад»');
        await c.back();
        stuck = 0;
        continue;
      }
      if (s == want) {
        if (svc == 'delivery') {
          final day = c.find(nodes, RegExp(r'^День$'));
          if (day != null) await c.tapNode(day);
        }
        return;
      }
      if (s == Screen.dialogPartnership || s == Screen.dialogCooperation) {
        // диалог выбора партнёрства = Еда, диалог выбора сотрудничества = Доставка
        final name = s == Screen.dialogPartnership ? c.parkFood : c.parkDelivery;
        SnapNode? park;
        for (final n in nodes) {
          if (isPark(n.label, name)) { park = n; break; }
        }
        if (park == null) {
          if (stuck < 3) { await Future<void>.delayed(const Duration(seconds: 2)); continue; }
          throw CrawlStopped('В диалоге парка нет «$name»');
        }
        await c.tapNode(park, parkDialog: true, park: name, slow: true, gesture: gesture);
        await c.waitKnown();
        continue;
      }
      if (s == Screen.services) {
        if (!o.switchService) throw CrawlStopped('Нужно переключить сервис, а автопереключение выключено');
        final t = c.find(nodes, RegExp(svc == 'food' ? r'^Еда(\n|$)' : r'^Доставка(\n|$)'));
        if (t == null) throw CrawlStopped('В «Моих сервисах» нет нужного сервиса');
        await c.tapNode(t, slow: true, gesture: gesture);
        continue;
      }
      final here = _isSvc(s, svc);
      if (!here && s != Screen.unknown && s != Screen.otherApp) {
        // другой сервис -> Профиль -> Мои сервисы
        final prof = c.find(nodes, RegExp(r'^Мои сервисы$', caseSensitive: false));
        if (prof != null) { await c.tapNode(prof, slow: true, gesture: gesture); continue; }
        final tab = _bottomTab(nodes, 'Профиль');
        if (tab != null) { await c.tapNode(tab, gesture: gesture); continue; }
      }
      if (here) {
        if (s == Screen.deliveryMoney || s == Screen.foodMoney) {
          final t = c.find(nodes, RegExp(r'^Сегодня'));
          if (t != null) { await c.tapNode(t, gesture: gesture); continue; }
        }
        if (svc == 'delivery') {
          final tab = _bottomTab(nodes, 'Деньги');
          if (tab != null) { await c.tapNode(tab, gesture: gesture); continue; }
        } else {
          if (s == Screen.foodProfile) {
            final tab = _bottomTab(nodes, 'Главная');
            if (tab != null) { await c.tapNode(tab, gesture: gesture); continue; }
          }
          if (s == Screen.foodHome) {
            final t = c.find(nodes, RegExp(r'^Часы\n'));
            if (t != null) { await c.tapNode(t, gesture: gesture); continue; }
          }
        }
      }
      if (step >= 20) break;
      await c.back();
    }
    throw CrawlStopped('Не удалось открыть экран дохода (${svc == 'food' ? 'Еда' : 'Доставка'})');
  }

  Future<void> _selectDay(String svc, DateTime d) async {
    final want = svc == 'food' ? Screen.foodIncomeDay : Screen.deliveryIncomeDay;
    final n0 = now();
    for (var i = 0; i < 10; i++) {
      final nodes = await c.observe();
      if (classifyScreen(nodes) != want) await c.expect({want});
      // уже выбран нужный день?
      final hdr = nodes.where((n) => RegExp('^\\d{1,2} (${monthsGen.join('|')})\$').hasMatch(n.label)).toList();
      if (hdr.isNotEmpty && parseRuDay(hdr.first.label, n0) == d && i == 0) return;
      SnapNode? cell;
      SnapNode? any;
      for (final n in nodes) {
        final cd = parseStripDate(n.label, n0);
        if (cd == null) continue;
        any = n;
        if (cd == d) cell = n;
      }
      if (cell != null) {
        await c.tapNode(cell);
        final after = await c.observe();
        final h = after.where((n) => RegExp('^\\d{1,2} (${monthsGen.join('|')})\$').hasMatch(n.label));
        if (h.isNotEmpty && parseRuDay(h.first.label, n0) != d) throw 'Заголовок дня не совпал: ${h.first.label}';
        return;
      }
      if (any == null) throw 'Полоса дней не найдена';
      final y = (any.bounds[1] + any.bounds[3]) / 2;
      await c.swipeStrip(nodes, y);
    }
    throw 'День ${ruDate(d)} не найден в полосе';
  }

  // ---- чтение дня ----

  int? _dayTotal(List<String> labels) {
    for (final l in labels) {
      if (l.contains('\n')) continue;
      final v = parseMoney(l);
      if (v != null) return v;
    }
    return null;
  }

  Future<void> _readDay(String svc, DateTime d, CollectOptions o, CollectSummary sum, {required bool isToday}) async {
    final food = svc == 'food';
    // итог и плашки берём с первого снимка (до прокрутки)
    final firstLabels = (await c.observe()).map((n) => n.label).toList();
    final total = _dayTotal(firstLabels);
    final day = await c.readDay(food: food);
    final checks = <rec.Check>[];
    if (total != null && day.plates.isNotEmpty) {
      checks.add(food ? rec.dayFood(total, day.plates) : rec.dayDelivery(total, day.plates));
    }
    if (food) {
      checks.add(rec.slotsFood(day.rows, day.plates));
      checks.add(rec.taxFood(day.rows, day.plates));
    }
    final data = {
      'total': total,
      'plates': day.plates,
      'rows': [for (final r in day.rows) {'type': r.type, 'time': r.time, 'title': r.title, 'amount': r.amount, 'cat': r.category}],
      'readAt': now().toIso8601String(),
    };

    var complete = true;
    for (final row in day.rows.where((r) => r.category == null)) {
      final key = food ? '$svc|${iso(d)}|${row.time}|${row.amount}' : '$svc|${iso(d)}|${row.time}';
      if (food && row.type == 'slot') {
        if (!o.force && !isToday && await store.has('slot', key)) continue;
        try {
          final res = await _readSlot(d, row, key, sum);
          checks.addAll(res);
        } on CrawlStopped {
          rethrow;
        } catch (e) {
          log('Слот ${row.time}: $e');
          complete = false;
          await _toIncomeDay(svc, o);
          await _selectDay(svc, d);
        }
      } else if (!food && row.type == 'order') {
        if (!o.force && !isToday && await store.has('trip', key)) continue;
        try {
          checks.addAll(await _readTrip(d, row, key, sum));
        } on CrawlStopped {
          rethrow;
        } catch (e) {
          log('Поездка ${row.time}: $e');
          complete = false;
          await _toIncomeDay(svc, o);
          await _selectDay(svc, d);
        }
      }
    }
    final bad = checks.where((x) => !x.ok).toList();
    data['status'] = !complete ? 'incomplete' : bad.isEmpty ? 'ok' : 'mismatch';
    data['checks'] = [for (final x in checks) {'name': x.name, 'ok': x.ok, 'diff': x.diff}];
    if (data['status'] == 'mismatch') sum.mismatches++;
    await store.upsert('day', '$svc|${iso(d)}', svc, iso(d), data);
    log('${ruDate(d)}: строк ${day.rows.length}, ${data['status']}');
  }

  Future<List<rec.Check>> _readTrip(DateTime d, DayRow row, String key, CollectSummary sum) async {
    final target = await _findByPrefix('${row.time}\n${row.title}') ?? await c.findRow(_rowLabelGuess(row));
    if (target == null) throw 'строка не найдена';
    await c.tapNode(target);
    await c.expect({Screen.deliveryTrip}, backs: 0);
    final labels = await c.readTwoScreens();
    final t = parseTrip(labels);
    final checks = rec.trip(t, dayRowAmount: row.amount);
    await store.upsert('trip', key, 'delivery', iso(d), {
      'time': row.time, 'number': t.number, 'from': t.from, 'to': t.to, 'orderSum': t.orderSum, 'price': t.price,
      'extras': t.extras, 'fees': t.fees, 'tax': t.tax, 'total': t.total, 'distance': t.distance,
      'durationSec': t.durationSec, 'tariff': t.tariff, 'payment': t.payment, 'amount': row.amount,
    });
    sum.orders++;
    await c.back();
    await c.expect({Screen.deliveryIncomeDay});
    return checks;
  }

  Future<SnapNode?> _findByPrefix(String prefix) async {
    final nodes = await c.observe();
    for (final n in nodes) {
      if (n.label.startsWith(prefix) && c.visibleRow(nodes, n)) return n;
    }
    return null;
  }

  Future<List<rec.Check>> _readSlot(DateTime d, DayRow row, String key, CollectSummary sum) async {
    final node = await _findByPrefix('${row.time}\n${row.title}') ?? await c.findRow(_rowLabelGuess(row));
    if (node == null) throw 'строка слота не найдена';
    await c.tapNode(node);
    await c.expect({Screen.foodSlot}, backs: 0);
    var nodes = await c.observe();
    final head = nodes.map((n) => n.label).join('\n');
    final cnt = RegExp(r'(\d+) заказ').firstMatch(head);
    final headerCount = cnt == null ? null : int.parse(cnt.group(1)!);
    var rows = _slotOrderRows(nodes);
    if (rows.isEmpty && headerCount != null && headerCount > 0) {
      final t = c.find(nodes, RegExp(r'^Заказы\n'));
      if (t != null) await c.tapNode(t);
    }
    // прочитать список с прокруткой
    final seen = <String, SnapNode>{};
    var prev = '';
    for (var i = 0; i < 16; i++) {
      nodes = await c.observe();
      final sig = nodes.map((n) => n.label).join('|');
      if (sig == prev) break;
      prev = sig;
      for (final r in _slotOrderRows(nodes)) {
        seen.putIfAbsent(r.label, () => r);
      }
      await c.swipeUp(nodes);
    }
    final slotId = RegExp(r'^Слот:.*\n(\d+)', dotAll: true).firstMatch(head)?.group(1);
    final detail = <String, String>{};
    for (final n in nodes) {
      detail.addAll(kv(n.label, known: const {'Расстояние', 'Статус', 'Начало', 'Завершение', 'Итого', 'Тип'}));
    }
    final amounts = <int>[];
    for (final label in seen.keys) {
      final parts = label.split('\n');
      final hhmm = parts.first;
      final tgt = await c.findRow(label);
      if (tgt == null) { log('Заказ $hhmm не найден'); continue; }
      await c.tapNode(tgt);
      await c.expect({Screen.foodOrder}, backs: 0);
      final labels = await c.readTwoScreens();
      final fo = parseFoodOrder(labels);
      final okey = '$key|$hhmm';
      await store.upsert('order', okey, 'food', iso(d), {
        'time': hhmm, 'slot': key, 'number': fo.number, 'from': fo.from, 'to': fo.to, 'payment': fo.payment, 'cost': fo.cost,
        'waiting': fo.waiting, 'surcharge': fo.surcharge, 'pct': fo.surchargePct, 'km': fo.km, 'kg': fo.kg, 'start': fo.start, 'end': fo.end,
      });
      if (fo.payment != null) amounts.add(fo.payment!);
      sum.orders++;
      await c.back();
      await c.expect({Screen.foodSlot});
    }
    await store.upsert('slot', key, 'food', iso(d), {
      'id': slotId, 'time': row.time, 'amount': row.amount, 'orders': amounts.length, 'header': headerCount, 'detail': detail,
    });
    await c.back();
    await c.expect({Screen.foodIncomeDay});
    return [
      if (amounts.isNotEmpty) ...rec.slot(row.amount, amounts, headerCount),
    ];
  }

  String _rowLabelGuess(DayRow r) => '${r.time}\n${r.title}\n${formatMoneyRaw(r.amount)}';

  List<SnapNode> _slotOrderRows(List<SnapNode> nodes) =>
      nodes.where((n) => RegExp(r'^\d{2}:\d{2}\n').hasMatch(n.label)).toList();
}

/// Сумма так, как её пишет Яндекс Про в подписях строк (для поиска): «222,91 ₽».
String formatMoneyRaw(int kop) {
  final neg = kop < 0;
  final a = kop.abs();
  final whole = (a ~/ 100).toString();
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(' ');
    buf.write(whole[i]);
  }
  final f = a % 100;
  return '${neg ? '-' : ''}$buf${f == 0 ? '' : ',${f.toString().padLeft(2, '0')}'} ₽';
}
