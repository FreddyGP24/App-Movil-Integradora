import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/widgets/workspace_motion.dart';

void main() {
  Finder getFade() => find.descendant(
    of: find.byType(WorkspaceReveal),
    matching: find.byType(FadeTransition),
  );

  testWidgets(
    'entrance finishes and replay preserves the editable child and focus',
    (tester) async {
      final text = TextEditingController();
      final focus = FocusNode();
      addTearDown(text.dispose);
      addTearDown(focus.dispose);
      late StateSetter update;
      var page = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return WorkspaceReveal(
                  replay: page,
                  child: TextField(controller: text, focusNode: focus),
                );
              },
            ),
          ),
        ),
      );
      expect(tester.widget<FadeTransition>(getFade()).opacity.value, 0);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<FadeTransition>(getFade()).opacity.value,
        greaterThan(0),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.widget<FadeTransition>(getFade()).opacity.value,
        lessThan(1),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Valor conservado');
      await tester.pump();
      final original = tester.element(find.byType(EditableText));
      update(() => page++);
      await tester.pump();
      expect(tester.widget<FadeTransition>(getFade()).opacity.value, 0);
      expect(tester.element(find.byType(EditableText)), same(original));
      expect(text.text, 'Valor conservado');
      expect(focus.hasFocus, isTrue);
      await tester.pumpAndSettle();
      expect(tester.widget<FadeTransition>(getFade()).opacity.value, 1);
      expect(
        tester.widget<FadeTransition>(getFade()).opacity.status,
        AnimationStatus.completed,
      );
    },
  );

  testWidgets(
    'reduced motion shows content immediately on entrance and replay',
    (tester) async {
      late StateSetter update;
      var page = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  update = setState;
                  return WorkspaceReveal(
                    replay: page,
                    child: const Text('Contenido actual'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      expect(tester.widget<FadeTransition>(getFade()).opacity.value, 1);
      update(() => page++);
      await tester.pump();
      expect(tester.widget<FadeTransition>(getFade()).opacity.value, 1);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('replay never retains the previous laboratory content', (
    tester,
  ) async {
    late StateSetter update;
    var laboratory = 'A';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return WorkspaceReveal(
                replay: laboratory,
                child: Text('Laboratorio $laboratory'),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    update(() => laboratory = 'B');
    await tester.pump();
    expect(find.text('Laboratorio A'), findsNothing);
    expect(find.text('Laboratorio B'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing a view during its entrance disposes its animation', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WorkspaceReveal(child: Text('Vista'))),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.binding.transientCallbackCount, 0);
  });
}
