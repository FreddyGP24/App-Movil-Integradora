import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/app_theme.dart';
import 'package:labflow_mobile/screens/agenda_screen.dart';
import 'package:labflow_mobile/screens/home_screen.dart';
import 'agenda_test.dart' as agenda_fixture;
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
    h.server.handler = (request) {
      if (request.path == '/ordenes') {
        return Future.value(auth.json(listing.page([])));
      }
      if (request.path == '/agenda') {
        return Future.value(
          auth.json(
            agenda_fixture.agenda(
              from: request.queryParameters['desde'] as String? ?? '2026-12-01',
              to: request.queryParameters['hasta'] as String? ?? '2026-12-01',
            ),
          ),
        );
      }
      return null;
    };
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
    'Químico inicia en Órdenes y conserva su búsqueda al cambiar de pestaña',
    (tester) async {
      final h = await show(tester);
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.selectedIndex, 0);
      expect(
        bar.destinations.cast<NavigationDestination>().map(
          (item) => item.label,
        ),
        ['Órdenes', 'Agenda', 'Perfil'],
      );
      expect(
        h.server.requests.where((request) => request.path == '/pacientes'),
        isEmpty,
      );
      final search = find.byKey(const Key('orders-search'));
      await tester.enterText(search, 'María');
      await tester.pump(const Duration(milliseconds: 500));
      await pumpNetwork(tester);
      await tester.tap(tab('Perfil'));
      await tester.pump();
      expect(find.text('Cargando Perfil…'), findsOneWidget);
      expect(search, findsNothing);
      await tester.pump(const Duration(milliseconds: 1999));
      expect(find.byKey(loading), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byKey(loading), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Mi perfil'), findsOneWidget);
      await tester.tap(tab('Órdenes'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, 'María');
    },
  );

  testWidgets(
    'El Químico puede consultar las órdenes completadas desde Perfil',
    (tester) async {
      final h = await show(tester);
      h.server.handler = (request) => request.path == '/ordenes'
          ? Future.value(
              auth.json(
                listing.page([listing.order()..['estatus'] = 'completado']),
              ),
            )
          : null;
      expect(find.byKey(const Key('order-order-a')), findsNothing);
      await tester.tap(tab('Perfil'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      final history = find.widgetWithText(
        OutlinedButton,
        'Historial de órdenes',
      );
      await tester.ensureVisible(history);
      await tester.tap(history);
      await pumpNetwork(tester);

      expect(find.byKey(const Key('order-order-a')), findsOneWidget);
      expect(find.text('Completado'), findsOneWidget);
      expect(
        h.server.requests
            .lastWhere((r) => r.path == '/ordenes')
            .queryParameters,
        isNot(contains('pendientes_quimico')),
      );
    },
  );

  testWidgets('rapid changes load only the latest requested section', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(tab('Perfil'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(tab('Agenda'));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('Cargando Agenda…'), findsOneWidget);
    expect(find.text('Mi perfil'), findsNothing);
    await tester.pump(const Duration(milliseconds: 900));
    await pumpNetwork(tester);
    expect(find.byKey(loading), findsNothing);
    expect(find.byType(AgendaScreen), findsOneWidget);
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
      expect(find.byKey(const Key('orders-search')), findsNothing);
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
    await tester.tap(tab('Órdenes'));
    await tester.pump();
    expect(find.byKey(loading), findsNothing);
    await tester.tap(tab('Perfil'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(tab('Órdenes'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byKey(loading), findsNothing);
    expect(find.text('Mi perfil'), findsNothing);
    expect(find.byKey(const Key('orders-search')), findsOneWidget);
  });
}
