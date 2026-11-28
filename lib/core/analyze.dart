import 'money.dart';
import 'parsers.dart';
import 'reconciler.dart' as rec;
import 'screens.dart';

/// Рамка поверх узла: зелёная — распознано, красная — сумма, которую разбор не понял.
class Box {
  final List<int> bounds;
  final bool ok;
  final String label;
  Box(this.bounds, this.ok, this.label);
  Map<String, dynamic> toOverlay() =>
      {'l': bounds[0], 't': bounds[1], 'r': bounds[2], 'b': bounds[3], 'color': ok ? '#00C853' : '#FF1744', 'label': label};
}

/// Что приложение распознало на экране (режимы проверки и калибровки, ТЗ 9.2–9.3).
class ScreenAnalysis {
  final Screen screen;
  final List<Box> boxes;
  final List<String> lines;
  final List<rec.Check> checks;
  final int missed; // подписей с «₽», которые разбор не смог отнести ни к чему
  ScreenAnalysis(this.screen, this.boxes, this.lines, this.checks, this.missed);

  Map<String, dynamic> toJson() => {
        'screen': screen.name,
        'lines': lines,
        'boxes': [for (final b in boxes) b.label],
        'checks': [for (final c in checks) c.toString()],
        'missed': missed,
      };
}

/// Экраны, с которых берутся деньги. На остальных (главная, профиль, «Деньги»…)
/// суммы — это задания, акции, баланс: их не выделяем и не считаем.
const dataScreens = {Screen.foodIncomeDay, Screen.deliveryIncomeDay, Screen.foodSlot, Screen.foodOrder, Screen.deliveryTrip};

const _rowTypeRu = {'order': 'Заказ', 'slot': 'Слот', 'other': 'Прочее'};

