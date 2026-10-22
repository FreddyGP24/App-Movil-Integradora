import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/screens/order_detail_screen.dart';
import 'package:labflow_mobile/screens/orders_screen.dart';
import 'package:labflow_mobile/screens/sample_detail_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'hu15_detail_test.dart' as detail;
import 'widget_network.dart';

Future<void> ioTurn(WidgetTester tester) => tester.runAsync(
  () => Future<void>.delayed(const Duration(milliseconds: 50)),
);

void main() {
  testWidgets(
    'HU-15.04 otra cuenta no reutiliza el detalle de la cuenta anterior',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = detail.detailHandler;
      await tester.pumpWidget(
        MaterialApp(
          home: OrderDetailScreen(controller: h.controller, orderId: 'order-a'),
        ),
      );
      await pumpNetwork(tester);
      expect(find.text('Paciente ficticio a'), findsOneWidget);
      final queryCount = h.server.requests
          .where((request) => request.path.startsWith('/ordenes/'))
          .length;
      h.server.handler = (request) {
        if (request.path == '/auth/login') {
          final data = auth.context(token: 'token-otra-cuenta', lab: 'a');
          data['cuenta']['id'] = 'otra-cuenta';
          return Future.value(auth.json({'data': data}));
        }
        return detail.detailHandler(request);
      };
      await tester.runAsync(
        () => h.controller.login(
          email: 'otra@example.test',
          password: 'ficticia',
        ),
      );
      await pumpNetwork(tester);
      expect(find.text('Paciente ficticio a'), findsNothing);
      expect(
        find.text(
          'El laboratorio o la sesión cambió. Vuelve al listado para consultar.',
        ),
        findsOneWidget,
      );
      expect(
        h.server.requests
            .where((request) => request.path.startsWith('/ordenes/'))
            .length,
        queryCount,
      );
    },
  );

  testWidgets('HU-15.04 distingue carga, vacío y error y permite reintentar', (
    tester,
  ) async {
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    final initial = Completer<ResponseBody>();
    var attempts = 0;
    h.server.handler = (request) {
      if (request.path != '/ordenes') return null;
      attempts++;
      if (attempts == 1) return initial.future;
      if (attempts == 2) {
        return Future.value(
          auth.json({
            'error': {'mensaje': 'diagnostico privado ficticio'},
          }, 503),
        );
      }
      return Future.value(auth.json(listing.page([listing.order()])));
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: OrdersScreen(controller: h.controller)),
      ),
    );
    await ioTurn(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Sin órdenes'), findsNothing);
    await tester.runAsync(() async {
      initial.complete(auth.json(listing.page([])));
    });
    await pumpNetwork(tester);
    expect(find.text('Sin órdenes'), findsOneWidget);
    await tester.tap(find.byTooltip('Actualizar órdenes'));
    await pumpNetwork(tester);
    expect(find.text('Sin órdenes'), findsNothing);
    expect(
      find.text(
        'El servidor no está disponible temporalmente. Intenta más tarde.',
      ),
      findsOneWidget,
    );
    expect(find.text('diagnostico privado ficticio'), findsNothing);
    await tester.tap(find.text('Reintentar'));
    await pumpNetwork(tester);
    expect(find.text('Paciente ficticio a'), findsOneWidget);
    expect(attempts, 3);
    expect(h.controller.activeTenantId, 'a');
  });

  testWidgets('HU-15.04 una búsqueda anterior no reemplaza la más reciente', (
    tester,
  ) async {
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    final old = Completer<ResponseBody>();
    h.server.handler = (request) {
      if (request.path != '/ordenes') return null;
      if (request.queryParameters['q'] == 'anterior') return old.future;
      final item = listing.order(
        folio: request.queryParameters['q'] == 'nuevo'
            ? 'ORD-NUEVA'
            : 'ORD-INICIAL',
      );
      return Future.value(auth.json(listing.page([item])));
    };
    await listing.showOrders(tester, h);
    await tester.enterText(find.byKey(const Key('orders-search')), 'anterior');
    await tester.pump(const Duration(milliseconds: 450));
    await ioTurn(tester);
    await tester.enterText(find.byKey(const Key('orders-search')), 'nuevo');
    await tester.pump(const Duration(milliseconds: 450));
    await pumpNetwork(tester);
    expect(find.textContaining('ORD-NUEVA'), findsOneWidget);
    await tester.runAsync(() async {
      old.complete(
        auth.json(listing.page([listing.order(folio: 'ORD-ANTERIOR')])),
      );
    });
    await pumpNetwork(tester);
    expect(find.textContaining('ORD-NUEVA'), findsOneWidget);
    expect(find.textContaining('ORD-ANTERIOR'), findsNothing);
  });

  testWidgets(
    'HU-15.04 un cambio de laboratorio rechazado recupera el mismo detalle',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = (request) {
        if (request.path == '/auth/tenant') {
          return Future.value(
            auth.json({
              'error': {'codigo': 'SIN_PERMISO'},
            }, 403),
          );
        }
        return detail.detailHandler(request);
      };
      await tester.pumpWidget(
        MaterialApp(
          home: OrderDetailScreen(controller: h.controller, orderId: 'order-a'),
        ),
      );
      await pumpNetwork(tester);
      await tester.runAsync(
        () => expectLater(
          h.controller.selectLaboratory('b'),
          throwsA(isA<ApiException>()),
        ),
      );
      await pumpNetwork(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Paciente ficticio a'), findsOneWidget);
      expect(h.controller.activeTenantId, 'a');
    },
  );

  testWidgets(
    'HU-15.04 un cambio rechazado recupera el listado y conserva su búsqueda',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = (request) {
        if (request.path == '/auth/tenant') {
          return Future.value(
            auth.json({
              'error': {'codigo': 'SIN_PERMISO'},
            }, 403),
          );
        }
        return detail.detailHandler(request);
      };
      await listing.showOrders(tester, h);
      await tester.enterText(
        find.byKey(const Key('orders-search')),
        'Paciente',
      );
      await tester.pump(const Duration(milliseconds: 450));
      await pumpNetwork(tester);
      await tester.runAsync(
        () => expectLater(
          h.controller.selectLaboratory('b'),
          throwsA(isA<ApiException>()),
        ),
      );
      await pumpNetwork(tester);
      expect(find.text('Paciente ficticio a'), findsOneWidget);
      final requests = h.server.requests
          .where((request) => request.path == '/ordenes')
          .toList();
      expect(requests.last.queryParameters['q'], 'Paciente');
      expect(requests.length, 3);
    },
  );

  testWidgets(
    'HU-15.04 reintenta sin conexión con la misma orden y el mismo paciente',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      var offline = true;
      h.server.handler = (request) {
        if (offline && request.path == '/ordenes/order-a') {
          return Future.error(
            DioException.connectionError(
              requestOptions: request,
              reason: 'diagnostico privado ficticio',
            ),
          );
        }
        return detail.detailHandler(request);
      };
      await tester.pumpWidget(
        MaterialApp(
          home: OrderDetailScreen(controller: h.controller, orderId: 'order-a'),
        ),
      );
      await pumpNetwork(tester);
      expect(
        find.text('No fue posible comunicarse con el servidor.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('order-patient')), findsNothing);
      offline = false;
      await tester.tap(find.text('Reintentar'));
      await pumpNetwork(tester);
      expect(find.text('Paciente ficticio a'), findsOneWidget);
      expect(
        h.server.requests
            .where((request) => request.path == '/ordenes/order-a')
            .length,
        2,
      );
      expect(
        h.server.requests
            .where((request) => request.path.startsWith('/ordenes/'))
            .every((request) => request.headers['X-Tenant-Id'] == 'a'),
        true,
      );
    },
  );

  testWidgets('HU-15.04 salir de la ruta descarta una respuesta tardía', (
    tester,
  ) async {
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    final gate = Completer<void>();
    h.server.handler = (request) {
      if (!request.path.startsWith('/ordenes/')) return null;
      return gate.future.then(
        (_) => auth.json(
          request.path.endsWith('/muestras')
              ? detail.samplesResponse()
              : detail.detailResponse(),
        ),
      );
    };
    await tester.pumpWidget(
      MaterialApp(
        home: OrderDetailScreen(controller: h.controller, orderId: 'order-a'),
      ),
    );
    await ioTurn(tester);
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.runAsync(() async {
      gate.complete();
    });
    await pumpNetwork(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('order-patient')), findsNothing);
  });

  testWidgets(
    'HU-15.04 cambiar la muestra de la ruta oculta la anterior mientras consulta',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = detail.detailHandler;
      await tester.pumpWidget(
        MaterialApp(
          home: SampleDetailScreen(
            controller: h.controller,
            orderId: 'order-a',
            sampleId: 'sample-1',
          ),
        ),
      );
      await pumpNetwork(tester);
      expect(find.text('M-RECIPIENTE-1'), findsOneWidget);
      final gate = Completer<void>();
      h.server.handler = (request) {
        if (!request.path.startsWith('/ordenes/')) return null;
        return gate.future.then(
          (_) => auth.json(
            request.path.endsWith('/muestras')
                ? detail.samplesResponse()
                : detail.detailResponse(),
          ),
        );
      };
      await tester.pumpWidget(
        MaterialApp(
          home: SampleDetailScreen(
            controller: h.controller,
            orderId: 'order-a',
            sampleId: 'sample-2',
          ),
        ),
      );
      await ioTurn(tester);
      expect(find.text('M-RECIPIENTE-1'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.runAsync(() async {
        gate.complete();
      });
      await pumpNetwork(tester);
      expect(find.text('M-RECIPIENTE-2'), findsOneWidget);
      expect(find.text('M-RECIPIENTE-1'), findsNothing);
    },
  );
}
