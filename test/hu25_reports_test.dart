import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/report_catalog.dart';
import 'package:labflow_mobile/screens/order_detail_screen.dart';
import 'package:labflow_mobile/screens/orders_screen.dart';
import 'package:labflow_mobile/screens/report_pdf_screen.dart';
import 'package:labflow_mobile/screens/report_versions_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/report_pdf_document.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'hu15_detail_test.dart' as detail;
import 'widget_network.dart';

const orderId = '10000000-0000-4000-8000-000000000118';
const reportId = '10000000-0000-4000-8000-000000000950';
final pdf = utf8.encode('%PDF-1.4\nReporte ficticio\n%%EOF');

Map<String, dynamic> catalog({
  String tenant = 'a',
  String status = 'disponible',
  bool version = true,
  bool electronicallySigned = false,
}) => {
  'data': {
    'orden_clinica_id': orderId,
    'tenant_id': tenant,
    'estado': status,
    'versiones': [
      if (version)
        <String, dynamic>{
          'id': reportId,
          'version': 1,
          'sha256': sha256.convert(pdf).toString(),
          'creado_at': '2026-10-16T15:10:00Z',
          'pdf_path': '/api/v1/reportes/$reportId/pdf',
          'tipo_firma': electronicallySigned ? 'electronica' : 'autografa',
          'estado_firma': electronicallySigned
              ? 'firmado'
              : 'pendiente_autografa',
        },
    ],
  },
};