ScreenAnalysis analyzeScreen(List<SnapNode> nodes) {
  final screen = classifyScreen(nodes);
  final boxes = <Box>[];
  final lines = <String>[];
  var missed = 0;
  final labels = nodes.map((n) => n.label).toList();
  final isDay = screen == Screen.foodIncomeDay || screen == Screen.deliveryIncomeDay;
  final total = isDay ? dayTotal(labels) : null;
  var totalMarked = false;

  final slotModes = <String>[];
  // заказ Еды: суммы бывают отдельными узлами — подписываем их по полю, к которому они относятся
  final orderValueKey = <String, String>{};
  if (screen == Screen.foodOrder) {
    final fo = parseFoodOrder(labels);
    fo.fields.forEach((k, v) => orderValueKey.putIfAbsent(v, () => k));
    if (fo.surcharge != null) orderValueKey.putIfAbsent(formatMoney(fo.surcharge!), () => 'Доплата ${fo.surchargePct}%');
  }
  String? describe(String l) {
    if (screen == Screen.foodSlot) {
      final so = parseSlotOrderRow(l);
      if (so != null && so.amount != null) {
        if (so.mode != null) slotModes.add(so.mode!);
        final mark = so.coef != null ? 'коэф ${so.coef} — стабильный' : so.pct != null ? 'доплата ${so.pct}% — динамический' : '';
        return 'Заказ ${so.time} · ${formatMoney(so.amount!)}${mark.isEmpty ? '' : ' · $mark'}';
      }
      if (l.startsWith('Пропущено время')) {
        final v = parseMoney(l.split('\n').last);
        final none = l.contains('Корректировки нет');
        return 'Пропущено время: ${v == null ? '' : formatMoney(v)}${none ? ' (не вычитается)' : ''}';
      }
      if (l.startsWith('Заказы\n')) return 'Сумма заказов слота: ${l.split('\n').last}';
      final head = RegExp(r'^Слот:\s*(.+?)\n(\d+)').firstMatch(l);
      if (head != null) return 'Слот ${head.group(2)} · ${head.group(1)}';
    }
    if (screen == Screen.foodOrder && isPureMoney(l)) {
      final k = orderValueKey[l.trim()] ?? orderValueKey[formatMoney(parseMoney(l)!)];
      if (k != null) return '$k: ${formatMoney(parseMoney(l)!)}';
    }
    final row = parseDayRow(l);
    if (row != null) {
      return '${_rowTypeRu[row.type]} ${row.time} · ${formatMoney(row.amount)}${row.category != null ? ' · ${row.category}' : ''}';
    }
    final plate = parsePlate(l);
    if (plate != null) return 'Фильтр «${plate.key}»: итог категории ${formatMoney(plate.value)}';
    if (isDay && !totalMarked && isPureMoney(l)) {
      totalMarked = true;
      return 'Итог дня = ${formatMoney(parseMoney(l)!)}';
    }
    final kvs = kv(l, known: const {'Итого', 'Цена', 'Оплата за заказ', 'Стоимость заказа', 'Платное ожидание'});
    if (kvs.isNotEmpty) return kvs.entries.map((e) => '${e.key}: ${e.value}').take(3).join(' · ');
    if (isPureMoney(l)) return 'Сумма ${formatMoney(parseMoney(l)!)} (не используется)';
    return null;
  }

  for (final n in nodes) {
    if (!dataScreens.contains(screen)) break;
    if (!n.label.contains('₽')) continue;
    final d = describe(n.label);
    if (d == null) {
      missed++;
      boxes.add(Box(n.bounds, false, '? не понял: ${n.label.replaceAll('\n', ' | ')}'));
    } else {
      boxes.add(Box(n.bounds, true, d));
    }
  }

  final checks = <rec.Check>[];
  switch (screen) {
    case Screen.deliveryTrip:
      final t = parseTrip(labels);
      lines.add('Поездка ${t.time ?? '—'} · итого ${t.total == null ? '—' : formatMoney(t.total!)}');
      checks.addAll(rec.trip(t));
      break;
    case Screen.foodSlot:
      if (slotModes.isNotEmpty) {
        final st = slotModes.where((m) => m == 'stable').length;
        lines.add('Режим слота: ${st >= slotModes.length - st ? 'стабильный (коэф у заказов)' : 'динамический (доплаты %)'}');
      }
      final amounts = [for (final n in nodes) parseSlotOrderRow(n.label)?.amount].whereType<int>().toList();
      if (amounts.isNotEmpty) lines.add('Заказов на экране: ${amounts.length}, сумма ${formatMoney(amounts.fold(0, (a, b) => a + b))}');
      break;
    case Screen.foodOrder:
      final o = parseFoodOrder(labels);
      String mo(int? v) => v == null ? '—' : formatMoney(v);
      lines.add('Оплата ${mo(o.payment)} = стоимость ${mo(o.cost)} + ожидание ${mo(o.waiting)} + доплата ${o.surchargePct == null ? '—' : '${o.surchargePct}% ${mo(o.surcharge)}'}');
      lines.add('Откуда: ${o.from ?? '—'} · Куда: ${o.to ?? '—'}');
      lines.add('${o.km == null ? '' : '${o.km} км · '}${o.kg == null ? '' : '${o.kg} кг · '}${o.status ?? ''}${o.number == null ? '' : ' · № ${o.number}'}');
      if (o.start != null || o.end != null) lines.add('Время: ${o.start ?? '—'} – ${o.end ?? '—'}');
      if (o.payment != null && o.cost != null) checks.add(rec.foodOrder(o));
      break;
    case Screen.deliveryIncomeDay:
    case Screen.foodIncomeDay:
      final food = screen == Screen.foodIncomeDay;
      final d = parseDay([labels], food: food);
      lines.add('Итог дня: ${total == null ? 'не найден' : formatMoney(total)}');
      lines.add(d.plates.isEmpty
          ? 'Фильтры по категориям: не найдены'
          : 'Фильтры: ${d.plates.entries.map((e) => '${e.key} ${formatMoney(e.value)}').join(', ')}');
      lines.add('Строк на экране: ${d.rows.length}${d.filtered ? ' (включён фильтр)' : ''}');
      if (total != null && d.plates.isNotEmpty) checks.add(food ? rec.dayFood(total, d.plates) : rec.dayDelivery(total, d.plates));
      break;
    default:
      break;
  }
  return ScreenAnalysis(screen, boxes, lines, checks, missed);
}
