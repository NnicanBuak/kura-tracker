import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'core/collector.dart';
import 'core/crawler.dart';
import 'core/device.dart';
import 'core/verifier.dart';
import 'data/sheets_client.dart';
import 'data/store.dart';

/// Общее состояние приложения: хранилище, настройки, ход сбора.
class AppState extends ChangeNotifier {
  final Store store;
  AppState(this.store);

  bool running = false;
  bool serviceEnabled = false;
  final List<String> logLines = [];
  String progress = '';
  String summary = '';
  Crawler? _crawler;
  DateTime? lastSync;

  // настройки сбора
  String serviceChoice = 'both'; // food | delivery | both
  int daysBack = 7;
  bool force = false;
  String parkFood = 'Дарк Парк';
  String parkDelivery = 'DARK PARK 🔥';
  bool switchService = true;
  int thresholdKop = 50000; // порог ₽/час

  Future<void> load() async {
    daysBack = int.tryParse(await store.getKv('daysBack') ?? '') ?? 7;
    parkFood = await store.getKv('parkFood') ?? 'Дарк Парк';
    parkDelivery = await store.getKv('parkDelivery') ?? 'DARK PARK 🔥';
    serviceChoice = await store.getKv('service') ?? 'both';
    switchService = (await store.getKv('switchService') ?? '1') == '1';
    thresholdKop = int.tryParse(await store.getKv('threshold') ?? '') ?? 50000;
    final ls = await store.getKv('lastSync');
    lastSync = ls == null ? null : DateTime.tryParse(ls);
    await refreshService();
  }

  Future<void> save(String k, String v) async {
    await store.setKv(k, v);
    notifyListeners();
  }

  Future<void> refreshService() async {
    try {
      serviceEnabled = await ChannelDevice.isServiceEnabled();
    } catch (_) {
      serviceEnabled = false;
    }
    notifyListeners();
  }

  void _log(String s) {
    logLines.add(s);
    if (logLines.length > 500) logLines.removeAt(0);
    notifyListeners();
  }

  Future<void> startCollect({String? onlyService, DateTime? onlyDate}) async {
    if (running) return;
    running = true;
    summary = '';
    logLines.clear();
    notifyListeners();
    final crawler = Crawler(ChannelDevice(), _log, parkFood: parkFood, parkDelivery: parkDelivery)..stopProbe = ChannelDevice.isStopRequested;
    try {
      await ChannelDevice.requestNotifications();
      await ChannelDevice.resetStop();
    } catch (_) {}
    _crawler = crawler;
    ChannelDevice.overlay.setMethodCallHandler((c) async {
      if (c.method == 'onButton') stop();
    });
    Future<void> panel(String t) => ChannelDevice.overlay
        .invokeMethod('showPanel', {'title': 'Синхронизация', 'text': t, 'buttons': ['Стоп']}).catchError((_) {});
    try {
      await ChannelDevice.setCollecting(true);
    } catch (_) {}
    final col = Collector(crawler, store, _log, onProgress: (p) {
      progress = p;
      ChannelDevice.showProgress(p).catchError((_) {});
      panel(p);
      notifyListeners();
    });
    final launched = await ChannelDevice.launchYaPro();
    if (!launched) _log('Не удалось открыть Яндекс Про автоматически — откройте его вручную');
    await panel('Открываю Яндекс Про…');
    await Future<void>.delayed(const Duration(seconds: 4));
    final sum = await col.run(CollectOptions(
      services: onlyService != null ? {onlyService} : serviceChoice == 'both' ? {'food', 'delivery'} : {serviceChoice},
      daysBack: daysBack,
      dates: onlyDate == null ? null : [onlyDate],
      force: force || onlyDate != null,
      switchService: switchService,
    ));
    summary = sum.stoppedBecause == null ? sum.toString() : '${sum.toString()}. Остановлено: ${sum.stoppedBecause}';
    if (sum.stoppedBecause == null && await store.getKv('sendAfter') == '1') {
      final u = await store.getKv('sheetUrl');
      if (u != null && u.isNotEmpty) {
        try {
          _log('Отправлено в таблицу: ${await SheetsClient(u, store).send()}');
        } catch (e) {
          _log('Ошибка отправки: $e');
        }
      }
    }
    if (sum.stoppedBecause == null) {
      lastSync = DateTime.now();
      await store.setKv('lastSync', lastSync!.toIso8601String());
    }
    try {
      await ChannelDevice.hideProgress();
      await ChannelDevice.setCollecting(false);
      await ChannelDevice.overlay.invokeMethod('clear');
      await ChannelDevice.bringToFront();
    } catch (_) {}
    tabRequest = 1;
    running = false;
    _crawler = null;
    notifyListeners();
  }

  Verifier? verifier;

  /// Вкладка, которую нужно открыть (1 = «Сводка» после синхронизации).
  int? tabRequest;

  Future<void> startVerifier({required bool calibration}) async {
    await verifier?.stop();
    final v = Verifier(calibration: calibration, log: _log);
    v.onStopped = notifyListeners;
    verifier = v;
    notifyListeners();
    await v.start();
  }

  Future<void> stopVerifier() async {
    await verifier?.stop();
    notifyListeners();
  }

  void stop() {
    _crawler?.stopRequested = true;
  }
}
