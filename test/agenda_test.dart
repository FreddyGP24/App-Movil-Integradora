import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/screens/agenda_screen.dart';
import 'package:labflow_mobile/screens/home_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'widget_network.dart';

Map<String, dynamic> agenda({
  String tenant = 'a',
  String from = '2026-12-01',
  String to = '2026-12-01',
  int page = 1,
  int total = 1,
  bool includeMaintenance = false,
}) => {
  'data': [
    {
      'id': 'actividad-$page',
      'titulo': page == 1 ? 'Preparar bitácora' : 'Pendiente siguiente',
      'tipo': 'pendiente',
      'estado': 'pendiente',
      'inicio_local': '01/12/2026 23:45 -08:00',
      'fin_local': '02/12/2026 00:15 -08:00',
      'responsable': 'Responsable ficticio',
      'equipo': 'Equipo reservado',
    },
    if (includeMaintenance)
      {
        'id': 'mantenimiento',
        'titulo': 'Mantenimiento: Centrífuga',
        'tipo': 'mantenimiento_equipo',
        'estado': 'realizado',
        'inicio_local': '01/12/2026 00:00 -08:00',
        'fin_local': '01/12/2026 00:00 -08:00',
        'fecha_mantenimiento': '2026-12-01',
        'equipo': 'Centrífuga',
        'responsable': 'Químico de mantenimiento',
      },
  ],
  'meta': {
    'tenant_id': tenant,
    'laboratorio': 'Laboratorio A',
    'zona_horaria': 'America/Tijuana',
    'desde': from,
    'hasta': to,
    'pagina': page,
    'por_pagina': 25,
    'total': total,
  },
};

