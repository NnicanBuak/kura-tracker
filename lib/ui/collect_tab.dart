import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../app_state.dart';
import '../core/device.dart';

class CollectTab extends StatelessWidget {
  final AppState s;
  const CollectTab(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Card(
            child: ListTile(
              title: Text(s.serviceEnabled ? 'Служба включена' : 'Служба выключена'),
              subtitle: s.serviceEnabled
                  ? null
                  : const Text('Включите «Кура Трекер» в спецвозможностях. Android 13+: «О приложении → ⋮ → Разрешить ограниченные настройки».'),
              trailing: s.serviceEnabled
                  ? IconButton(icon: const Icon(Icons.refresh), onPressed: s.refreshService)
                  : FilledButton(
                      onPressed: () async {
                        await ChannelDevice.openAccessibilitySettings();
                      },
                      child: const Text('Включить')),
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'food', label: Text('Еда')),
              ButtonSegment(value: 'delivery', label: Text('Доставка')),
              ButtonSegment(value: 'both', label: Text('Оба')),
            ],
            selected: {s.serviceChoice},
            onSelectionChanged: s.running ? null : (v) { s.serviceChoice = v.first; s.save('service', v.first); },
          ),
          const SizedBox(height: 8),
          Row(children: [
            const Text('Дней назад:'),
            const SizedBox(width: 8),
            IconButton(onPressed: s.running || s.daysBack <= 1 ? null : () { s.daysBack--; s.save('daysBack', '${s.daysBack}'); }, icon: const Icon(Icons.remove)),
            Text('${s.daysBack}'),
            IconButton(onPressed: s.running ? null : () { s.daysBack++; s.save('daysBack', '${s.daysBack}'); }, icon: const Icon(Icons.add)),
            const Spacer(),
            const Text('Перечитать всё'),
            Switch(value: s.force, onChanged: s.running ? null : (v) { s.force = v; s.save('force', v ? '1' : '0'); }),
          ]),
          SizedBox(
            height: 64,
            child: FilledButton(
              onPressed: !s.serviceEnabled && !s.running ? null : (s.running ? s.stop : s.startCollect),
              child: Text(s.running ? 'Стоп' : 'Собрать', style: const TextStyle(fontSize: 22)),
            ),
          ),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: !s.serviceEnabled || s.running ? null : () => s.startVerifier(calibration: true), child: const Text('Калибровка'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: !s.serviceEnabled || s.running ? null : () => s.startVerifier(calibration: false), child: const Text('Проверка'))),
            if (s.verifier != null && s.verifier!.report.isNotEmpty) ...[
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.share),
                tooltip: 'Отчёт проверки',
                onPressed: () async {
                  final f = File('${Directory.systemTemp.path}/kura_verify_report.json')..writeAsStringSync(s.verifier!.reportJson());
                  await Share.shareXFiles([XFile(f.path)]);
                },
              ),
            ],
          ]),
          if (s.progress.isNotEmpty && s.running) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.progress)),
          if (s.summary.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.summary, style: Theme.of(context).textTheme.titleMedium)),
          const SizedBox(height: 8),
          Expanded(
            child: Card(
              child: ListView.builder(
                reverse: true,
                itemCount: s.logLines.length,
                itemBuilder: (_, i) => Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1), child: Text(s.logLines[s.logLines.length - 1 - i], style: const TextStyle(fontSize: 12))),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
