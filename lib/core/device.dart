import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'screens.dart';

/// Доступ к экрану Яндекс Про. Реализация — канал Kotlin; в тестах подменяется.
abstract class Device {
  Future<List<SnapNode>> snapshot();
  Future<void> waitQuiet();
  Future<bool> tap(double x, double y, {bool gesture = false});
  Future<bool> swipe(double x1, double y1, double x2, double y2, int ms);
  Future<bool> back();
}

class ChannelDevice implements Device {
  static const _ch = MethodChannel('yapro/a11y');
  static const events = EventChannel('yapro/a11y_events');

  static Future<bool> isServiceEnabled() async => await _ch.invokeMethod<bool>('isServiceEnabled') ?? false;
  static Future<void> openAccessibilitySettings() => _ch.invokeMethod('openAccessibilitySettings');
  static Future<void> setCollecting(bool v) => _ch.invokeMethod('setCollecting', {'v': v});
  static const overlay = MethodChannel('yapro/overlay');
  static Future<void> showProgress(String t) => _ch.invokeMethod('showProgress', {'text': t});
  static Future<void> hideProgress() => _ch.invokeMethod('hideProgress');
  static Future<void> requestNotifications() => _ch.invokeMethod('requestNotifications');
  static Future<void> resetStop() => _ch.invokeMethod('resetStop');
  static Future<bool> isStopRequested() async => await _ch.invokeMethod<bool>('isStopRequested') ?? false;
  static Future<void> bringToFront() => _ch.invokeMethod('bringToFront');
  static Future<bool> launchYaPro() async => await _ch.invokeMethod<bool>('launchYaPro') ?? false;

  @override
  Future<List<SnapNode>> snapshot() async {
    final s = await _ch.invokeMethod<String>('snapshot') ?? '[]';
    return (jsonDecode(s) as List).map((e) => SnapNode.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  @override
  Future<void> waitQuiet() => _ch.invokeMethod('waitQuiet', {'quietMs': 700, 'maxMs': 10000});
  @override
  Future<bool> tap(double x, double y, {bool gesture = false}) async =>
      await _ch.invokeMethod<bool>('tap', {'x': x, 'y': y, 'gesture': gesture}) ?? false;
  @override
  Future<bool> swipe(double x1, double y1, double x2, double y2, int ms) async =>
      await _ch.invokeMethod<bool>('swipe', {'x1': x1, 'y1': y1, 'x2': x2, 'y2': y2, 'ms': ms}) ?? false;
  @override
  Future<bool> back() async => await _ch.invokeMethod<bool>('back') ?? false;
}
