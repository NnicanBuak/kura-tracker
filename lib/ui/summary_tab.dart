import 'package:flutter/material.dart';
import '../app_state.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../core/summary.dart';

class SummaryTab extends StatefulWidget {
  final AppState s;
  const SummaryTab(this.s, {super.key});
  @override
  State<SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<SummaryTab> {
  int period = 7; // 7 | 30
  List<DayShift> shifts = [];

  @override
  void initState() {
    super.initState();
    widget.s.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.s.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final to = DateTime(now.year, now.month, now.day);
    final r = await buildShifts(widget.s.store, to.subtract(Duration(days: period - 1)), to);
    if (mounted) setState(() => shifts = r);
  }

  String _h(double? v) => v == null ? '—' : v.toStringAsFixed(1).replaceAll('.', ',');
  String _m(int? v) => v == null ? '—' : formatMoney(v);

  @override
  Widget build(BuildContext context) {
    final food = shifts.where((x) => x.service == 'food');
    final del = shifts.where((x) => x.service == 'delivery');
    final th = widget.s.thresholdKop;
    final rows = [summarize('Еда', food, th), summarize('Доставка', del, th), summarize('Всего', shifts, th)];
    final byDay = <String, int>{};
    for (final x in shifts) {
      byDay[iso(x.date)] = (byDay[iso(x.date)] ?? 0) + x.onHand;
    }
    final keys = byDay.keys.toList()..sort();
    final maxV = byDay.values.fold<int>(1, (a, b) => b > a ? b : a);
    return ListView(padding: const EdgeInsets.all(12), children: [
      SegmentedButton<int>(
        segments: const [ButtonSegment(value: 7, label: Text('Неделя')), ButtonSegment(value: 30, label: Text('Месяц'))],
        selected: {period},
        onSelectionChanged: (v) { period = v.first; _load(); },
      ),
      const SizedBox(height: 8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(columns: const [
          DataColumn(label: Text('')), DataColumn(label: Text('На руки')), DataColumn(label: Text('Часы')), DataColumn(label: Text('Заказы')),
          DataColumn(label: Text('₽/час')), DataColumn(label: Text('₽/заказ')), DataColumn(label: Text('Заказов/ч')), DataColumn(label: Text('Смен ≥ порога')),
        ], rows: [
          for (final r in rows)
            DataRow(cells: [
              DataCell(Text(r.label)), DataCell(Text(_m(r.onHand))), DataCell(Text(_h(r.hours))), DataCell(Text('${r.orders}')),
              DataCell(Text(_m(r.perHour))), DataCell(Text(_m(r.perOrder))), DataCell(Text(_h(r.ordersPerHour))), DataCell(Text('${r.shiftsOver}')),
            ])
        ]),
      ),
      const SizedBox(height: 12),
      Text('На руки по дням', style: Theme.of(context).textTheme.titleSmall),
      SizedBox(
        height: 120,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final k in keys)
            Expanded(
              child: Tooltip(
                message: '${k.substring(8)}.${k.substring(5, 7)}: ${formatMoney(byDay[k]!)}',
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  height: 4 + 110 * (byDay[k]! < 0 ? 0 : byDay[k]!) / maxV,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
        ]),
      ),
      const Divider(),
      if (shifts.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Данных нет. Запустите сбор на вкладке «Сбор».')),
      for (final x in shifts)
        ListTile(
          dense: true,
          leading: Text(x.status == 'ok' ? '✓' : '!', style: TextStyle(fontSize: 20, color: x.status == 'ok' ? Colors.green : Colors.orange)),
          title: Text('${ruDate(x.date)} · ${x.service == 'food' ? 'Еда' : 'Доставка'}'),
          subtitle: Text('${formatMoney(x.onHand)} · ${_h(x.hours)} ч · ${x.orders} зак. · ${_m(x.shift.perHour)}/ч'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DayScreen(widget.s, x))).then((_) => _load()),
        ),
    ]);
  }
}

class DayScreen extends StatefulWidget {
  final AppState s;
  final DayShift d;
  const DayScreen(this.s, this.d, {super.key});
  @override
  State<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends State<DayScreen> {
  late final TextEditingController pause = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.s.store.getKv('pause|${widget.d.service}|${iso(widget.d.date)}').then((v) => pause.text = v ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final plates = (d.day['plates'] as Map? ?? {}).cast<String, dynamic>();
    final checks = (d.day['checks'] as List? ?? []).cast<Map>();
    final rows = (d.day['rows'] as List? ?? []).cast<Map>();
    return Scaffold(
      appBar: AppBar(title: Text('${ruDate(d.date)} · ${d.service == 'food' ? 'Еда' : 'Доставка'}')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text('Итог: ${d.day['total'] == null ? '—' : formatMoney(d.day['total'] as int)}', style: Theme.of(context).textTheme.titleLarge),
        for (final e in plates.entries) Text('${e.key}: ${formatMoney(e.value as int)}'),
        const Divider(),
        for (final c in checks) Text('${c['ok'] == true ? '✓' : '!'} ${c['name']}${c['ok'] == true ? '' : ' (${formatMoney(c['diff'] as int)})'}'),
        const Divider(),
        TextField(
          controller: pause,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Пауза, ч'),
          onSubmitted: (v) => widget.s.store.setKv('pause|${d.service}|${iso(d.date)}', v.replaceAll(',', '.')),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: widget.s.running
              ? null
              : () {
                  widget.s.startCollect(onlyService: d.service, onlyDate: d.date);
                  Navigator.of(context).pop();
                },
          child: const Text('Перечитать день'),
        ),
        const Divider(),
        for (final r in rows) Text('${r['time']}  ${r['title']}  ${formatMoney(r['amount'] as int)}${r['cat'] == null ? '' : '  [${r['cat']}]'}'),
      ]),
    );
  }
}
