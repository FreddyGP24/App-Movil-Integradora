import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/models/order_consultation.dart';
import 'package:labflow_mobile/screens/orders_screen.dart';
import 'package:labflow_mobile/screens/sample_scanner_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'hu05_test.dart' as auth;
import 'widget_network.dart';

Map<String, dynamic> order({
  String lab = 'a',
  String id = 'order-a',
  String folio = 'ORD-000001',
}) => {
  'id': id,
  'folio': folio,
  'estatus': 'pendiente',
  'fecha_creacion': '2026-10-22T12:00:00Z',
  'laboratorio': {'id': lab, 'nombre': 'Laboratorio $lab'},
  'paciente': {
    'id': 'patient-$lab',
    'nombre_completo': 'Paciente ficticio $lab',
  },
};

Map<String, dynamic> page(
  List<Map<String, dynamic>> items, {
  int number = 1,
  int? total,
  int perPage = 10,
}) => {
  'data': items,
  'meta': {
    'pagina': number,
    'por_pagina': perPage,
    'total': total ?? items.length,
    'pendientes_quimico': true,
  },
};

Future<void> ready(auth.Harness h, [String lab = 'a']) async {
  await h.login();
  await h.controller.selectLaboratory(lab);
}

Future<void> showOrders(WidgetTester tester, auth.Harness h) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: OrdersScreen(controller: h.controller)),
    ),
  );
  await pumpNetwork(tester);
}

