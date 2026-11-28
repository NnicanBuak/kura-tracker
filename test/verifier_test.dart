import 'package:flutter_test/flutter_test.dart';
import 'package:kura_tracker/core/guard.dart';
import 'package:kura_tracker/core/screens.dart';
import 'package:kura_tracker/core/verifier.dart';

void main() {
  test('шаги калибровки: все экраны каталога, подсказки компилируются', () {
    final all = {for (final s in calibrationSteps) ...s.accept};
    expect(all.length, 14);
    for (final s in calibrationSteps) {
      expect(screenTitle(s.accept.first), isNot(contains('не распознан')));
      for (final t in s.tap) {
        RegExp(t.replaceFirst('(?i)', ''));
      }
    }
    expect(isForbiddenLabel('Баланс\n1 000 ₽'), isTrue);
    expect(isForbiddenLabel('Сегодня\n0 ₽'), isFalse);
  });
}
