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
  bool sendAfter = false;

  @override
  void initState() {
    super.initState();
    final st = widget.s.store;
    st.getKv('sheetUrl').then((v) => url.text = v ?? '');
    st.getKv('sendAfter').then((v) => setState(() => sendAfter = v == '1'));
    loadDistricts(st).then((v) => districts.text = v.join('\n'));
  }

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        TextField(controller: parkFood, decoration: const InputDecoration(labelText: 'Название парка в Яндекс Еде'), onChanged: (v) { s.parkFood = v.trim(); s.save('parkFood', s.parkFood); }),
        TextField(controller: parkDelivery, decoration: const InputDecoration(labelText: 'Название парка в Яндекс Доставке'), onChanged: (v) { s.parkDelivery = v.trim(); s.save('parkDelivery', s.parkDelivery); }),
        SwitchListTile(title: const Text('Переключать сервис самому'), value: s.switchService, onChanged: (v) { setState(() => s.switchService = v); s.save('switchService', v ? '1' : '0'); }),
        TextField(
          controller: threshold,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Порог ₽/час для смены'),
          onChanged: (v) { final n = int.tryParse(v); if (n != null) { s.thresholdKop = n * 100; s.save('threshold', '${n * 100}'); } },
        ),
        const SizedBox(height: 8),
        TextField(
          controller: districts,
          maxLines: 6,
          decoration: const InputDecoration(labelText: 'Справочник районов (по одному в строке)'),
          onChanged: (v) => s.store.setKv('districts', v),
        ),
        const Divider(height: 32),
        TextField(controller: url, decoration: const InputDecoration(labelText: 'URL веб-приложения Apps Script'), onChanged: (v) => s.store.setKv('sheetUrl', v.trim())),
        SwitchListTile(title: const Text('Отправлять после сбора'), value: sendAfter, onChanged: (v) { setState(() => sendAfter = v); s.store.setKv('sendAfter', v ? '1' : '0'); }),
        Row(children: [
          OutlinedButton(onPressed: () { Clipboard.setData(const ClipboardData(text: appsScript)); _msg('Скрипт скопирован'); }, child: const Text('Скопировать скрипт')),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () async {
              final u = url.text.trim();
              if (u.isEmpty) { _msg('Укажите URL'); return; }
              try {
                final n = await SheetsClient(u, s.store).send();
                _msg('Отправлено: $n');
              } catch (e) {
                _msg('Ошибка отправки: $e');
              }
            },
            child: const Text('Отправить сейчас'),
          ),
        ]),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Установка: 1) В таблице: Расширения → Apps Script, вставьте скрипт. 2) Развернуть → Веб-приложение, доступ «Все». 3) Вставьте выданный URL сюда.', style: TextStyle(fontSize: 12)),
        ),
        const Divider(height: 32),
        OutlinedButton(
          onPressed: () async {
            final items = await loadOrders(s.store);
            final f = File('${Directory.systemTemp.path}/kura_orders.csv');
            await f.writeAsString('﻿${ordersCsv(items)}');
            await Share.shareXFiles([XFile(f.path)]);
          },
          child: const Text('Экспорт заказов (CSV)'),
        ),
        OutlinedButton(
          onPressed: () async {
            final now = DateTime.now();
            final shifts = await buildShifts(s.store, DateTime(2020), DateTime(now.year, now.month, now.day));
            if (shifts.isEmpty) { _msg('Данных нет'); return; }
            final dir = Directory.systemTemp.path;
            final fd = File('$dir/kura_po_dnyam.csv')..writeAsStringSync('\uFEFF${dailyCsv(shifts)}');
            final fw = File('$dir/kura_po_nedelyam.csv')..writeAsStringSync('\uFEFF${weeklyCsv(shifts)}');
            await Share.shareXFiles([XFile(fd.path), XFile(fw.path)]);
          },
          child: const Text('Экспорт итогов: по дням и неделям (CSV)'),
        ),
        const Divider(height: 32),
        OutlinedButton(
          onPressed: () async {
            try {
              final nodes = await ChannelDevice().snapshot();
              final scr = classifyScreen(nodes);
              final f = File('${Directory.systemTemp.path}/kura_snapshot.json');
              await f.writeAsString(jsonEncode({'screen': scr.name, 'nodes': nodes.map((n) => n.toJson()).toList()}));
              _msg('Экран: ${scr.name}');
              await Share.shareXFiles([XFile(f.path)]);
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
    );
  }
}
