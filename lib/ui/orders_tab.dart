import 'package:flutter/material.dart';
import '../app_state.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../core/orders.dart';

class OrdersTab extends StatefulWidget {
  final AppState s;
  const OrdersTab(this.s, {super.key});
  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  String service = 'all';
  int days = 7; // 0 = всё
  String cut = 'list'; // list | hour | weekday | district | place
  List<OrderItem> items = [];
  final Set<String> selected = {};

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
    final from = days == 0 ? null : iso(DateTime(now.year, now.month, now.day - days + 1));
    final r = await loadOrders(widget.s.store, service: service == 'all' ? null : service, from: from);
    if (mounted) setState(() => items = r);
  }

  Future<void> _assign(List<OrderItem> targets) async {
    final ds = await loadDistricts(widget.s.store);
    if (!mounted) return;
    final pick = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Район'), children: [
        for (final d in ds) SimpleDialogOption(onPressed: () => Navigator.pop(c, d), child: Text(d)),
        SimpleDialogOption(onPressed: () => Navigator.pop(c, ''), child: const Text('Без района')),
      ]),
    );
    if (pick == null) return;
    for (final o in targets) {
      await widget.s.store.setKv(o.distKey, pick);
    }
    selected.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final inCut = cut != 'list';
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(spacing: 8, runSpacing: 4, children: [
          DropdownButton<String>(value: service, items: const [
            DropdownMenuItem(value: 'all', child: Text('Все')),
            DropdownMenuItem(value: 'food', child: Text('Еда')),
            DropdownMenuItem(value: 'delivery', child: Text('Доставка')),
          ], onChanged: (v) { service = v!; _load(); }),
          DropdownButton<int>(value: days, items: const [
            DropdownMenuItem(value: 7, child: Text('7 дней')),
            DropdownMenuItem(value: 30, child: Text('30 дней')),
            DropdownMenuItem(value: 0, child: Text('Всё время')),
          ], onChanged: (v) { days = v!; _load(); }),
          DropdownButton<String>(value: cut, items: const [
            DropdownMenuItem(value: 'list', child: Text('Список')),
            DropdownMenuItem(value: 'hour', child: Text('По часам')),
            DropdownMenuItem(value: 'weekday', child: Text('По дням недели')),
            DropdownMenuItem(value: 'district', child: Text('По районам')),
            DropdownMenuItem(value: 'place', child: Text('По заведениям')),
          ], onChanged: (v) { cut = v!; selected.clear(); setState(() {}); }),
        ]),
      ),
      if (selected.isNotEmpty)
        MaterialBanner(
          content: Text('Выбрано: ${selected.length}'),
          actions: [
            TextButton(onPressed: () => _assign(items.where((o) => selected.contains(o.distKey)).toList()), child: const Text('Назначить район')),
            TextButton(onPressed: () => setState(selected.clear), child: const Text('Снять')),
          ],
        ),
      Expanded(
        child: items.isEmpty
            ? const Center(child: Text('Заказов нет'))
            : inCut
                ? ListView(children: [
                    for (final r in cutBy(items, cut))
                      ListTile(
                        dense: true,
                        title: Text(cutLabel(r)),
                        subtitle: Text('${r.orders} зак. · ${r.perOrder == null ? '—' : formatMoney(r.perOrder!)}/зак. · ${r.perKm == null ? '—' : '${formatMoney(r.perKm!)}/км'}'),
                        trailing: Text(formatMoney(r.income)),
                      ),
                  ])
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final o = items[i];
                      final sel = selected.contains(o.distKey);
                      return ListTile(
                        dense: true,
                        selected: sel,
                        title: Text('${ruDate(parseIso(o.date))} ${o.end} · ${o.service == 'food' ? 'Еда' : 'Доставка'}'),
                        subtitle: Text('${o.km == null ? '' : '${o.km} км · '}${o.district ?? 'без района'}${o.place.isEmpty ? '' : ' · ${o.place}'}'),
                        trailing: Text(formatMoney(o.amount)),
                        onTap: () => selected.isNotEmpty ? setState(() => sel ? selected.remove(o.distKey) : selected.add(o.distKey)) : _assign([o]),
                        onLongPress: () => setState(() => selected.add(o.distKey)),
                      );
                    }),
      ),
    ]);
  }
}
