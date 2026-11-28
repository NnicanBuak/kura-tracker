import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'analyze.dart';
import 'device.dart';
import 'screens.dart';

/// Режимы 9.2–9.3: пользователь сам листает Яндекс Про, приложение ничего не нажимает
/// и рисует поверх экрана рамки с распознанным. Калибровка — чек-лист экранов каталога.
class Verifier {
  static const _ov = MethodChannel('yapro/overlay');
  final bool calibration;
  final void Function(String) log;
  Verifier({required this.calibration, required this.log});

  final Device _dev = ChannelDevice();
  StreamSubscription? _sub;
  Timer? _debounce;
  ScreenAnalysis? _last;
  List<SnapNode> _lastNodes = [];
  final Set<Screen> seen = {};
  final List<Map<String, dynamic>> report = [];
  bool active = false;
  void Function()? onStopped;

  static const _catalog = [
    Screen.dialogPartnership, Screen.dialogCooperation, Screen.services, Screen.deliveryTrip, Screen.deliveryIncomeDay,
    Screen.deliveryMoney, Screen.deliveryProfile, Screen.deliveryOrders, Screen.foodOrder, Screen.foodSlot,
    Screen.foodIncomeDay, Screen.foodMoney, Screen.foodProfile, Screen.foodHome,
  ];

  Future<void> start() async {
    active = true;
    _ov.setMethodCallHandler((c) async {
      if (c.method == 'onButton') await _onButton(c.arguments as String);
    });
    _sub = ChannelDevice.events.receiveBroadcastStream().listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 700), _refresh);
    });
    await ChannelDevice.launchYaPro();
    await _refresh();
  }

  Future<void> _refresh() async {
    if (!active) return;
    try {
      final nodes = await _dev.snapshot();
      final a = analyzeScreen(nodes);
      _last = a;
      _lastNodes = nodes;
      if (a.screen != Screen.unknown && a.screen != Screen.otherApp) seen.add(a.screen);
      await _ov.invokeMethod('highlight', {'boxes': jsonEncode([for (final b in a.boxes) b.toOverlay()])});
      final head = calibration
          ? 'Калибровка: ${seen.length} из ${_catalog.length} экранов'
          : 'Проверка · ${a.screen.name}';
      final buf = StringBuffer();
      for (final l in a.lines) {
        buf.writeln(l);
      }
      for (final c in a.checks) {
        buf.writeln(c);
      }
      if (a.missed > 0) buf.writeln('Пропущено сумм: ${a.missed}');
      if (calibration) {
        final left = _catalog.where((s) => !seen.contains(s)).map((s) => s.name).take(6).join(', ');
        if (left.isNotEmpty) buf.writeln('Осталось открыть: $left');
      }
      await _ov.invokeMethod('showPanel', {'title': head, 'text': buf.toString(), 'buttons': ['Верно', 'Ошибка', 'Стоп']});
    } catch (e) {
      log('Проверка: $e');
    }
  }

  Future<void> _onButton(String b) async {
    if (b == 'Стоп') {
      await stop();
      onStopped?.call();
    } else if ((b == 'Верно' || b == 'Ошибка') && _last != null) {
      report.add({
        'verdict': b,
        'at': DateTime.now().toIso8601String(),
        'analysis': _last!.toJson(),
        if (b == 'Ошибка' || _last!.screen == Screen.unknown) 'nodes': _lastNodes.map((n) => n.toJson()).toList(),
      });
      log('$b: ${_last!.screen.name} (в отчёте: ${report.length})');
    }
  }

  Future<void> stop() async {
    active = false;
    _debounce?.cancel();
    await _sub?.cancel();
    try {
      await _ov.invokeMethod('clear');
    } catch (_) {}
  }

  String reportJson() => const JsonEncoder.withIndent(' ').convert({
        'mode': calibration ? 'calibration' : 'verify',
        'seen': seen.map((s) => s.name).toList(),
        'entries': report,
      });
}
