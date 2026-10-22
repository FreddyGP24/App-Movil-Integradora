import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/report_catalog.dart';
import 'package:labflow_mobile/screens/report_pdf_screen.dart';
import 'package:labflow_mobile/screens/report_versions_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'widget_network.dart';

const orderId = '10000000-0000-4000-8000-000000000118';
const reportId = '10000000-0000-4000-8000-000000000950';
final pdf = utf8.encode('%PDF-1.4\nReporte ficticio\n%%EOF');

Map<String, dynamic> catalog({
  String tenant = 'a',
  String status = 'disponible',
  bool version = true,
}) => {
  'data': {
    'orden_clinica_id': orderId,
    'tenant_id': tenant,
    'estado': status,
    'versiones': [
      if (version)
        {
          'id': reportId,
          'version': 1,
          'sha256': sha256.convert(pdf).toString(),
          'creado_at': '2026-10-16T15:10:00Z',
          'pdf_path': '/api/v1/reportes/$reportId/pdf',
          'tipo_firma': 'autografa',
          'estado_firma': 'pendiente_autografa',
        },
    ],
  },
};

void main() {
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
}
