import 'money.dart';
import 'parsers.dart';
import 'reconciler.dart' as rec;
import 'screens.dart';

class Box {
  final List<int> bounds;
  final bool ok;
  final String label;
  Box(this.bounds, this.ok, this.label);
  Map<String, dynamic> toOverlay() => {'l': bounds[0], 't': bounds[1], 'r': bounds[2], 'b': bounds[3], 'color': ok ? '#00C853' : '#FF1744', 'label': label};
}

/// Что приложение распознало на экране (режим проверки, ТЗ 9.3).
class ScreenAnalysis {
  final Screen screen;
  final List<Box> boxes;
  final List<String> lines;
  final List<rec.Check> checks;
  final int missed; // сумм с «₽», которые разбор пропустил
  ScreenAnalysis(this.screen, this.boxes, this.lines, this.checks, this.missed);

  Map<String, dynamic> toJson() => {
        'screen': screen.name,
        'lines': lines,
        'checks': [for (final c in checks) c.toString()],
        'missed': missed,
      };
}

ScreenAnalysis analyzeScreen(List<SnapNode> nodes) {
  final screen = classifyScreen(nodes);
  final boxes = <Box>[];
  final lines = <String>[];
  var missed = 0;
  final labels = nodes.map((n) => n.label).toList();
  final plates = parsePlates(labels);

  String? describe(String l) {
    final row = parseDayRow(l);
    if (row != null) return '${row.type} ${row.time} · ${formatMoney(row.amount)}';
    final p = l.split('\n');
    if (p.length == 2 && plates.containsKey(p[0].trim())) return '${p[0].trim()} = ${formatMoney(plates[p[0].trim()]!)}';
    final kvs = kv(l, known: const {'Итого', 'Цена', 'Оплата за заказ', 'Стоимость заказа', 'Платное ожидание'});
    if (kvs.isNotEmpty) return kvs.entries.map((e) => '${e.key}: ${e.value}').take(3).join('; ');
    final m = parseMoney(l);
    if (m != null) return 'сумма ${formatMoney(m)}';
    return null;
  }

  for (final n in nodes) {
    if (!n.label.contains('₽')) continue;
    final d = describe(n.label);
    if (d == null) {
      missed++;
      boxes.add(Box(n.bounds, false, '?'));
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
    case Screen.foodOrder:
      final o = parseFoodOrder(labels);
      lines.add('Заказ Еды ${o.number ?? '—'} · оплата ${o.payment == null ? '—' : formatMoney(o.payment!)}');
      if (o.payment != null && o.cost != null) checks.add(rec.foodOrder(o));
      break;
    case Screen.deliveryIncomeDay:
    case Screen.foodIncomeDay:
      final d = parseDay([labels], food: screen == Screen.foodIncomeDay);
      lines.add('Плашки: ${d.plates.entries.map((e) => '${e.key} ${formatMoney(e.value)}').join(', ')}');
      lines.add('Строк: ${d.rows.length}${d.filtered ? ' (фильтр)' : ''}');
      break;
    default:
      break;
  }
  return ScreenAnalysis(screen, boxes, lines, checks, missed);
}
