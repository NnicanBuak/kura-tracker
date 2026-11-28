import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'analyze.dart';
import 'device.dart';
import 'screens.dart';

/// Шаг калибровки: какой экран открыть и как туда попасть.
class CalStep {
  final Set<Screen> accept;
  final String hint;
  const CalStep(this.accept, this.hint);
  String get title => screenTitle(accept.first);
}

const calibrationSteps = [
  CalStep({Screen.foodHome}, 'Откройте главный экран Еды — где «Расписание» и «Часы».'),
  CalStep({Screen.foodProfile}, 'Откройте профиль в Еде — экран, где есть «Мои сервисы».'),
  CalStep({Screen.foodMoney}, 'Откройте раздел «Деньги» в Еде (там баланс).'),
  CalStep({Screen.foodIncomeDay}, 'Откройте доход Еды и выберите в полосе дней день с заказами.'),
  CalStep({Screen.foodSlot}, 'В списке дня нажмите на строку «Плановый слот».'),
  CalStep({Screen.foodOrder}, 'Откройте карточку любого заказа Еды (из слота).'),
  CalStep({Screen.services}, 'Откройте «Мои сервисы» из профиля.'),
  CalStep({Screen.dialogCooperation}, 'В «Моих сервисах» нажмите Доставку — откроется выбор парка. Пока ничего не выбирайте.'),
  CalStep({Screen.deliveryOrders}, 'Выберите свой парк и дождитесь экрана заказов Доставки («Не на линии»).'),
  CalStep({Screen.deliveryProfile}, 'Откройте профиль в Доставке (где «Мои сервисы» и «Слоты»).'),
  CalStep({Screen.deliveryMoney}, 'Откройте раздел «Деньги» в Доставке.'),
  CalStep({Screen.deliveryIncomeDay}, 'Откройте доход Доставки, вкладка «День», день с поездками.'),
  CalStep({Screen.deliveryTrip}, 'Нажмите на любую поездку в списке дня.'),
  CalStep({Screen.dialogPartnership}, 'Вернитесь в Еду: «Мои сервисы» → Еда — откроется выбор парка. Затем выберите свой парк.'),
];

enum _Phase { open, review, done }

