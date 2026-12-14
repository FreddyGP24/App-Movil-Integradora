import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/order_consultation.dart';
import 'package:labflow_mobile/screens/order_detail_screen.dart';
import 'package:labflow_mobile/screens/orders_screen.dart';
import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'widget_network.dart';

Map<String, dynamic> detailResponse({String lab = 'a', String id = 'order-a'}) {
  final data = listing.order(lab: lab, id: id);
  data['paciente'].addAll({
    'folio': 'PAC-000001',
    'fecha_nacimiento': '1990-02-01',
    'genero': 'Otro',
  });
  data['medico_referente'] = 'Medica ficticia';
  data['estudios'] = [
    {
      'id': 'study-1',
      'detalle_id': 'detail-1',
      'nombre': 'Glucosa conservada',
      'codigo': 'GLU',
    },
    {
      'id': 'study-2',
      'detalle_id': 'detail-2',
      'nombre': 'Hemograma conservado',
      'codigo': 'HEM',
    },
  ];
  return {
    'data': data,
    'meta': {
      'acciones': {'consultar': true, 'capturar': true, 'reportes': false},
    },
  };
}

Map<String, dynamic> samplesResponse({
  String lab = 'a',
  String id = 'order-a',
}) {
  final order = detailResponse(lab: lab, id: id)['data'];
  return {
    'data': {
      'orden': {
        'id': id,
        'folio': order['folio'],
        'estado': order['estatus'],
        'laboratorio': order['laboratorio'],
        'paciente': order['paciente'],
      },
      'muestras': [
        for (var i = 1; i <= 2; i++)
          {
            'id': 'sample-$i',
            'codigo': 'M-RECIPIENTE-$i',
            'estado': 'preparada',
            'vigente': true,
            'tipo_muestra': 'Sangre ficticia',
            'recipiente': i == 1 ? 'Tubo rojo' : 'Tubo lila',
            'aditivo': i == 1 ? null : 'EDTA',
            'fecha_recoleccion': null,
            'orden': {'id': id, 'folio': order['folio']},
            'paciente': order['paciente'],
            'estudios': [
              {
                'detalle_id': 'detail-$i',
                'estudio_id': 'study-$i',
                'nombre': i == 1
                    ? 'Glucosa conservada'
                    : 'Hemograma conservado',
              },
            ],
          },
      ],
    },
  };
}

Future<ResponseBody>? detailHandler(RequestOptions request) {
  if (request.path == '/ordenes') {
    return Future.value(auth.json(listing.page([detailResponse()['data']])));
  }
  if (request.path == '/ordenes/order-a') {
    return Future.value(auth.json(detailResponse()));
  }
  if (request.path == '/ordenes/order-a/muestras') {
    return Future.value(auth.json(samplesResponse()));
  }
  return null;
}