void main() {
  test(
    'HU-15.01 solicita una página con búsqueda y estado usando el token del laboratorio',
    () async {
      final h = auth.Harness();
      await ready(h);
      h.server.handler = (request) => request.path == '/ordenes'
          ? Future.value(auth.json(page([order()], number: 2, total: 11)))
          : null;
      final result = await h.controller.labApi.ordersPage(
        laboratoryId: 'a',
        page: 2,
        search: ' Ana Pérez ',
        status: 'pendiente',
      );
      final request = h.server.requests.last;
      expect(request.queryParameters, {
        'pagina': 2,
        'por_pagina': 10,
        'q': 'Ana Pérez',
        'estatus': 'pendiente',
      });
      expect(request.headers['Authorization'], 'Bearer token-a');
      expect(request.headers['X-Tenant-Id'], 'a');
      expect(result.items.single.folio, 'ORD-000001');
      expect(result.hasNext, false);
    },
  );

  test('HU-15.01 rechaza datos de otro laboratorio y paginación inválida', () {
    for (final response in [
      page([order(lab: 'b')]),
      page([order()])..['meta']['pagina'] = 2,
      page([order(), order()]),
      page([order()])..['meta']['por_pagina'] = 0,
      page([order()])..['meta']['total'] = -1,
      page([order()..remove('folio')]),
    ]) {
      expect(
        () => OrderPage.fromJson(response, laboratoryId: 'a', requestedPage: 1),
        throwsFormatException,
      );
    }
  });

  test('HU-15.01 no envía filtros inválidos', () async {
    final h = auth.Harness();
    await ready(h);
    final count = h.server.requests.length;
    await expectLater(
      h.controller.labApi.ordersPage(laboratoryId: 'a', status: 'inventado'),
      throwsA(isA<ApiException>()),
    );
    await expectLater(
      h.controller.labApi.ordersPage(laboratoryId: 'a', page: 0),
      throwsA(isA<ApiException>()),
    );
    expect(h.server.requests.length, count);
  });

  testWidgets(
    'Sólo un deslizamiento a la derecha abre el lector desde Órdenes',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => ready(h));
      h.server.handler = (request) => request.path == '/ordenes'
          ? Future.value(auth.json(page([order()])))
          : null;
      await showOrders(tester, h);
      final row = find.byKey(const Key('order-order-a'));
      await tester.drag(row, const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(find.byType(SampleScannerScreen), findsNothing);
      await tester.drag(row, const Offset(180, 0));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SampleScannerScreen>(find.byType(SampleScannerScreen))
            .startCameraOnOpen,
        isTrue,
      );
    },
  );

  testWidgets(
    'HU-15.01 pagina, busca y filtra sin acumular órdenes de páginas anteriores',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => ready(h));
      h.server.handler = (request) {
        if (request.path != '/ordenes') return null;
        final number = request.queryParameters['pagina'] as int;
        return Future.value(
          auth.json(
            page(
              [order(id: 'order-$number', folio: 'ORD-PAGINA-$number')],
              number: number,
              total: 14,
            ),
          ),
        );
      };
      await showOrders(tester, h);
      expect(find.textContaining('ORD-PAGINA-1'), findsOneWidget);
      expect(h.server.requests.last.queryParameters['pendientes_quimico'], 1);
      expect(find.text('Todos los pendientes'), findsOneWidget);
      await tester.tap(find.text('Siguiente'));
      await pumpNetwork(tester);
      expect(find.textContaining('ORD-PAGINA-2'), findsOneWidget);
      expect(find.textContaining('ORD-PAGINA-1'), findsNothing);
      await tester.enterText(find.byKey(const Key('orders-search')), 'Ana');
      await tester.pump(const Duration(milliseconds: 450));
      await pumpNetwork(tester);
      expect(h.server.requests.last.queryParameters['pagina'], 1);
      expect(h.server.requests.last.queryParameters['q'], 'Ana');
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(find.text('Completado'), findsNothing);
      expect(find.text('Cancelado'), findsNothing);
      await tester.tap(find.text('Pendiente').last);
      await pumpNetwork(tester);
      expect(h.server.requests.last.queryParameters['estatus'], 'pendiente');
      expect(h.server.requests.last.queryParameters['q'], 'Ana');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'HU-15.01 una respuesta tardía de A no aparece después de seleccionar B',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => ready(h));
      final delayed = Completer<ResponseBody>();
      h.server.handler = (request) {
        if (request.path != '/ordenes') return null;
        return request.headers['X-Tenant-Id'] == 'a'
            ? delayed.future
            : Future.value(auth.json(page([order(lab: 'b', id: 'order-b')])));
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: OrdersScreen(controller: h.controller)),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.runAsync(() => h.controller.selectLaboratory('b'));
      await pumpNetwork(tester);
      expect(find.text('Paciente ficticio b'), findsOneWidget);
      await tester.runAsync(() async {
        delayed.complete(auth.json(page([order()])));
      });
      await pumpNetwork(tester);
      expect(find.text('Paciente ficticio a'), findsNothing);
      expect(find.text('Paciente ficticio b'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('14 órdenes se reparten en dos páginas con los controles fijos', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final h = auth.Harness();
    await tester.runAsync(() => ready(h));
    final orders = List.generate(
      14,
      (index) => order(id: '${index + 1}', folio: 'ORD-PRUEBA-${index + 1}'),
    );
    h.server.handler = (request) {
      if (request.path != '/ordenes') return null;
      final number = request.queryParameters['pagina'] as int;
      final perPage = request.queryParameters['por_pagina'] as int;
      return Future.value(
        auth.json(
          page(
            orders.skip((number - 1) * perPage).take(perPage).toList(),
            number: number,
            total: orders.length,
            perPage: perPage,
          ),
        ),
      );
    };
    await tester.pumpWidget(LabFlowApp(controller: h.controller));
    await pumpNetwork(tester);
    expect(find.text('Página 1 de 2 · 14 órdenes'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Anterior'))
          .onPressed,
      isNull,
    );
    final controls = [
      find.byKey(const Key('open-sample-scanner')),
      find.byKey(const Key('orders-search')),
      find.byType(DropdownButtonFormField<String>),
    ];
    final controlBounds = controls.map(tester.getRect).toList();
    final firstOrderOnPageOne = find.byKey(const Key('order-1'));
    expect(firstOrderOnPageOne.hitTestable(), findsOneWidget);
    await tester.dragFrom(
      tester.getCenter(firstOrderOnPageOne.hitTestable()),
      const Offset(0, -420),
    );
    await tester.pumpAndSettle();
    expect(firstOrderOnPageOne.hitTestable(), findsNothing);
    for (final (index, control) in controls.indexed) {
      expect(tester.getRect(control), controlBounds[index]);
      expect(control.hitTestable(), findsOneWidget);
    }
    await tester.tap(find.text('Siguiente').hitTestable());
    await pumpNetwork(tester);
    expect(find.text('Página 2 de 2 · 14 órdenes'), findsOneWidget);
    final firstOrderOnPageTwo = find.byKey(const Key('order-11'));
    expect(firstOrderOnPageTwo.hitTestable(), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Siguiente'))
          .onPressed,
      isNull,
    );
    final lastOrder = find.byKey(const Key('order-14'));
    await tester.dragFrom(
      tester.getCenter(firstOrderOnPageTwo.hitTestable()),
      const Offset(0, -420),
    );
    await tester.pumpAndSettle();
    expect(lastOrder.hitTestable(), findsOneWidget);

    await tester.tap(find.text('Anterior').hitTestable());
    await pumpNetwork(tester);
    expect(find.text('Página 1 de 2 · 14 órdenes'), findsOneWidget);
    expect(firstOrderOnPageOne.hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'HU-15.01 no muestra una orden ajena aunque el servidor la incluya en un éxito',
    (tester) async {
      final h = auth.Harness();
      await tester.runAsync(() => ready(h));
      h.server.handler = (request) => request.path == '/ordenes'
          ? Future.value(auth.json(page([order(lab: 'b')])))
          : null;
      await showOrders(tester, h);
      expect(find.text('Paciente ficticio b'), findsNothing);
      expect(
        find.text('El servidor devolvió un listado de órdenes inválido.'),
        findsOneWidget,
      );
    },
  );
}
