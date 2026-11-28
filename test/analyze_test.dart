import 'package:flutter_test/flutter_test.dart';
import 'package:kura_tracker/core/analyze.dart';
import 'package:kura_tracker/core/screens.dart';

void main() {
  test('analyzeScreen: поездка, пропущенные суммы', () {
    final nodes = [
      'Поездка\n26 ноября, 22:58', 'Сообщить о проблеме',
      'Откуда\nA\nКуда\nB\nЦена\n218 ₽\nУспешное вручение посылки\n27 ₽\nУдержание в счёт уплаты налогов\n−14,70 ₽\nИтого\n222,91 ₽',
      'Заказ\n245 ₽', 'Сборы\n−7,39 ₽', 'Загадка ₽ 5',
    ].map((l) => SnapNode(l, bounds: const [0, 0, 10, 10])).toList();
    final a = analyzeScreen(nodes);
    expect(a.screen, Screen.deliveryTrip);
    expect(a.missed, 1);
    expect(a.checks.every((c) => c.ok), isTrue);
    expect(a.boxes.where((b) => b.ok).length, 3);
  });
}