/// Режимы 9.2–9.3. Приложение ничего не нажимает в Яндекс Про — только смотрит
/// и рисует поверх экрана рамки с подписями «что распознано».
///  • Калибровка — пошагово: облачко называет экран, пользователь открывает его
///    и жмёт «Открыл»; приложение проверяет, тот ли это экран, и показывает данные.
///  • Проверка — свободно: на любом экране видно, что это за экран и что считано.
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
  final List<Map<String, dynamic>> report = [];
  bool active = false;
  void Function()? onStopped;

  int step = 0;
  _Phase _phase = _Phase.open;
  String _note = '';
  int okCount = 0, errCount = 0, skipCount = 0;

  Future<void> start() async {
    active = true;
    _ov.setMethodCallHandler((c) async {
      if (c.method == 'onButton') await _onButton(c.arguments as String);
    });
    _sub = ChannelDevice.events.receiveBroadcastStream().listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 700), _onScreenChanged);
    });
    await ChannelDevice.launchYaPro();
    if (calibration) {
      await _showStep();
    } else {
      await _refreshVerify();
    }
  }

  Future<void> _panel(String title, String text, List<String> buttons) =>
      _ov.invokeMethod('showPanel', {'title': title, 'text': text, 'buttons': buttons});

  Future<void> _frames(ScreenAnalysis? a) =>
      _ov.invokeMethod('highlight', {'boxes': jsonEncode(a == null ? [] : [for (final b in a.boxes) b.toOverlay()])});

  Future<ScreenAnalysis> _analyze() async {
    final nodes = await _dev.snapshot();
    _lastNodes = nodes;
    return _last = analyzeScreen(nodes);
  }

  String _details(ScreenAnalysis a) {
    final buf = StringBuffer();
    if (!dataScreens.contains(a.screen) && a.screen != Screen.unknown) {
      buf.writeln('С этого экрана деньги не собираются — задания, акции и баланс не учитываются.');
    }
    for (final l in a.lines) {
      buf.writeln(l);
    }
    for (final c in a.checks) {
      buf.writeln('Сверка: $c');
    }
    if (a.missed > 0) buf.writeln('Не понял сумм: ${a.missed} — они в красных рамках');
    return buf.toString();
  }

  Future<void> _onScreenChanged() async {
    if (!active) return;
    try {
      if (!calibration) return await _refreshVerify();
      if (_phase == _Phase.review) {
        // пользователь листает проверяемый экран — перерисовываем рамки, шаг не меняем
        final a = await _analyze();
        await _frames(calibrationSteps[step].accept.contains(a.screen) ? a : null);
      } else if (_phase == _Phase.open) {
        await _frames(null);
      }
    } catch (e) {
      log('Калибровка: $e');
    }
  }

  // ---------- проверка ----------

  Future<void> _refreshVerify() async {
    try {
      final a = await _analyze();
      await _frames(a);
      final buf = StringBuffer(_details(a));
      if (a.screen == Screen.unknown) buf.writeln('Этот экран приложению не знаком — если он нужен для сбора, нажмите «Ошибка».');
      if (_note.isNotEmpty) buf.writeln(_note);
      await _panel('Проверка: ${screenTitle(a.screen)}', buf.toString(), ['Верно', 'Ошибка', 'Стоп']);
    } catch (e) {
      log('Проверка: $e');
    }
  }

  // ---------- калибровка ----------

  Future<void> _showStep() async {
    _phase = _Phase.open;
    await _frames(null);
    final s = calibrationSteps[step];
    final buf = StringBuffer(s.hint)..writeln()..writeln()..write('Когда экран откроется — нажмите «Открыл».');
    if (_note.isNotEmpty) buf..writeln()..writeln()..write(_note);
    await _panel('Шаг ${step + 1} из ${calibrationSteps.length}: ${s.title}', buf.toString(), ['Открыл', 'Пропустить', 'Стоп']);
  }

  Future<void> _check() async {
    final s = calibrationSteps[step];
    final a = await _analyze();
    if (!s.accept.contains(a.screen)) {
      report.add(_entry('не тот экран', a));
      _note = a.screen == Screen.unknown || a.screen == Screen.otherApp
          ? '✗ Сейчас открыт экран, который приложение не узнаёт. Если это точно «${s.title}», нажмите «Пропустить» — снимок экрана сохранён в отчёт.'
          : '✗ Сейчас открыт «${screenTitle(a.screen)}», а нужен «${s.title}».';
      await _showStep();
      return;
    }
    _phase = _Phase.review;
    _note = '';
    await _frames(a);
    final buf = StringBuffer(_details(a))..write('Сравните подписи над рамками с цифрами на экране. Всё совпадает?');
    await _panel('Шаг ${step + 1}: ✓ ${s.title}', buf.toString(), ['Всё верно', 'Есть ошибка', 'Стоп']);
  }

  Map<String, dynamic> _entry(String verdict, ScreenAnalysis? a) => {
        if (calibration) 'step': step + 1,
        if (calibration) 'expected': calibrationSteps[step].accept.first.name,
        'verdict': verdict,
        'at': DateTime.now().toIso8601String(),
        if (a != null) 'analysis': a.toJson(),
        if (a != null && verdict != 'верно') 'nodes': _lastNodes.map((n) => n.toJson()).toList(),
      };

  Future<void> _next() async {
    if (step + 1 < calibrationSteps.length) {
      step++;
      await _showStep();
      return;
    }
    _phase = _Phase.done;
    await _frames(null);
    final text = 'Верно: $okCount, с ошибками: $errCount, пропущено: $skipCount.\n'
        '${errCount + skipCount > 0 ? 'Отправьте отчёт (кнопка «поделиться» рядом с «Проверка» в приложении) — по нему поправлю распознавание.' : 'Все экраны распознаются правильно.'}';
    log('Калибровка завершена. $text');
    await _panel('Калибровка завершена', text, ['Закрыть']);
  }

  Future<void> _onButton(String b) async {
    try {
      switch (b) {
        case 'Стоп':
        case 'Закрыть':
          await stop();
          onStopped?.call();
          return;
        case 'Открыл':
          return await _check();
        case 'Пропустить':
          skipCount++;
          report.add(_entry('пропущен', _last));
          _note = '';
          return await _next();
        case 'Всё верно':
          okCount++;
          report.add(_entry('верно', _last));
          log('Калибровка: ${calibrationSteps[step].title} — верно');
          return await _next();
        case 'Есть ошибка':
          errCount++;
          report.add(_entry('ошибка', _last));
          log('Калибровка: ${calibrationSteps[step].title} — ошибка, снимок в отчёте');
          return await _next();
        case 'Верно':
        case 'Ошибка':
          if (_last == null) return;
          report.add(_entry(b == 'Верно' ? 'верно' : 'ошибка', _last));
          _note = '${b == 'Верно' ? '✓' : '✗'} Записано: «${screenTitle(_last!.screen)}» — ${b.toLowerCase()} (в отчёте: ${report.length})';
          log(_note);
          return await _refreshVerify();
      }
    } catch (e) {
      log('Оверлей: $e');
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
        'ok': okCount,
        'errors': errCount,
        'skipped': skipCount,
        'entries': report,
      });
}
