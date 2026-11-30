import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/app_theme.dart';
import 'package:labflow_mobile/screens/home_screen.dart';
import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'widget_network.dart';

void main() {
  Finder tab(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );
  const loading = Key('section-loading');

  Future<auth.Harness> show(
    WidgetTester tester, {
    bool reduceMotion = false,
  }) async {
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    h.server.handler = (request) => request.path == '/ordenes'
        ? Future.value(auth.json(listing.page([])))
        : null;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: HomeScreen(controller: h.controller),
      ),
    );
    await pumpNetwork(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
    return h;
  }

  testWidgets(
    'section switch waits two seconds and retains the patient search',
    (tester) async {
      await show(tester);
      await tester.enterText(find.byType(TextField).first, 'María');
      await tester.pump(const Duration(milliseconds: 500));
      await pumpNetwork(tester);
      await tester.tap(tab('Órdenes'));
      await tester.pump();
      expect(find.text('Cargando Órdenes…'), findsOneWidget);
      expect(find.text('Directorio de pacientes'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1999));
      expect(find.byKey(loading), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byKey(loading), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('orders-search')), findsOneWidget);
      await tester.tap(tab('Pacientes'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'María',
      );
    },
  );

  testWidgets('rapid changes load only the latest requested section', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(tab('Perfil'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(tab('Órdenes'));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('Cargando Órdenes…'), findsOneWidget);
    expect(find.text('Mi perfil'), findsNothing);
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(find.byKey(loading), findsNothing);
    expect(find.byKey(const Key('orders-search')), findsOneWidget);
    expect(find.text('Mi perfil'), findsNothing);
  });

  testWidgets(
    'changing laboratory cancels the pending section and hides old content',
    (tester) async {
      final h = await show(tester);
      await tester.tap(tab('Perfil'));
      await tester.pump(const Duration(milliseconds: 500));
      h.controller.chooseLaboratory();
      await tester.pump(const Duration(seconds: 3));
      expect(find.byKey(loading), findsNothing);
      expect(find.text('Mi perfil'), findsNothing);
      expect(find.text('Directorio de pacientes'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('closing the screen cancels its delayed navigation', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(tab('Perfil'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('reduced motion keeps the wait with a static loading icon', (
    tester,
  ) async {
    await show(tester, reduceMotion: true);
    await tester.tap(tab('Perfil'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(loading), findsOneWidget);
    expect(find.byIcon(Icons.hourglass_bottom_outlined), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(loading), findsNothing);
    expect(find.text('Mi perfil'), findsOneWidget);
  });

  testWidgets('reselecting the current section cancels a pending change', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(tab('Pacientes'));
    await tester.pump();
    expect(find.byKey(loading), findsNothing);
    await tester.tap(tab('Perfil'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(tab('Pacientes'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byKey(loading), findsNothing);
    expect(find.text('Mi perfil'), findsNothing);
    expect(find.text('Directorio de pacientes'), findsOneWidget);
  });
}
