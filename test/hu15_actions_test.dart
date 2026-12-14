import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/order_consultation.dart';
import 'package:labflow_mobile/models/models.dart';
import 'package:labflow_mobile/screens/capture_results_screen.dart';
import 'package:labflow_mobile/screens/order_detail_screen.dart';
import 'package:labflow_mobile/screens/report_versions_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/order_actions.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'hu15_detail_test.dart' as detail;
import 'hu18_draft_test.dart' as draft;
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
      await listing.ready(h);
      h.server.handler = detail.detailHandler;
      final order = await shown(h);
      expect(order.actions.capture, true); // Simula una bandera forjada.
      h.controller.user = UserProfile(
        id: 'account',
        name: 'Cuenta ficticia',
        email: 'qa@example.test',
        role: 'RECEPCION',
        laboratory: 'Laboratorio A',
        hasDigitalSignature: false,
      );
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

  testWidgets(
    'HU-15.05 el químico abre las versiones del reporte dentro de la app para una orden completada',
    (tester) async {
      largeView(tester);
      final h = auth.Harness();
      await tester.runAsync(h.login);
      await tester.runAsync(() => h.controller.selectLaboratory('a'));
      h.server.handler = (request) {
        if (request.path == '/ordenes/order-a') {
          final response = detail.detailResponse();
          response['data']['estatus'] = 'completado';
          response['meta']['acciones']['reportes'] = true;
          response['meta']['acciones']['capturar'] = false;
          return Future.value(auth.json(response));
        }
        if (request.path == '/ordenes/order-a/muestras') {
          final response = detail.samplesResponse();
          response['data']['orden']['estado'] = 'completado';
          return Future.value(auth.json(response));
        }
        if (request.path == '/ordenes/order-a/reportes') {
          return Future.value(
            auth.json({
              'data': {
                'orden_clinica_id': 'order-a',
                'tenant_id': 'a',
                'estado': 'generando',
                'versiones': [],
              },
            }),
          );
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
      expect(find.text('Abrir reporte'), findsNothing);
      expect(find.text('Actualizar orden'), findsOneWidget);
      final report = find.byKey(const Key('order-report-versions'));
      await tester.ensureVisible(report);
      await tester.tap(report);
      await pumpNetwork(tester);
      expect(find.byType(ReportVersionsScreen), findsOneWidget);
      expect(find.text('Estado del reporte'), findsOneWidget);
      expect(opened, isEmpty);
    },
  );

  testWidgets(
    'la orden elige entre varios recipientes y vuelve a comprobar los permisos',
    (tester) async {
      largeView(tester);
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = detail.detailHandler;
      final opened = <Uri>[];
      final captured = <OrderWorkTarget>[];
      await tester.pumpWidget(
        MaterialApp(
          home: OrderDetailScreen(
            controller: h.controller,
            orderId: 'order-a',
            onCapture: captured.add,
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
      expect(find.text('Elige el recipiente'), findsOneWidget);
      expect(find.byKey(const Key('capture-sample-sample-1')), findsOneWidget);
      expect(captured, isEmpty);
      await tester.tap(find.text('Cancelar'));
      await pumpNetwork(tester);
      expect(captured, isEmpty);

      final second = find.byKey(const Key('capture-sample-sample-2'));
      await tester.tap(find.byKey(const Key('order-capture')));
      await pumpNetwork(tester);
      await tester.tap(second);
      await pumpNetwork(tester);
      expect(opened, isEmpty);
      expect(captured.single.sampleId, 'sample-2');
      expect(captured.single.sampleCode, 'M-RECIPIENTE-2');
      expect(captured.single.detailIds, ['detail-2']);

      final hold = Completer<ResponseBody>();
      h.server.handler = (request) {
        if (request.path == '/ordenes/order-a') return hold.future;
        return detail.detailHandler(request);
      };
      await tester.tap(find.byKey(const Key('order-capture')));
      await tester.pumpAndSettle();
      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(find.text('Comprobando permisos…'), findsOneWidget);
      expect(captured, hasLength(1));
      hold.complete(
        auth.json(
          detail.detailResponse()..['meta']['acciones']['capturar'] = false,
        ),
      );
      await pumpNetwork(tester);
      expect(opened, isEmpty);
      expect(captured, hasLength(1));
      expect(find.textContaining('permisos cambiaron'), findsOneWidget);
    },
  );

  for (final sharedStudy in [false, true]) {
    testWidgets(
      sharedStudy
          ? 'abre la toma elegida cuando dos recipientes pertenecen al mismo estudio'
          : 'con un solo recipiente la orden abre la captura nativa directamente',
      (tester) async {
        largeView(tester);
        final h = auth.Harness();
        await tester.runAsync(() => listing.ready(h));
        final sampleNumber = sharedStudy ? 2 : 1;
        h.server.handler = (request) {
          if (request.path == '/ordenes/order-a/muestras') {
            final response = detail.samplesResponse();
            final samples = response['data']['muestras'] as List;
            samples[0]['estado'] = 'recibida';
            if (sharedStudy) {
              samples[1]['estado'] = 'recibida';
              final first = Map<String, dynamic>.from(
                samples[0]['estudios'][0] as Map,
              );
              samples[0]['estudios'] = [
                {...first, 'requisito_indice': 0},
              ];
              samples[1]['estudios'] = [
                {...first, 'requisito_indice': 1},
              ];
            } else {
              samples.removeLast();
            }
            return Future.value(auth.json(response));
          }
          if (request.path == '/ordenes/order-a/borrador') {
            final response = draft.draftResponse();
            final studies = (response['data']['estudios'] as List)
                .map((study) => Map<String, dynamic>.from(study as Map))
                .toList();
            if (sharedStudy) {
              studies.first['muestras'] = [
                studies.first['muestra'],
                studies.last['muestra'],
              ];
            }
            studies.last['muestra'] = null;
            response['data']['estudios'] = studies;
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
                launch: (uri) async {
                  opened.add(uri);
                  return true;
                },
              ),
            ),
          ),
        );
        await pumpNetwork(tester);
        await tester.tap(find.byKey(const Key('order-capture')));
        await pumpNetwork(tester);
        if (sharedStudy) {
          expect(find.text('Elige el recipiente'), findsOneWidget);
          await tester.tap(
            find.byKey(ValueKey('capture-sample-sample-$sampleNumber')),
          );
          await pumpNetwork(tester);
        } else {
          expect(find.text('Elige el recipiente'), findsNothing);
        }

        final screen = tester.widget<CaptureResultsScreen>(
          find.byType(CaptureResultsScreen),
        );
        expect(screen.target.sampleId, 'sample-$sampleNumber');
        expect(screen.target.detailIds, ['detail-1']);
        expect(
          find.textContaining('M-RECIPIENTE-$sampleNumber'),
          findsOneWidget,
        );
        expect(find.text('Estudio conservado 1'), findsOneWidget);
        expect(
          find.text('Capturar valores numéricos desde foto con IA'),
          sharedStudy ? findsNothing : findsOneWidget,
        );
        expect(opened, isEmpty);
      },
    );
  }
}
