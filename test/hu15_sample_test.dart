import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/order_consultation.dart';
import 'package:labflow_mobile/screens/order_detail_screen.dart';
import 'package:labflow_mobile/screens/sample_detail_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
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

void main() {
  testWidgets(
    'HU-15.03 el segundo recipiente abre sólo sus estudios y conserva la identidad',
    (tester) async {
      largeView(tester);
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = detail.detailHandler;
      await tester.pumpWidget(
        MaterialApp(
          home: OrderDetailScreen(controller: h.controller, orderId: 'order-a'),
        ),
      );
      await pumpNetwork(tester);
      expect(find.text('M-RECIPIENTE-1'), findsOneWidget);
      expect(find.text('M-RECIPIENTE-2'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sample-sample-2')));
      await pumpNetwork(tester);
      expect(find.text('Detalle de la muestra'), findsOneWidget);
      expect(find.text('M-RECIPIENTE-2'), findsOneWidget);
      expect(find.text('M-RECIPIENTE-1'), findsNothing);
      expect(find.text('Hemograma conservado'), findsOneWidget);
      expect(find.text('Glucosa conservada'), findsNothing);
      expect(find.text('Paciente ficticio a'), findsOneWidget);
      expect(find.text('Sin toma registrada'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('HU-15.03 entrega el contexto validado a escaneo y captura', (
    tester,
  ) async {
    largeView(tester);
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    h.server.handler = detail.detailHandler;
    final captured = <OrderWorkTarget>[];
    final scanned = <OrderWorkTarget>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SampleDetailScreen(
          controller: h.controller,
          orderId: 'order-a',
          sampleId: 'sample-2',
          onCapture: captured.add,
          onScan: scanned.add,
        ),
      ),
    );
    await pumpNetwork(tester);
    await tester.tap(find.byKey(const Key('sample-scan')));
    await pumpNetwork(tester);
    await tester.tap(find.byKey(const Key('sample-capture')));
    await pumpNetwork(tester);
    expect(scanned.single.sampleCode, 'M-RECIPIENTE-2');
    expect(captured.single.laboratoryId, 'a');
    expect(captured.single.orderId, 'order-a');
    expect(captured.single.patientId, 'patient-a');
    expect(captured.single.sampleId, 'sample-2');
    expect(captured.single.detailIds, ['detail-2']);
    expect(() => captured.single.detailIds.add('otro'), throwsUnsupportedError);
  });

  test(
    'HU-15.03 un ID de muestra ajeno nunca selecciona el primer recipiente',
    () async {
      final h = auth.Harness();
      await listing.ready(h);
      h.server.handler = detail.detailHandler;
      await expectLater(
        h.controller.labApi.sampleConsultation(
          'order-a',
          'muestra-ajena',
          laboratoryId: 'a',
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.statusCode,
            'status',
            404,
          ),
        ),
      );
    },
  );

  testWidgets('HU-15.03 un ID desconocido no muestra datos de otra muestra', (
    tester,
  ) async {
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    h.server.handler = detail.detailHandler;
    await tester.pumpWidget(
      MaterialApp(
        home: SampleDetailScreen(
          controller: h.controller,
          orderId: 'order-a',
          sampleId: 'muestra-ajena',
        ),
      ),
    );
    await pumpNetwork(tester);
    expect(find.byKey(const Key('sample-patient')), findsNothing);
    expect(find.byKey(const Key('sample-code')), findsNothing);
    expect(
      find.text('No se encontró la muestra en esta orden.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'HU-15.03 conserva el rechazo y no ofrece captura del recipiente no vigente',
    (tester) async {
      largeView(tester);
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = (request) {
        if (request.path.endsWith('/muestras')) {
          final response = detail.samplesResponse();
          response['data']['muestras'][1].addAll({
            'estado': 'rechazada',
            'vigente': false,
          });
          return Future.value(auth.json(response));
        }
        return detail.detailHandler(request);
      };
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: SampleDetailScreen(
            controller: h.controller,
            orderId: 'order-a',
            sampleId: 'sample-2',
            onCapture: (_) => opened = true,
          ),
        ),
      );
      await pumpNetwork(tester);
      expect(find.text('Rechazada'), findsOneWidget);
      expect(find.text('Recipiente no vigente'), findsOneWidget);
      expect(find.byKey(const Key('sample-capture')), findsNothing);
      expect(opened, false);
    },
  );
}
