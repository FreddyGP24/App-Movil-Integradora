import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/screens/capture_results_screen.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as work;
import 'hu18_draft_test.dart' as draft;
import 'widget_network.dart';

void main() {
  testWidgets('HU-22 confirma el borrador firmado desde la captura móvil', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 1120);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final h = auth.Harness();
    await tester.runAsync(() => work.ready(h));
    final saves = draft.DraftServer()
      ..fieldTypes = {
        1: ['numero'],
      };
    final signed = <Map<String, dynamic>>[];
    Future<ResponseBody> respond(RequestOptions request) async {
      if (request.path.endsWith('/borrador')) return saves.respond(request);
      if (request.path.endsWith('/liberacion') && request.method == 'GET') {
        return auth.json({
          'data': {
            'orden_clinica_id': 'order-a',
            'tenant_id': 'a',
            'paciente_id': 'patient-a',
            'folio': 'ORD-000001',
            'paciente': 'Paciente ficticio',
            'paciente_folio': 'PAC-000001',
            'responsable': {'nombre': 'Química ficticia', 'cedula': 'QA-22'},
            'firmas_disponibles': ['electronica', 'autografa'],
            'version_liberada': null,
            'identidad_token': 'revision-firmada',
            'bloqueos': [],
            'estudios': [
              {
                'nombre': 'Estudio de otra muestra de la orden',
                'muestras': [
                  {
                    'codigo_barras': 'SEGUNDA-MUESTRA',
                    'recipiente': 'Tubo 2',
                    'estatus': 'procesada',
                  },
                ],
                'resultados': [
                  {
                    'nombre': 'Parámetro ficticio',
                    'valor': '120',
                    'unidad': 'mg/dL',
                    'referencia': '80 a 100',
                    'advertencia': 'Verifica la lectura antes de firmar.',
                  },
                ],
              },
            ],
          },
        });
      }
      signed.add(Map<String, dynamic>.from(request.data as Map));
      if (signed.length == 1) {
        throw DioException(
          requestOptions: request,
          type: DioExceptionType.receiveTimeout,
        );
      }
      return auth.json({
        'data': {'orden_clinica_id': 'order-a', 'tenant_id': 'a', 'version': 1},
      });
    }

    h.server.handler = (request) =>
        request.path.endsWith('/borrador') ||
            request.path.endsWith('/liberacion')
        ? respond(request)
        : null;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => CaptureResultsScreen(
                    controller: h.controller,
                    target: draft.target,
                  ),
                ),
              ),
              child: const Text('Abrir captura'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir captura'));
    await pumpNetwork(tester);
    final releaseEntry = find.byKey(const Key('draft-release'));
    expect(releaseEntry, findsNothing);

    Future<void> tapCaptureAction(Key key) async {
      await tester.pump();
      final button = find.byKey(key);
      await tester.scrollUntilVisible(
        button,
        300,
        scrollable: find
            .descendant(
              of: find.byType(CaptureResultsScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(button);
      await pumpNetwork(tester);
    }

    await tester.enterText(find.byType(TextFormField).first, '120');
    await tapCaptureAction(const Key('draft-review'));
    expect(releaseEntry, findsNothing);
    await tapCaptureAction(const Key('draft-confirm'));
    await tapCaptureAction(const Key('draft-save'));
    expect(saves.revision, 1);
    await tapCaptureAction(const Key('draft-release'));

    expect(find.textContaining('SEGUNDA-MUESTRA'), findsOneWidget);
    expect(find.textContaining('120 mg/dL'), findsOneWidget);
    expect(
      find.text('Responsable Química ficticia · Cédula QA-22'),
      findsOneWidget,
    );
    final selector = find.byKey(const Key('release-signature'));
    await tester.ensureVisible(selector);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    expect(find.text('Autógrafa en el reporte impreso'), findsOneWidget);
    await tester.tap(find.text('Firma personal electrónica'));
    await tester.pumpAndSettle();

    final preview = find.byKey(const Key('release-preview'));
    await tester.ensureVisible(preview);
    await tester.tap(find.text('Previsualizar informe'));
    await tester.pumpAndSettle();
    expect(find.text('Vista previa del informe'), findsOneWidget);
    expect(find.text('Parámetro ficticio · 120 mg/dL'), findsOneWidget);
    await tester.tap(find.text('Previsualizar informe'));
    await tester.pumpAndSettle();

    final submit = find.byKey(const Key('release-submit'));
    await tester.ensureVisible(submit);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.tap(find.byKey(const Key('release-identity')));
    await tester.pump();
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.tap(find.byKey(const Key('release-warnings')));
    await tester.pump();
    await tester.tap(submit);
    await pumpNetwork(tester);

    expect(find.text('Reintentar liberación'), findsOneWidget);
    expect(signed.single, {
      'identidad_token': 'revision-firmada',
      'confirmar_identidad': true,
      'tipo_firma': 'electronica',
      'confirmar_advertencias': true,
    });
    await tester.tap(submit);
    await pumpNetwork(tester);

    expect(signed, hasLength(2));
    expect(signed.last, signed.first);
    expect(find.textContaining('Versión 1 liberada'), findsOneWidget);
  });
}