void main() {
  for (final denied in [false, true]) {
    testWidgets(
      'HU-25.01 consulta desde el historial con acceso ${denied ? 'denegado' : 'vigente'}',
      (tester) async {
        final h = auth.Harness();
        await tester.runAsync(() => listing.ready(h));
        h.server.handler = (request) {
          if (request.path == '/ordenes') {
            return Future.value(auth.json(listing.page([listing.order()])));
          }
          if (request.path == '/ordenes/order-a/reportes') {
            if (denied) return Future.value(auth.json({'error': {}}, 403));
            final response = catalog();
            response['data']['orden_clinica_id'] = 'order-a';
            return Future.value(auth.json(response));
          }
          return detail.detailHandler(request);
        };
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OrdersScreen(controller: h.controller, history: true),
            ),
          ),
        );
        await pumpNetwork(tester);

        await tester.tap(find.text('Paciente ficticio a'));
        await pumpNetwork(tester);
        expect(find.byType(OrderDetailScreen), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Actualizar orden'),
          260,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const Key('order-capture')), findsOneWidget);
        expect(find.byKey(const Key('order-release')), findsNothing);
        expect(find.byKey(const Key('order-report-versions')), findsNothing);
        await tester.pageBack();
        await pumpNetwork(tester);

        await tester.tap(find.byKey(const Key('history-report-order-a')));
        await pumpNetwork(tester);
        expect(find.byType(ReportVersionsScreen), findsOneWidget);
        if (denied) {
          expect(
            find.text('No tienes permiso para realizar esta operación.'),
            findsOneWidget,
          );
        } else {
          expect(find.text('Versión 1'), findsOneWidget);
          expect(
            find.textContaining('Firma autógrafa pendiente'),
            findsOneWidget,
          );
        }
        expect(
          h.server.requests.where((r) => r.path.endsWith('/pdf')),
          isEmpty,
        );
      },
    );
  }

  test(
    'HU-25.04 la caché PDF no comparte documentos entre accesos o versiones',
    () {
      final version = ReportCatalog.fromResponse(
        catalog(),
        orderId: orderId,
        tenantId: 'a',
      ).versions.single;
      final scope = Object();
      final first = ReportPdfDocument(
        Uint8List.fromList(pdf),
        version: version,
        accessScope: scope,
      );
      final anotherAccess = ReportPdfDocument(
        Uint8List.fromList(pdf),
        version: version,
        accessScope: Object(),
      );
      final changedCatalog = catalog();
      changedCatalog['data']['versiones'][0]['sha256'] = 'a' * 64;
      final changedVersion = ReportCatalog.fromResponse(
        changedCatalog,
        orderId: orderId,
        tenantId: 'a',
      ).versions.single;
      final anotherVersion = ReportPdfDocument(
        Uint8List.fromList(pdf),
        version: changedVersion,
        accessScope: scope,
      );
      expect(
        first.resolveListenable(),
        isNot(same(anotherAccess.resolveListenable())),
      );
      expect(
        first.resolveListenable(),
        isNot(same(anotherVersion.resolveListenable())),
      );
      expect(first.autoDispose, isTrue);
    },
  );

  test(
    'HU-25.01 distingue liberado, generación y borrador sin inventar PDF',
    () {
      for (final state in ['pendiente', 'generando', 'borrador']) {
        final result = ReportCatalog.fromResponse(
          catalog(status: state, version: false),
          orderId: orderId,
          tenantId: 'a',
        );
        expect(result.versions, isEmpty);
        expect(result.status, isNot(ReportStatus.available));
      }
      expect(
        () => ReportCatalog.fromResponse(
          catalog(version: false),
          orderId: orderId,
          tenantId: 'a',
        ),
        throwsFormatException,
      );
    },
  );

  test('HU-25.01 rechaza tenant, orden, ruta y versiones incoherentes', () {
    final foreign = catalog(tenant: 'b');
    expect(
      () =>
          ReportCatalog.fromResponse(foreign, orderId: orderId, tenantId: 'a'),
      throwsFormatException,
    );
    final external = catalog();
    external['data']['versiones'][0]['pdf_path'] = 'https://storage.test/r.pdf';
    expect(
      () =>
          ReportCatalog.fromResponse(external, orderId: orderId, tenantId: 'a'),
      throwsFormatException,
    );
    final duplicate = catalog();
    duplicate['data']['versiones'].add(duplicate['data']['versiones'][0]);
    expect(
      () => ReportCatalog.fromResponse(
        duplicate,
        orderId: orderId,
        tenantId: 'a',
      ),
      throwsFormatException,
    );
  });

  test(
    'HU-25.02 descarga sólo el PDF de la versión validada por SHA-256',
    () async {
      final h = auth.Harness();
      await listing.ready(h);
      h.server.handler = (request) {
        if (request.path == '/ordenes/$orderId/reportes') {
          return Future.value(auth.json(catalog()));
        }
        if (request.path == '/reportes/$reportId/pdf') {
          return Future.value(
            ResponseBody.fromBytes(
              pdf,
              200,
              headers: {
                Headers.contentTypeHeader: ['application/pdf'],
              },
            ),
          );
        }
        return null;
      };
      final versions = await h.controller.labApi.reportCatalog(
        orderId,
        laboratoryId: 'a',
      );
      final result = await h.controller.labApi.authorizedReportPdf(
        orderId,
        versions.versions.single,
        laboratoryId: 'a',
      );
      expect(result, pdf);
      final requests = h.server.requests
          .where((r) => r.path.contains('reportes'))
          .toList();
      expect(requests.map((r) => r.path), [
        '/ordenes/$orderId/reportes',
        '/ordenes/$orderId/reportes',
        '/reportes/$reportId/pdf',
      ]);
      expect(requests.every((r) => r.headers['X-Tenant-Id'] == 'a'), true);
    },
  );

  test('HU-25.02 HTML, hash diferente y catálogo ajeno no abren PDF', () async {
    final h = auth.Harness();
    await listing.ready(h);
    final shown = ReportCatalog.fromResponse(
      catalog(),
      orderId: orderId,
      tenantId: 'a',
    ).versions.single;
    var response = catalog();
    var contentType = 'application/pdf';
    var body = pdf;
    h.server.handler = (request) {
      if (request.path == '/ordenes/$orderId/reportes') {
        return Future.value(auth.json(response));
      }
      if (request.path == '/reportes/$reportId/pdf') {
        return Future.value(
          ResponseBody.fromBytes(
            body,
            200,
            headers: {
              Headers.contentTypeHeader: [contentType],
            },
          ),
        );
      }
      return null;
    };
    response = catalog(tenant: 'b');
    await expectLater(
      h.controller.labApi.authorizedReportPdf(
        orderId,
        shown,
        laboratoryId: 'a',
      ),
      throwsA(isA<ApiException>()),
    );
    expect(h.server.requests.where((r) => r.path.endsWith('/pdf')), isEmpty);
    response = catalog();
    contentType = 'text/html';
    await expectLater(
      h.controller.labApi.authorizedReportPdf(
        orderId,
        shown,
        laboratoryId: 'a',
      ),
      throwsA(isA<ApiException>()),
    );
    contentType = 'application/pdf';
    body = utf8.encode('%PDF-1.4\nPDF diferente\n%%EOF');
    await expectLater(
      h.controller.labApi.authorizedReportPdf(
        orderId,
        shown,
        laboratoryId: 'a',
      ),
      throwsA(isA<ApiException>()),
    );
  });

  testWidgets(
    'HU-25.01 muestra estado y descarta datos al cambiar de laboratorio',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = (request) =>
          request.path == '/ordenes/$orderId/reportes'
          ? Future.value(auth.json(catalog()))
          : null;
      await tester.pumpWidget(
        MaterialApp(
          home: ReportVersionsScreen(
            controller: h.controller,
            orderId: orderId,
            orderFolio: 'ORD-25',
          ),
        ),
      );
      await pumpNetwork(tester);
      expect(find.text('Liberado'), findsOneWidget);
      expect(find.text('Versión 1'), findsOneWidget);
      await tester.runAsync(() => h.controller.selectLaboratory('b'));
      await pumpNetwork(tester);
      expect(find.text('Versión 1'), findsNothing);
      expect(
        find.text(
          'El laboratorio o la sesión cambió. Vuelve al listado para consultar.',
        ),
        findsOneWidget,
      );
    },
  );

  for (final state in ['pendiente', 'generando', 'fallido']) {
    testWidgets('HU-25.01 una versión $state se muestra sin habilitar PDF', (
      tester,
    ) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      final response = catalog(status: state);
      response['data']['versiones'][0]['estado_pdf'] = state;
      response['data']['versiones'][0]['sha256'] = null;
      response['data']['versiones'][0]['pdf_path'] = null;
      h.server.handler = (r) => r.path.endsWith('/reportes')
          ? Future.value(auth.json(response))
          : null;
      await tester.pumpWidget(
        MaterialApp(
          home: ReportVersionsScreen(
            controller: h.controller,
            orderId: orderId,
            orderFolio: 'ORD-FICTICIA',
          ),
        ),
      );
      await pumpNetwork(tester);
      final tile = tester.widget<ListTile>(
        find.byKey(const ValueKey('report-version-$reportId')),
      );
      expect(tile.onTap, isNull);
      await tester.tap(find.text('Versión 1'));
      await pumpNetwork(tester);
      expect(find.byType(ReportPdfScreen), findsNothing);
      expect(h.server.requests.where((r) => r.path.endsWith('/pdf')), isEmpty);
    });
  }

  testWidgets(
    'HU-25.04 invalida una descarga pendiente al cambiar laboratorio',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      final pending = Completer<ResponseBody>();
      h.server.handler = (request) =>
          request.path == '/ordenes/$orderId/reportes' ? pending.future : null;
      final version = ReportCatalog.fromResponse(
        catalog(),
        orderId: orderId,
        tenantId: 'a',
      ).versions.single;
      await tester.pumpWidget(
        MaterialApp(
          home: ReportPdfScreen(
            controller: h.controller,
            orderId: orderId,
            version: version,
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.runAsync(() => h.controller.selectLaboratory('b'));
      pending.complete(auth.json(catalog()));
      await pumpNetwork(tester);
      expect(find.text('Reporte · versión 1'), findsOneWidget);
      expect(
        find.text(
          'El laboratorio o la sesión cambió. Vuelve al listado para consultar.',
        ),
        findsOneWidget,
      );
      expect(
        h.server.requests.where((request) => request.path.endsWith('/pdf')),
        isEmpty,
      );
    },
  );

  testWidgets(
    'HU-25.04 volver al laboratorio anterior no revive un visor invalidado',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      final pending = Completer<ResponseBody>();
      h.server.handler = (request) =>
          request.path == '/ordenes/$orderId/reportes' ? pending.future : null;
      final version = ReportCatalog.fromResponse(
        catalog(),
        orderId: orderId,
        tenantId: 'a',
      ).versions.single;
      await tester.pumpWidget(
        MaterialApp(
          home: ReportPdfScreen(
            controller: h.controller,
            orderId: orderId,
            version: version,
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(() => h.controller.selectLaboratory('b'));
      await tester.runAsync(() => h.controller.selectLaboratory('a'));
      pending.complete(auth.json(catalog()));
      await pumpNetwork(tester);
      expect(tester.takeException(), isNull);
      expect(
        find.text(
          'El laboratorio o la sesión cambió. Vuelve al listado para consultar.',
        ),
        findsOneWidget,
      );
      expect(h.server.requests.where((r) => r.path.endsWith('/pdf')), isEmpty);
    },
  );

  testWidgets(
    'HU-25.04 un PDF vencido permite revalidar acceso sin conservar URL',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      var downloads = 0;
      h.server.handler = (request) {
        if (request.path == '/ordenes/$orderId/reportes') {
          return Future.value(auth.json(catalog()));
        }
        if (request.path == '/reportes/$reportId/pdf') {
          return Future.value(
            auth.json({'error': {}}, ++downloads == 1 ? 410 : 403),
          );
        }
        return null;
      };
      final version = ReportCatalog.fromResponse(
        catalog(),
        orderId: orderId,
        tenantId: 'a',
      ).versions.single;
      await tester.pumpWidget(
        MaterialApp(
          home: ReportPdfScreen(
            controller: h.controller,
            orderId: orderId,
            version: version,
          ),
        ),
      );
      await pumpNetwork(tester);
      expect(
        find.text('El acceso al PDF venció. Solicita nuevo acceso.'),
        findsOneWidget,
      );
      expect(h.controller.authenticated, isTrue);
      await tester.tap(find.text('Solicitar nuevo acceso'));
      await pumpNetwork(tester);
      expect(downloads, 2);
      expect(
        h.server.requests.where((r) => r.path.endsWith('/reportes')),
        hasLength(2),
      );
      expect(
        find.text('No tienes permiso para realizar esta operación.'),
        findsOneWidget,
      );
    },
  );
}
