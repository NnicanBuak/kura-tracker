import 'package:flutter/material.dart';
import '../app_state.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../core/program.dart';

class ProgramTab extends StatefulWidget {
  final AppState s;
  const ProgramTab(this.s, {super.key});
  @override
  State<ProgramTab> createState() => _ProgramTabState();
}

class _ProgramTabState extends State<ProgramTab> {
  ProgramReport? r;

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
    final x = await buildProgram(widget.s.store);
    if (mounted) setState(() => r = x);
  }

  String _n(double? v) => v == null ? '—' : v.toStringAsFixed(2).replaceAll('.', ',');

  Future<void> _editParams() async {
    final p = r!.p;
    final ctl = {
      'Старт (ГГГГ-ММ-ДД)': TextEditingController(text: iso(p.start)),
      'Цель, ₽': TextEditingController(text: '${p.goalKop ~/ 100}'),
      'Периодов': TextEditingController(text: '${p.periods}'),
      'Дней в периоде': TextEditingController(text: '${p.periodDays}'),
      'Порог 1, заказов/ч': TextEditingController(text: '${p.thr1}'),
      'Порог 2, заказов/ч': TextEditingController(text: '${p.thr2}'),
      'Ставка, ₽/ч': TextEditingController(text: '${p.rateKop ~/ 100}'),
      'Бонус, %': TextEditingController(text: '${p.bonusPct}'),
      'Минимум часов': TextEditingController(text: '${p.minHours}'),
      'Минимум «прошек»': TextEditingController(text: '${p.minPro}'),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Параметры программы'),
        content: SingleChildScrollView(child: Column(children: [for (final e in ctl.entries) TextField(controller: e.value, decoration: InputDecoration(labelText: e.key))])),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Сохранить'))],
      ),
    );
    if (ok != true) return;
    String t(String k) => ctl[k]!.text.trim().replaceAll(',', '.');
    p.start = DateTime.tryParse(t('Старт (ГГГГ-ММ-ДД)')) ?? p.start;
    p.goalKop = (int.tryParse(t('Цель, ₽')) ?? p.goalKop ~/ 100) * 100;
    p.periods = int.tryParse(t('Периодов')) ?? p.periods;
    p.periodDays = int.tryParse(t('Дней в периоде')) ?? p.periodDays;
    p.thr1 = double.tryParse(t('Порог 1, заказов/ч')) ?? p.thr1;
    p.thr2 = double.tryParse(t('Порог 2, заказов/ч')) ?? p.thr2;
    p.rateKop = (int.tryParse(t('Ставка, ₽/ч')) ?? p.rateKop ~/ 100) * 100;
    p.bonusPct = int.tryParse(t('Бонус, %')) ?? p.bonusPct;
    p.minHours = double.tryParse(t('Минимум часов')) ?? p.minHours;
    p.minPro = int.tryParse(t('Минимум «прошек»')) ?? p.minPro;
    await p.save(widget.s.store);
    await _load();
  }

  Future<void> _editPro(PeriodStat x) async {
    final c = TextEditingController(text: '${x.pro}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('«Прошки», период ${x.index}'),
        content: TextField(controller: c, keyboardType: TextInputType.number),
        actions: [TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('OK'))],
      ),
    );
    if (ok == true) {
      await widget.s.store.setKv('pro|${x.index - 1}', '${int.tryParse(c.text) ?? 0}');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = this.r;
    if (r == null) return const Center(child: CircularProgressIndicator());
    PeriodStat? cur;
    for (final x in r.periods) {
      if (x.current) cur = x;
    }
    return ListView(padding: const EdgeInsets.all(12), children: [
      Text('Цель: ${formatMoney(r.earnedKop)} из ${formatMoney(r.p.goalKop)}', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 4),
      LinearProgressIndicator(value: r.goalProgress.clamp(0, 1).toDouble()),
      Text('${(r.goalProgress * 100).toStringAsFixed(1).replaceAll('.', ',')}% с ${ruDate(r.p.start)}'),
      const SizedBox(height: 8),
      if (cur != null)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Текущий период ${cur.index}: ${ruDate(cur.from)}–${ruDate(cur.to)}', style: Theme.of(context).textTheme.titleSmall),
              Text('Осталось дней: ${cur.daysLeft}'),
              Text('Часы: ${_n(cur.hours)} из ${_n(cur.p.minHours)}  (не хватает ${_n(cur.hoursMissing)})'),
              Text('Заказов/час: ${_n(cur.ordersPerHour)}'),
              Text('До порога 1 (${_n(cur.p.thr1)}): ещё ${cur.ordersMissing(cur.p.thr1)} заказов'),
              Text('До порога 2 (${_n(cur.p.thr2)}): ещё ${cur.ordersMissing(cur.p.thr2)} заказов'),
              Text('«Прошки»: ${cur.pro} из ${cur.p.minPro}'),
              Text('Сейчас: ${cur.formulaStatus}. Гарантия ${formatMoney(cur.guaranteeKop)} + бонус ${formatMoney(cur.bonusKop)} − уже получено ${formatMoney(cur.receivedKop)} = доплата ${formatMoney(cur.payoutKop)}'),
            ]),
          ),
        ),
      Row(children: [
        Text('Периоды (только Еда)', style: Theme.of(context).textTheme.titleSmall),
        const Spacer(),
        TextButton(onPressed: _editParams, child: const Text('Параметры')),
      ]),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(columns: const [
          DataColumn(label: Text('№')), DataColumn(label: Text('Даты')), DataColumn(label: Text('Часы')), DataColumn(label: Text('Заказы')),
          DataColumn(label: Text('Зак./ч')), DataColumn(label: Text('Прошки')), DataColumn(label: Text('Гарантия')),
          DataColumn(label: Text('Бонус')), DataColumn(label: Text('Доплата')), DataColumn(label: Text('Статус')),
        ], rows: [
          for (final x in r.periods)
            DataRow(cells: [
              DataCell(Text('${x.index}')),
              DataCell(Text('${ruDate(x.from)}–${ruDate(x.to)}')),
              DataCell(Text(_n(x.hours))),
              DataCell(Text('${x.orders}')),
              DataCell(Text(_n(x.ordersPerHour))),
              DataCell(Text('${x.pro}'), onTap: () => _editPro(x)),
              DataCell(Text(formatMoney(x.guaranteeKop))),
              DataCell(Text(formatMoney(x.bonusKop))),
              DataCell(Text(formatMoney(x.payoutKop))),
              DataCell(Text(x.status)),
            ])
        ]),
      ),
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text('Доплата = max(0, гарантия + бонус − заказы × 100 ₽). Нажмите на «Прошки», чтобы ввести значение.', style: TextStyle(fontSize: 12)),
      ),
    ]);
  }
}
