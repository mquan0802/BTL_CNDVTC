import 'package:flutter_test/flutter_test.dart';
import 'package:group_expense/core/utils/debouncer.dart';

void main() {
  testWidgets('runs only the last action after several rapid calls', (tester) async {
    final calls = <int>[];
    final debouncer = Debouncer(duration: const Duration(milliseconds: 400));
    addTearDown(debouncer.dispose);

    debouncer.run(() => calls.add(1));
    debouncer.run(() => calls.add(2));
    debouncer.run(() => calls.add(3));
    await tester.pump(const Duration(milliseconds: 400));

    expect(calls, [3]);
  });

  testWidgets('does not run before the duration has elapsed', (tester) async {
    final calls = <int>[];
    final debouncer = Debouncer(duration: const Duration(milliseconds: 400));

    debouncer.run(() => calls.add(1));
    await tester.pump(const Duration(milliseconds: 200));

    expect(calls, isEmpty);
    debouncer.dispose();
  });

  testWidgets('dispose cancels a pending action', (tester) async {
    final calls = <int>[];
    final debouncer = Debouncer(duration: const Duration(milliseconds: 400));

    debouncer.run(() => calls.add(1));
    debouncer.dispose();
    await tester.pump(const Duration(milliseconds: 400));

    expect(calls, isEmpty);
  });
}