void main() {
  testWidgets('Órdenes recarga la bandeja al volver después de liberar', (
    tester,
  ) async {
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    var released = false;
    h.server.handler = (request) {
      if (request.path == '/ordenes') {
        return Future.value(
          auth.json(
            listing.page([
              if (!released)
                listing.order()..addAll({
                  'pendiente_quimico': 'Pendiente de liberar',
                  'estudios': [
                    {'nombre': 'Glucosa conservada'},
                  ],
                }),
              listing.order(id: 'order-next', folio: 'ORD-000002'),
            ]),
          ),
        );
      }
      return detailHandler(request);
    };
    await listing.showOrders(tester, h);
    expect(find.text('Pendiente de liberar'), findsOneWidget);
    expect(find.textContaining('Glucosa conservada'), findsOneWidget);
    await tester.tap(find.byKey(const Key('order-order-a')));
    await pumpNetwork(tester);
    expect(find.text('Detalle de la orden'), findsOneWidget);

    released = true;
    await tester.pageBack();
    await pumpNetwork(tester);
    expect(find.byKey(const Key('order-order-a')), findsNothing);
    expect(find.byKey(const Key('order-order-next')), findsOneWidget);
    expect(h.server.requests.where((r) => r.path == '/ordenes'), hasLength(2));
  });

  test(
    'HU-15.02 une las dos proyecciones reales sin inventar fecha de toma',
    () {
      final detail = OrderConsultation.fromResponses(
        detailResponse(),
        samplesResponse(),
        laboratoryId: 'a',
        orderId: 'order-a',
      );
      expect(detail.summary.folio, 'ORD-000001');
      expect(detail.patientBirthDate, '1990-02-01');
      expect(detail.studies.map((study) => study.name), [
        'Glucosa conservada',
        'Hemograma conservado',
      ]);
      expect(detail.samples.map((sample) => sample.container), [
        'Tubo rojo',
        'Tubo lila',
      ]);
      expect(
        detail.samples.every((sample) => sample.collectedAt == null),
        true,
      );
    },
  );

  test('HU-15.02 rechaza asociaciones, identidades y estados incoherentes', () {
    for (final mutate in <void Function(Map<String, dynamic>)>[
      (data) => data['data']['orden']['id'] = 'otra-orden',
      (data) => data['data']['orden']['laboratorio']['id'] = 'b',
      (data) => data['data']['orden']['paciente']['id'] = 'otro-paciente',
      (data) => data['data']['orden']['estado'] = 'cancelado',
      (data) => data['data']['muestras'][0]['paciente']['id'] = 'otro-paciente',
      (data) => data['data']['muestras'][0]['estudios'][0]['detalle_id'] =
          'detalle-ajeno',
      (data) {
        final samples = data['data']['muestras'] as List;
        final firstTake = Map<String, dynamic>.from(
          samples[0]['estudios'][0] as Map,
        );
        firstTake['requisito_indice'] = 0;
        samples[0]['estudios'] = [firstTake];
        samples[1]['estudios'] = [
          {...firstTake},
        ];
      },
      (data) => data['data']['muestras'][1]['codigo'] = 'M-RECIPIENTE-1',
    ]) {
      final response = samplesResponse();
      mutate(response);
      expect(
        () => OrderConsultation.fromResponses(
          detailResponse(),
          response,
          laboratoryId: 'a',
          orderId: 'order-a',
        ),
        throwsFormatException,
      );
    }
  });

  testWidgets(
    'HU-15.02 abrir desde listado muestra paciente, folio, estudios y recipientes',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      h.server.handler = detailHandler;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: OrdersScreen(controller: h.controller)),
        ),
      );
      await pumpNetwork(tester);
      await tester.tap(find.byKey(const ValueKey('order-order-a')));
      await pumpNetwork(tester);
      expect(find.text('Detalle de la orden'), findsOneWidget);
      expect(find.byKey(const Key('order-folio')), findsOneWidget);
      expect(find.text('Paciente ficticio a'), findsOneWidget);
      expect(find.text('Glucosa conservada'), findsOneWidget);
      expect(find.text('Hemograma conservado'), findsOneWidget);
      expect(find.text('M-RECIPIENTE-1'), findsOneWidget);
      expect(find.text('M-RECIPIENTE-2'), findsOneWidget);
      expect(
        h.server.requests
            .where((request) => request.path == '/ordenes/order-a/muestras')
            .length,
        1,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('HU-15.02 un UUID ajeno conserva el 404 sin mostrar paciente', (
    tester,
  ) async {
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    h.server.handler = (request) => request.path.startsWith('/ordenes/')
        ? Future.value(
            auth.json({
              'error': {'codigo': 'NO_ENCONTRADO'},
            }, 404),
          )
        : null;
    await tester.pumpWidget(
      MaterialApp(
        home: OrderDetailScreen(
          controller: h.controller,
          orderId: 'orden-ajena',
        ),
      ),
    );
    await pumpNetwork(tester);
    expect(find.byKey(const Key('order-patient')), findsNothing);
    expect(
      find.text('No se encontró la información solicitada.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'HU-15.02 cambiar laboratorio invalida un detalle pendiente sin consultar otro paciente',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      final gate = Completer<void>();
      h.server.handler = (request) {
        if (!request.path.startsWith('/ordenes/')) return null;
        return gate.future.then(
          (_) => auth.json(
            request.path.endsWith('/muestras')
                ? samplesResponse()
                : detailResponse(),
          ),
        );
      };
      await tester.pumpWidget(
        MaterialApp(
          home: OrderDetailScreen(controller: h.controller, orderId: 'order-a'),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.runAsync(() => h.controller.selectLaboratory('b'));
      await tester.runAsync(() async {
        gate.complete();
      });
      await pumpNetwork(tester);
      expect(find.byKey(const Key('order-patient')), findsNothing);
      expect(
        find.text(
          'El laboratorio o la sesión cambió. Vuelve al listado para consultar.',
        ),
        findsOneWidget,
      );
      expect(
        h.server.requests.where(
          (request) =>
              request.path.startsWith('/ordenes/') &&
              request.headers['X-Tenant-Id'] == 'b',
        ),
        isEmpty,
      );
    },
  );
}