void main() {
  testWidgets('abre agenda y muestra fecha local y responsable de la API', (
    tester,
  ) async {
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    h.server.handler = (request) {
      if (request.path != '/agenda') return null;
      final page = request.queryParameters['pagina'] as int;
      return Future.value(
        auth.json(
          agenda(
            from: request.queryParameters['desde'] as String? ?? '2026-12-01',
            to: request.queryParameters['hasta'] as String? ?? '2026-12-01',
            page: page,
            total: 26,
            includeMaintenance: page == 1,
          ),
        ),
      );
    };
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(controller: h.controller)),
    );
    await pumpNetwork(tester);
    expect(h.server.requests.where((r) => r.path == '/agenda'), isEmpty);
    await tester.tap(find.text('Agenda'));
    await pumpNetwork(tester);
    expect(find.text('Diciembre 2026'), findsOneWidget);
    await tester.tap(find.text('Ver por periodo'));
    await pumpNetwork(tester);
    expect(find.text('Preparar bitácora'), findsOneWidget);
    expect(find.textContaining('01/12/2026 23:45 -08:00'), findsOneWidget);
    expect(find.textContaining('Responsable ficticio'), findsOneWidget);
    expect(find.textContaining('America/Tijuana'), findsOneWidget);
    expect(find.textContaining('Equipo reservado'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Mantenimiento: Centrífuga'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Mantenimiento: Centrífuga'), findsOneWidget);
    expect(find.textContaining('Mantenimiento · Realizado'), findsOneWidget);
    expect(
      find.textContaining('01/12/2026 · Sin hora asignada'),
      findsOneWidget,
    );
    expect(find.textContaining('00:00 -08:00'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Siguiente'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Siguiente'));
    await pumpNetwork(tester);
    expect(find.text('Pendiente siguiente'), findsOneWidget);
    expect(find.text('Preparar bitácora'), findsNothing);
  });

  testWidgets('actualiza los avisos y descarta los de otro laboratorio', (
    tester,
  ) async {
    final h = auth.Harness();
    await tester.runAsync(() => listing.ready(h));
    var due = false;
    var responseTenant = 'a';
    h.server.handler = (request) {
      if (request.path == '/agenda') {
        return Future.value(
          auth.json(
            agenda(
              from: request.queryParameters['desde'] as String? ?? '2026-12-01',
              to: request.queryParameters['hasta'] as String? ?? '2026-12-01',
            ),
          ),
        );
      }
      if (request.path != '/agenda/avisos') return null;
      expect(request.headers['X-Tenant-Id'], 'a');
      return Future.value(
        auth.json({
          'data': [
            if (due)
              {
                'titulo': 'Cita clínica',
                'inicio_local': '01/12/2026 10:30 -08:00',
              },
          ],
          'meta': {'tenant_id': responseTenant},
        }),
      );
    };

    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(controller: h.controller)),
    );
    await pumpNetwork(tester);
    final visibleBadge = find.byWidgetPredicate(
      (widget) => widget is Badge && widget.isLabelVisible,
    );
    expect(visibleBadge, findsNothing);
    due = true;
    await tester.pump(const Duration(seconds: 30));
    await pumpNetwork(tester);
    expect(visibleBadge, findsOneWidget);

    await tester.tap(find.text('Agenda'));
    await pumpNetwork(tester);
    await tester.scrollUntilVisible(
      find.text('Avisos de agenda'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Avisos de agenda'), findsOneWidget);
    expect(find.text('Comienza 01/12/2026 10:30 -08:00'), findsOneWidget);

    responseTenant = 'b';
    await tester.pump(const Duration(seconds: 30));
    await pumpNetwork(tester);
    expect(visibleBadge, findsNothing);
    expect(find.text('Avisos de agenda'), findsNothing);
  });

  testWidgets(
    'el calendario agrupa una reserva que cruza medianoche y permite crear una cita con equipo',
    (tester) async {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final h = auth.Harness();
      await tester.runAsync(() => listing.ready(h));
      Map<String, dynamic>? savedActivity;
      h.server.handler = (request) {
        if (request.path == '/agenda/opciones') {
          return Future.value(
            auth.json({
              'data': {
                'responsables': [
                  {'id': 'responsable-a', 'nombre': 'Responsable A'},
                ],
                'equipos': [
                  {'id': 'equipo-a', 'nombre': 'Centrífuga'},
                ],
              },
              'meta': {'tenant_id': 'a', 'zona_horaria': 'America/Tijuana'},
            }),
          );
        }
        if (request.path != '/agenda') return null;
        if (request.method == 'POST') {
          savedActivity = Map<String, dynamic>.from(request.data as Map);
          return Future.value(
            auth.json({
              'data': {
                'id': 'nueva-actividad',
                'tenant_id': 'a',
                'fecha': '2026-12-02',
              },
            }, 201),
          );
        }
        return Future.value(
          auth.json(
            agenda(
              from: request.queryParameters['desde'] as String? ?? '2026-12-01',
              to: request.queryParameters['hasta'] as String? ?? '2026-12-01',
            ),
          ),
        );
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AgendaScreen(controller: h.controller)),
        ),
      );
      await pumpNetwork(tester);
      final nextDay = find.byKey(const ValueKey('agenda-day-2026-12-02'));
      await tester.ensureVisible(nextDay);
      await tester.tap(nextDay);
      await pumpNetwork(tester);
      await tester.scrollUntilVisible(
        find.text('Preparar bitácora'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('2 de diciembre'), findsOneWidget);
      expect(find.text('Preparar bitácora'), findsOneWidget);
      final create = find.text('Nueva actividad');
      await tester.scrollUntilVisible(
        create,
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(create);
      await tester.tap(create);
      await pumpNetwork(tester);

      await tester.enterText(find.byType(TextFormField), 'PAC-FICTICIO');
      await tester.tap(find.text('Responsable'));
      await pumpNetwork(tester);
      await tester.tap(find.text('Responsable A').last);
      await pumpNetwork(tester);
      final equipment = find.text('Sin equipo');
      await tester.scrollUntilVisible(
        equipment,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(equipment);
      await tester.tap(equipment);
      await pumpNetwork(tester);
      await tester.tap(find.text('Centrífuga').last);
      await pumpNetwork(tester);
      final save = find.text('Guardar actividad');
      await tester.scrollUntilVisible(
        save,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(save);
      await tester.tap(save);
      await pumpNetwork(tester);

      expect(savedActivity, {
        'tenant_id': 'a',
        'tipo': 'cita',
        'folio_paciente': 'PAC-FICTICIO',
        'responsable_id': 'responsable-a',
        'inicio': '2026-12-02T09:00',
        'fin': '2026-12-02T10:00',
        'equipo_id': 'equipo-a',
      });
      expect(find.text('Actividad registrada.'), findsOneWidget);
    },
  );

  test(
    'envía el periodo y rechaza una respuesta de otro laboratorio',
    () async {
      final h = auth.Harness();
      await listing.ready(h);
      var responseTenant = 'a';
      h.server.handler = (request) {
        if (request.path != '/agenda') return null;
        expect(request.headers['X-Tenant-Id'], 'a');
        expect(request.queryParameters, {
          'pagina': 1,
          'desde': '2026-12-01',
          'hasta': '2026-12-05',
        });
        return Future.value(
          auth.json(agenda(tenant: responseTenant, to: '2026-12-05')),
        );
      };

      final api = h.controller.labApi;
      final result = await api.agenda(
        laboratoryId: 'a',
        page: 1,
        from: '2026-12-01',
        to: '2026-12-05',
      );
      expect(result.activities.single.title, 'Preparar bitácora');
      responseTenant = 'b';
      await expectLater(
        api.agenda(
          laboratoryId: 'a',
          page: 1,
          from: '2026-12-01',
          to: '2026-12-05',
        ),
        throwsA(isA<ApiException>()),
      );
    },
  );
}
