import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/export.dart';
import '../core/orders.dart';
import 'store.dart';

/// Отправка в Google Таблицу через веб-приложение Apps Script (ТЗ 8.5).
class SheetsClient {
  final String url;
  final Store store;
  SheetsClient(this.url, this.store);

  /// Отправляет ещё не отправленные заказы. Возвращает число отправленных.
  Future<int> send() async {
    final items = await loadOrders(store);
    final sentKeys = <String>{};
    for (final k in ['order', 'trip']) {
      for (final r in await store.list(k)) {
        if (r.sent) sentKeys.add('$k|${r.key}');
      }
    }
    final todo = items.where((o) => !sentKeys.contains('${o.kind}|${o.key}')).toList();
    if (todo.isEmpty) return 0;
    final client = http.Client();
    try {
      final resp = await client.post(Uri.parse(url), headers: {'Content-Type': 'text/plain'}, body: jsonEncode({'rows': sheetRows(todo)}));
      // Apps Script отвечает редиректом 302 после выполнения POST — это успех
      if (resp.statusCode != 200 && resp.statusCode != 302) throw 'HTTP ${resp.statusCode}';
    } finally {
      client.close();
    }
    for (final o in todo) {
      await store.markSent(o.kind, o.key);
    }
    return todo.length;
  }
}
