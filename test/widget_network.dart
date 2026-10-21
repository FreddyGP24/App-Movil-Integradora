import 'package:flutter_test/flutter_test.dart';

/// Dio completa streams en la cola de E/S; alternarla con el reloj de widgets.
Future<void> pumpNetwork(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  await tester.pumpAndSettle();
}
