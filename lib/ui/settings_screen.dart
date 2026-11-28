import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import '../core/device.dart';
import '../core/export.dart';
import '../core/orders.dart';
import '../core/report.dart';
import '../core/summary.dart';
import '../core/screens.dart';
import '../data/sheets_client.dart';

class SettingsScreen extends StatefulWidget {
  final AppState s;
  const SettingsScreen(this.s, {super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final parkFood = TextEditingController(text: widget.s.parkFood);
  late final parkDelivery = TextEditingController(text: widget.s.parkDelivery);
  late final threshold = TextEditingController(text: (widget.s.thresholdKop / 100).toStringAsFixed(0));
  final url = TextEditingController();
  final districts = TextEditingController();
  List<String> districtList = [];
  String? defaultDistrict;
  bool sendAfter = false;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final st = widget.s.store;
    st.getKv('sheetUrl').then((v) => url.text = v ?? '');
    st.getKv('sendAfter').then((v) => setState(() => sendAfter = v == '1'));
    st.getKv('defaultDistrict').then((v) => setState(() => defaultDistrict = (v == null || v.isEmpty) ? null : v));
    _loadDistricts();
  }

  Future<void> _loadDistricts() async {
    final v = await loadDistricts(widget.s.store);
    if (!mounted) return;
    setState(() {
      districtList = v;
      districts.text = v.join('\n');
    });
  }

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Widget _section(String title, IconData icon, List<Widget> children, {bool open = false, String? subtitle}) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ExpansionTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle, style: const TextStyle(fontSize: 12)),
          initiallyExpanded: open,
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );

  Future<void> _share(String name, String text) async {
    final f = File('${Directory.systemTemp.path}/$name')..writeAsStringSync('\uFEFF$text');
    await Share.shareXFiles([XFile(f.path)]);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        _section('Яндекс Про', Icons.delivery_dining, open: true, subtitle: 'Парки и переключение сервиса', [
          TextField(controller: parkFood, decoration: const InputDecoration(labelText: 'Парк в Еде'), onChanged: (v) { s.parkFood = v.trim(); s.save('parkFood', s.parkFood); }),
          TextField(controller: parkDelivery, decoration: const InputDecoration(labelText: 'Парк в Доставке'), onChanged: (v) { s.parkDelivery = v.trim(); s.save('parkDelivery', s.parkDelivery); }),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Переключать Еду ↔ Доставку самому'),
            value: s.switchService,
            onChanged: (v) { setState(() => s.switchService = v); s.save('switchService', v ? '1' : '0'); },
          ),
        ]),
        _section('Районы', Icons.map_outlined, subtitle: 'Справочник и район по умолчанию', [
          DropdownButtonFormField<String?>(
            value: districtList.contains(defaultDistrict) ? defaultDistrict : null,
            decoration: const InputDecoration(labelText: 'Район по умолчанию для заказов'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('не задан')),
              for (final d in districtList) DropdownMenuItem<String?>(value: d, child: Text(d)),
            ],
            onChanged: (v) {
              setState(() => defaultDistrict = v);
              s.store.setKv('defaultDistrict', v ?? '');
            },
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text('Ставится всем заказам без района. У любого заказа район можно сменить вручную на вкладке «Заказы».', style: TextStyle(fontSize: 12)),
          ),
          FilledButton.tonalIcon(
            icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync),
            label: const Text('Загрузить районы из Яндекс Про'),
            onPressed: busy || !s.serviceEnabled
                ? null
                : () async {
                    setState(() => busy = true);
                    final m = await s.updateDistricts();
                    setState(() => busy = false);
                    await _loadDistricts();
                    if (mounted) _msg(m);
                  },
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text('Приложение откроет Еда → Расписание → «Добавить слот» и прочитает список районов. Слот не добавляется.', style: TextStyle(fontSize: 12)),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Список вручную (${districtList.length})'),
            children: [
              TextField(
                controller: districts,
                maxLines: 8,
                decoration: const InputDecoration(helperText: 'По одному району в строке'),
                onChanged: (v) {
                  s.store.setKv('districts', v);
                  setState(() => districtList = v.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList());
                },
              ),
            ],
          ),
        ]),
        _section('Аналитика', Icons.insights, subtitle: 'Порог для «хороших» смен', [
          TextField(
            controller: threshold,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Порог ₽/час', helperText: 'Смены с доходом в час не ниже порога считаются в «Сводке»'),
            onChanged: (v) { final n = int.tryParse(v); if (n != null) { s.thresholdKop = n * 100; s.save('threshold', '${n * 100}'); } },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Условия «Стабильного дохода» (ставка, пороги заказов/ч, бонус, режим) — на вкладке «Программа», отдельно для каждого периода.', style: TextStyle(fontSize: 12)),
          ),
        ]),
        _section('Экспорт', Icons.ios_share, subtitle: 'CSV и Google Таблица', [
          OutlinedButton.icon(
            icon: const Icon(Icons.table_view),
            label: const Text('Итоги по дням и неделям (CSV)'),
            onPressed: () async {
              final now = DateTime.now();
              final shifts = await buildShifts(s.store, DateTime(2020), DateTime(now.year, now.month, now.day));
              if (shifts.isEmpty) { _msg('Данных нет'); return; }
              final dir = Directory.systemTemp.path;
              final fd = File('$dir/kura_po_dnyam.csv')..writeAsStringSync('\uFEFF${dailyCsv(shifts)}');
              final fw = File('$dir/kura_po_nedelyam.csv')..writeAsStringSync('\uFEFF${weeklyCsv(shifts)}');
              await Share.shareXFiles([XFile(fd.path), XFile(fw.path)]);
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.list_alt),
            label: const Text('Все заказы (CSV)'),
            onPressed: () async => _share('kura_orders.csv', ordersCsv(await loadOrders(s.store))),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Google Таблица'),
            children: [
              TextField(controller: url, decoration: const InputDecoration(labelText: 'URL веб-приложения Apps Script'), onChanged: (v) => s.store.setKv('sheetUrl', v.trim())),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Отправлять после синхронизации'),
                value: sendAfter,
                onChanged: (v) { setState(() => sendAfter = v); s.store.setKv('sendAfter', v ? '1' : '0'); },
              ),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () { Clipboard.setData(const ClipboardData(text: appsScript)); _msg('Скрипт скопирован'); }, child: const Text('Скопировать скрипт'))),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      final u = url.text.trim();
                      if (u.isEmpty) { _msg('Укажите URL'); return; }
                      try {
                        _msg('Отправлено: ${await SheetsClient(u, s.store).send()}');
                      } catch (e) {
                        _msg('Ошибка отправки: $e');
                      }
                    },
                    child: const Text('Отправить'),
                  ),
                ),
              ]),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('1) В таблице: Расширения → Apps Script, вставьте скрипт. 2) Развернуть → Веб-приложение, доступ «Все». 3) Вставьте выданный URL сюда.', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ]),
        _section('Отладка', Icons.bug_report_outlined, subtitle: 'Снимок экрана и сброс', [
          OutlinedButton(
            onPressed: () async {
              try {
                final nodes = await ChannelDevice().snapshot();
                final scr = classifyScreen(nodes);
                _msg('Экран: ${screenTitle(scr)}');
                await _share('kura_snapshot.json', jsonEncode({'screen': scr.name, 'nodes': nodes.map((n) => n.toJson()).toList()}));
              } catch (e) {
                _msg('Снимок не получен: $e');
              }
            },
            child: const Text('Снимок текущего экрана'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(title: const Text('Сбросить все данные?'), actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Сбросить')),
                ]),
              );
              if (ok == true) { await s.store.clear(); await s.load(); _msg('Данные сброшены'); }
            },
            child: const Text('Сбросить данные'),
          ),
        ]),
      ]),
    );
  }
}
