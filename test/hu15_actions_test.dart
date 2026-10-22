import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/order_consultation.dart';
import 'package:labflow_mobile/screens/order_detail_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/order_actions.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'hu15_detail_test.dart' as detail;
import 'widget_network.dart';

void largeView(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<OrderConsultation> shown(auth.Harness h) =>
    h.controller.labApi.orderConsultation('order-a', laboratoryId: 'a');

void main() {
  test('HU-15.05 acciones ausentes o malformadas no habilitan captura', () {
    final without = detail.detailResponse()..remove('meta');
    final parsed = OrderConsultation.fromResponses(
      without,
      detail.samplesResponse(),
      laboratoryId: 'a',
      orderId: 'order-a',
    );
    expect(parsed.actions.capture, false);
    expect(parsed.actions.reports, false);
    final malformed = detail.detailResponse();
    malformed['meta'] = {
      'acciones': {'consultar': true, 'capturar': 'true', 'reportes': false},
    };
    expect(
      () => OrderConsultation.fromResponses(
        malformed,
        detail.samplesResponse(),
        laboratoryId: 'a',
        orderId: 'order-a',
      ),
      throwsFormatException,
    );
  });

  test(
    'HU-15.05 recepción no abre captura aun con bandera manipulada',
    () async {
      final h = auth.Harness();
      h.server.handler = (request) {
        if (request.path == '/auth/tenant') {
          final data = auth.context(token: 'token-recepcion', lab: 'a');
          data['laboratorios'][0]['rol'] = 'RECEPCION';
          return Future.value(auth.json({'data': data}));
        }
        return null;
      };
      await h.login();
      await h.controller.selectLaboratory('a');
      h.server.handler = detail.detailHandler;
      final order = await shown(h);
      expect(order.actions.capture, true); // Simula una bandera forjada.
      final before = h.server.requests.length;
      var launched = false;
      final service = OrderActionService(
        apiBaseUrl: 'https://fixture.test/api/v1',
        launch: (_) async {
          launched = true;
          return true;
        },
      );
      await expectLater(
        service.execute(
          controller: h.controller,
          shownOrder: order,
          action: OrderAction.capture,
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
      expect(h.server.requests.length, before);
      expect(launched, false);
    },
  );

  test(
    'HU-15.05 revalida bandera y abre sólo URL web sin credenciales',
    () async {
      final h = auth.Harness();
      await listing.ready(h);
      h.server.handler = detail.detailHandler;
      final order = await shown(h);
      final opened = <Uri>[];
      final service = OrderActionService(
        apiBaseUrl: 'https://fixture.test/api/v1',
        launch: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      await service.execute(
        controller: h.controller,
        shownOrder: order,
        action: OrderAction.capture,
      );
      expect(
        opened.single.toString(),
        'https://fixture.test/orders/order-a/capture',
      );
      expect(opened.single.toString(), isNot(contains('token-a')));
      expect(opened.single.query, isEmpty);
      expect(opened.single.fragment, isEmpty);
      final requests = h.server.requests.where(
        (r) => r.path == '/ordenes/order-a',
      );
      expect(requests.length, 2);

      h.server.handler = (request) {
        if (request.path == '/ordenes/order-a') {
          final response = detail.detailResponse();
          response['meta']['acciones']['capturar'] = false;
          return Future.value(auth.json(response));
        }
        return detail.detailHandler(request);
      };
      await expectLater(
        service.execute(
          controller: h.controller,
          shownOrder: order,
          action: OrderAction.capture,
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
      expect(opened.length, 1);
    },
  );

  test(
    'HU-15.05 reporte requiere versión disponible y conserva el origen',
    () async {
      final h = auth.Harness();
      await listing.ready(h);
      h.server.handler = detail.detailHandler;
      final noReport = await shown(h);
      final opened = <Uri>[];
      final service = OrderActionService(
        apiBaseUrl: 'https://fixture.test/api/v1',
        launch: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      await expectLater(
        service.execute(
          controller: h.controller,
          shownOrder: noReport,
          action: OrderAction.report,
        ),
        throwsA(isA<ApiException>()),
      );
      h.server.handler = (request) {
        if (request.path == '/ordenes/order-a') {
          final response = detail.detailResponse();
          response['meta']['acciones']['reportes'] = true;
          return Future.value(auth.json(response));
        }
        return detail.detailHandler(request);
      };
      final available = await shown(h);
      await service.execute(
        controller: h.controller,
        shownOrder: available,
        action: OrderAction.report,
      );
      expect(
        opened.single.toString(),
        'https://fixture.test/orders/order-a/report',
      );
    },
  );

  test(
    'HU-15.05 cambiar de laboratorio durante la comprobación no abre la web',
    () async {
      final h = auth.Harness();
      await listing.ready(h);
      h.server.handler = detail.detailHandler;
      final order = await shown(h);
      final started = Completer<void>();
      final held = Completer<ResponseBody>();
      h.server.handler = (request) {
        if (request.path == '/ordenes/order-a') {
          if (!started.isCompleted) started.complete();
          return held.future;
        }
        return detail.detailHandler(request);
      };
      var launched = false;
      final service = OrderActionService(
        apiBaseUrl: 'https://fixture.test/api/v1',
        launch: (_) async {
          launched = true;
          return true;
        },
      );
      final pending = service.execute(
        controller: h.controller,
        shownOrder: order,
        action: OrderAction.capture,
      );
      await started.future;
      h.controller.chooseLaboratory();
      held.complete(auth.json(detail.detailResponse()));
      await expectLater(pending, throwsA(isA<ApiException>()));
      expect(launched, false);
    },
  );

  testWidgets('HU-15.05 recepción consulta y abre sólo un reporte autorizado', (
    tester,
  ) async {
    largeView(tester);
    final h = auth.Harness();
    h.server.handler = (request) {
      if (request.path == '/auth/tenant') {
        final data = auth.context(token: 'token-recepcion', lab: 'a');
        data['laboratorios'][0]['rol'] = 'RECEPCION';
        return Future.value(auth.json({'data': data}));
      }
      return null;
    };
    await tester.runAsync(h.login);
    await tester.runAsync(() => h.controller.selectLaboratory('a'));
    h.server.handler = (request) {
      if (request.path == '/ordenes/order-a') {
        final response = detail.detailResponse();
        response['meta']['acciones']['reportes'] = true;
        return Future.value(auth.json(response));
      }
      return detail.detailHandler(request);
    };
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: OrderDetailScreen(
          controller: h.controller,
          orderId: 'order-a',
          actionService: OrderActionService(
            apiBaseUrl: 'https://fixture.test/api/v1',
            launch: (uri) async {
              opened.add(uri);
              return true;
            },
          ),
        ),
      ),
    );
    await pumpNetwork(tester);
    expect(find.text('Paciente ficticio a'), findsOneWidget);
    expect(find.text('Capturar resultados'), findsNothing);
    expect(find.text('Abrir reporte'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('order-report')));
    await tester.tap(find.byKey(const Key('order-report')));
    await pumpNetwork(tester);
    expect(opened.single.path, '/orders/order-a/report');
  });

  testWidgets(
    'HU-15.05 la pantalla ofrece captura al químico, no al cambiar permisos',
    (tester) async {
      largeView(tester);
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = detail.detailHandler;
      final opened = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          home: OrderDetailScreen(
            controller: h.controller,
            orderId: 'order-a',
            actionService: OrderActionService(
              apiBaseUrl: 'https://fixture.test/api/v1',
              launch: (uri) async {
                opened.add(uri);
                return true;
              },
            ),
          ),
        ),
      );
      await pumpNetwork(tester);
      expect(find.text('Capturar resultados'), findsOneWidget);
      expect(find.text('Abrir reporte'), findsNothing);
      await tester.tap(find.byKey(const Key('order-capture')));
      await pumpNetwork(tester);
      expect(opened.single.path, '/orders/order-a/capture');

      final hold = Completer<ResponseBody>();
      h.server.handler = (request) {
        if (request.path == '/ordenes/order-a') return hold.future;
        return detail.detailHandler(request);
      };
      await tester.tap(find.byKey(const Key('order-capture')));
      await tester.pump();
      expect(find.text('Comprobando permisos…'), findsOneWidget);
      expect(opened.length, 1);
      hold.complete(
        auth.json(
          detail.detailResponse()..['meta']['acciones']['capturar'] = false,
        ),
      );
      await pumpNetwork(tester);
      expect(opened.length, 1);
      expect(find.textContaining('permisos cambiaron'), findsOneWidget);
    },
  );
}
