import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Запись: kind (day/order/trip/slot), key, service (food|delivery), date (ISO), данные.
class Rec {
  final String kind, key, service, date;
  final Map<String, dynamic> data;
  final bool sent;
  Rec(this.kind, this.key, this.service, this.date, this.data, {this.sent = false});
}

abstract class Store {
  Future<void> upsert(String kind, String key, String service, String date, Map<String, dynamic> data);
  Future<Rec?> get(String kind, String key);
  Future<List<Rec>> list(String kind, {String? service, String? from, String? to});
  Future<void> markSent(String kind, String key);
  Future<String?> getKv(String k);
  Future<void> setKv(String k, String v);
  Future<Map<String, String>> kvPrefix(String prefix);
  Future<void> clear();

  Future<bool> has(String kind, String key) async => await get(kind, key) != null;
}

class MemStore extends Store {
  final Map<String, Rec> _r = {};
  final Map<String, String> _kv = {};
  @override
  Future<void> upsert(String kind, String key, String service, String date, Map<String, dynamic> data) async {
    final old = _r['$kind|$key'];
    _r['$kind|$key'] = Rec(kind, key, service, date, data, sent: old?.sent ?? false);
  }

  @override
  Future<Rec?> get(String kind, String key) async => _r['$kind|$key'];
  @override
  Future<List<Rec>> list(String kind, {String? service, String? from, String? to}) async => _r.values
      .where((r) => r.kind == kind && (service == null || r.service == service) && (from == null || r.date.compareTo(from) >= 0) && (to == null || r.date.compareTo(to) <= 0))
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  @override
  Future<void> markSent(String kind, String key) async {
    final r = _r['$kind|$key'];
    if (r != null) _r['$kind|$key'] = Rec(r.kind, r.key, r.service, r.date, r.data, sent: true);
  }

  @override
  Future<String?> getKv(String k) async => _kv[k];
  @override
  Future<void> setKv(String k, String v) async => _kv[k] = v;
  @override
  Future<Map<String, String>> kvPrefix(String prefix) async =>
      {for (final e in _kv.entries) if (e.key.startsWith(prefix)) e.key: e.value};
  @override
  Future<void> clear() async {
    _r.clear();
    _kv.clear();
  }
}

class SqliteStore extends Store {
  Database? _db;
  Future<Database> get _d async => _db ??= await openDatabase(p.join(await getDatabasesPath(), 'kura.db'), version: 1, onCreate: (d, v) async {
        await d.execute('CREATE TABLE rec(kind TEXT, key TEXT, service TEXT, date TEXT, json TEXT, sent INTEGER DEFAULT 0, PRIMARY KEY(kind,key))');
        await d.execute('CREATE TABLE kv(k TEXT PRIMARY KEY, v TEXT)');
      });

  Rec _from(Map<String, Object?> m) => Rec(m['kind'] as String, m['key'] as String, m['service'] as String, m['date'] as String,
      Map<String, dynamic>.from(jsonDecode(m['json'] as String) as Map), sent: (m['sent'] as int) == 1);

  @override
  Future<void> upsert(String kind, String key, String service, String date, Map<String, dynamic> data) async {
    final d = await _d;
    final n = await d.update('rec', {'service': service, 'date': date, 'json': jsonEncode(data)}, where: 'kind=? AND key=?', whereArgs: [kind, key]);
    if (n == 0) await d.insert('rec', {'kind': kind, 'key': key, 'service': service, 'date': date, 'json': jsonEncode(data), 'sent': 0});
  }

  @override
  Future<Rec?> get(String kind, String key) async {
    final r = await (await _d).query('rec', where: 'kind=? AND key=?', whereArgs: [kind, key]);
    return r.isEmpty ? null : _from(r.first);
  }

  @override
  Future<List<Rec>> list(String kind, {String? service, String? from, String? to}) async {
    final w = <String>['kind=?'];
    final a = <Object?>[kind];
    if (service != null) { w.add('service=?'); a.add(service); }
    if (from != null) { w.add('date>=?'); a.add(from); }
    if (to != null) { w.add('date<=?'); a.add(to); }
    final r = await (await _d).query('rec', where: w.join(' AND '), whereArgs: a, orderBy: 'date, key');
    return r.map(_from).toList();
  }

  @override
  Future<void> markSent(String kind, String key) async =>
      (await _d).update('rec', {'sent': 1}, where: 'kind=? AND key=?', whereArgs: [kind, key]).then((_) {});

  @override
  Future<String?> getKv(String k) async {
    final r = await (await _d).query('kv', where: 'k=?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['v'] as String;
  }

  @override
  Future<void> setKv(String k, String v) async => (await _d).insert('kv', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace).then((_) {});

  @override
  Future<Map<String, String>> kvPrefix(String prefix) async {
    final r = await (await _d).query('kv', where: 'k LIKE ?', whereArgs: ['$prefix%']);
    return {for (final m in r) m['k'] as String: m['v'] as String};
  }

  @override
  Future<void> clear() async {
    final d = await _d;
    await d.delete('rec');
    await d.delete('kv');
  }
}
