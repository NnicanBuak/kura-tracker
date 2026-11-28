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
        title: const Text('Параметры по умолчанию'),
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

  String _modeText(PeriodStat x) =>
      x.t.mode == PayMode.auto ? '${payModeRu[x.mode]} (авто${x.detected == null ? ', нет заказов' : ''})' : payModeRu[x.mode]!;

  /// Условия периода: режим и все параметры стабильного дохода — свои для каждого периода.
  Future<void> _editPeriod(PeriodStat x) async {
    final t = x.t;
    var mode = t.mode;
    final ctl = {
      'Ставка за час слота, ₽': TextEditingController(text: '${t.rateKop ~/ 100}'),
      'Сразу за заказ, ₽': TextEditingController(text: '${t.perOrderKop ~/ 100}'),
      'Заказов/ч для доплаты до ставки': TextEditingController(text: _n(t.thr1)),
      'Заказов/ч для бонуса': TextEditingController(text: _n(t.thr2)),
      'Бонус, %': TextEditingController(text: '${t.bonusPct}'),
      'Минимум часов за период': TextEditingController(text: _n(t.minHours)),
      'Минимум «прошек»': TextEditingController(text: '${t.minPro}'),
      '«Прошки» в этом периоде': TextEditingController(text: '${x.pro}'),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Период ${x.index}: ${ruDate(x.from)}–${ruDate(x.to)}'),
          content: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Режим оплаты Еды'),
              SegmentedButton<PayMode>(
                segments: [for (final m in PayMode.values) ButtonSegment(value: m, label: Text(payModeRu[m]!))],
                selected: {mode},
                onSelectionChanged: (v) => set(() => mode = v.first),
              ),
              Text(
                x.detected == null
                    ? 'Авто: заказы слотов ещё не собраны — пока считается стабильным.'
                    : 'Авто: по заказам похоже на «${payModeRu[x.detected]}» (в строках заказов слота: «коэф» — стабильный, «доплата» — динамический).',
                style: const TextStyle(fontSize: 12),
              ),
              for (final e in ctl.entries)
                TextField(controller: e.value, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: e.key)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Сохранить')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    String v(String k) => ctl[k]!.text.trim().replaceAll(',', '.');
    t.mode = mode;
    t.rateKop = ((double.tryParse(v('Ставка за час слота, ₽')) ?? t.rateKop / 100) * 100).round();
    t.perOrderKop = ((double.tryParse(v('Сразу за заказ, ₽')) ?? t.perOrderKop / 100) * 100).round();
    t.thr1 = double.tryParse(v('Заказов/ч для доплаты до ставки')) ?? t.thr1;
    t.thr2 = double.tryParse(v('Заказов/ч для бонуса')) ?? t.thr2;
    t.bonusPct = int.tryParse(v('Бонус, %')) ?? t.bonusPct;
    t.minHours = double.tryParse(v('Минимум часов за период')) ?? t.minHours;
    t.minPro = int.tryParse(v('Минимум «прошек»')) ?? t.minPro;
    await t.save(widget.s.store, x.index - 1);
    await widget.s.store.setKv('pro|${x.index - 1}', '${int.tryParse(v('«Прошки» в этом периоде')) ?? x.pro}');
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
              Text('Режим: ${_modeText(cur)}'),
              Text('Осталось дней: ${cur.daysLeft}'),
              Text('Часы: ${_n(cur.hours)} из ${_n(cur.t.minHours)}  (не хватает ${_n(cur.hoursMissing)})'),
              Text('Заказов/час: ${_n(cur.ordersPerHour)}'),
              Text('До порога 1 (${_n(cur.t.thr1)}): ещё ${cur.ordersMissing(cur.t.thr1)} заказов'),
              Text('До порога 2 (${_n(cur.t.thr2)}): ещё ${cur.ordersMissing(cur.t.thr2)} заказов'),
              Text('«Прошки»: ${cur.pro} из ${cur.t.minPro}'),
              Text('Сейчас: ${cur.formulaStatus}. Гарантия ${formatMoney(cur.guaranteeKop)} + бонус ${formatMoney(cur.bonusKop)} − уже получено ${formatMoney(cur.receivedKop)} = доплата ${formatMoney(cur.payoutKop)}'),
            ]),
          ),
        ),
      Row(children: [
        Text('Периоды (только Еда)', style: Theme.of(context).textTheme.titleSmall),
        const Spacer(),
        TextButton(onPressed: _editParams, child: const Text('По умолчанию')),
      ]),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(columns: const [
          DataColumn(label: Text('№')), DataColumn(label: Text('Даты')), DataColumn(label: Text('Режим')), DataColumn(label: Text('Часы')), DataColumn(label: Text('Заказы')),
          DataColumn(label: Text('Зак./ч')), DataColumn(label: Text('Прошки')), DataColumn(label: Text('Гарантия')),
          DataColumn(label: Text('Бонус')), DataColumn(label: Text('Доплата')), DataColumn(label: Text('Статус')),
        ], rows: [
          for (final x in r.periods)
            DataRow(cells: [
              DataCell(Text('${x.index}')),
              DataCell(Text('${ruDate(x.from)}–${ruDate(x.to)}'), onTap: () => _editPeriod(x)),
              DataCell(Text(_modeText(x)), onTap: () => _editPeriod(x)),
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
        child: Text('Стабильный: сразу 100 ₽ за заказ, в конце периода доплата = max(0, часы × ставка (+ бонус %) − уже полученное). Динамический: платится стоимость заказа, доплат нет. Нажмите на даты или режим периода, чтобы изменить его условия.', style: TextStyle(fontSize: 12)),
      ),
    ]);
  }
}
