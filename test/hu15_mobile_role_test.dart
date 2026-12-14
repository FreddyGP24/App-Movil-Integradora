import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/google_identity.dart';

import 'hu05_test.dart' show Harness, context, json;
import 'widget_network.dart';

Map<String, dynamic> roleContext(
  String role, {
  String? lab,
  String token = 'issued',
}) {
  final data = context(token: token, lab: lab);
  data['laboratorios'] = [
    {'id': 'a', 'nombre': 'Laboratorio A', 'rol': role},
  ];
  return data;
}

final denied = throwsA(
  isA<ApiException>().having((e) => e.statusCode, 'HTTP', 403),
);

void main() {
  for (final role in ['RECEPCION', 'DUENO']) {
    for (final google in [false, true]) {
      test(
        'HU-15 $role no crea sesión móvil con ${google ? 'Google' : 'contraseña'}',
        () async {
          final h = Harness();
          h.server.handler = (r) =>
              ['/auth/login', '/auth/google'].contains(r.path)
              ? Future.value(json({'data': roleContext(role)}))
              : null;
          await h.controller.initialize();
          await expectLater(
            google
                ? h.controller.loginWithGoogle(
                    const GoogleIdToken('fictitious-id'),
                  )
                : h.controller.login(
                    email: 'qa@example.test',
                    password: 'ficticia',
                  ),
            denied,
          );
          expect(h.store.token, isNull);
          expect(h.controller.signedIn, isFalse);
          expect(h.controller.laboratories, isEmpty);
          expect(h.server.revoked, ['Bearer issued']);
        },
      );
    }

    test(
      'HU-15 restaurar token $role borra acceso y revoca el token anterior',
      () async {
        final h = Harness();
        h.store.token = 'previous';
        h.server.handler = (r) => r.path == '/auth/me'
            ? Future.value(
                json({'data': roleContext(role, lab: 'a', token: 'previous')}),
              )
            : null;
        await h.controller.initialize();
        expect(h.controller.authenticated, isFalse);
        expect(h.controller.signedIn, isFalse);
        expect(h.store.token, isNull);
        expect(h.server.revoked, ['Bearer previous']);
      },
    );

    test(
      'HU-15 volver de segundo plano tras perder Químico a $role cierra la sesión',
      () async {
        final h = Harness();
        await h.login();
        await h.controller.selectLaboratory('a');
        h.server.handler = (r) => r.path == '/auth/me'
            ? Future.value(
                json({'data': roleContext(role, lab: 'a', token: 'token-a')}),
              )
            : null;
        await h.controller.revalidateSessionOnResume();
        expect(h.controller.signedIn, isFalse);
        expect(h.controller.activeTenantId, isNull);
        expect(h.controller.laboratories, isEmpty);
        expect(h.store.token, isNull);
        expect(h.server.revoked, ['Bearer token-a']);
      },
    );
  }

  test(
    'HU-15 cuenta mixta activa el único laboratorio de Químico y rechaza los demás',
    () async {
      final h = Harness();
      h.server.handler = (r) {
        if (r.path == '/auth/tenant') {
          return Future.value(
            json({'data': roleContext('QUIMICO', lab: 'a', token: 'token-a')}),
          );
        }
        if (r.path != '/auth/login') return null;
        final data = context();
        data['laboratorios'][1]['rol'] = 'RECEPCION';
        data['laboratorios'].add({
          'id': 'c',
          'nombre': 'Laboratorio C',
          'rol': 'DUENO',
        });
        return Future.value(json({'data': data}));
      };
      await h.login();
      expect(h.controller.laboratories.map((lab) => lab.id), ['a']);
      expect(h.controller.authenticated, isTrue);
      expect(h.controller.activeTenantId, 'a');
      expect(h.controller.user!.role, 'QUIMICO');
      expect(h.store.token, 'token-a');
      final before = h.server.requests.length;
      for (final id in ['b', 'c']) {
        await expectLater(h.controller.selectLaboratory(id), denied);
      }
      expect(h.server.requests.length, before);
    },
  );

  test(
    'HU-15 selección automática rechazada permite reintentar el laboratorio',
    () async {
      final h = Harness();
      h.server.handler = (r) => switch (r.path) {
        '/auth/login' => Future.value(json({'data': roleContext('QUIMICO')})),
        '/auth/tenant' => Future.value(
          json({
            'error': {'codigo': 'SIN_PERMISO'},
          }, 403),
        ),
        _ => null,
      };

      await expectLater(h.login(), denied);
      expect(h.controller.signedIn, isTrue);
      expect(h.controller.authenticated, isFalse);
      expect(h.controller.activeTenantId, isNull);
      expect(h.controller.sessionMessage, isNotEmpty);
      expect(h.store.token, 'issued');

      h.server.handler = (_) => null;
      await h.controller.selectLaboratory('a');
      expect(h.controller.activeTenantId, 'a');
    },
  );

  test(
    'HU-15 servidor no puede activar un laboratorio cuyo rol cambió durante la selección',
    () async {
      final h = Harness();
      await h.login();
      h.server.handler = (r) => r.path == '/auth/tenant'
          ? Future.value(
              json({
                'data': roleContext(
                  'RECEPCION',
                  lab: 'a',
                  token: 'forbidden-selection',
                ),
              }),
            )
          : null;
      await expectLater(h.controller.selectLaboratory('a'), denied);
      expect(h.store.token, isNull);
      expect(h.controller.signedIn, isFalse);
      expect(
        h.server.revoked,
        containsAll(['Bearer forbidden-selection', 'Bearer initial']),
      );
    },
  );

  testWidgets(
    'HU-15 rechazo 403 al revalidar elimina la ruta clínica y el acceso guardado',
    (tester) async {
      final h = Harness();
      await tester.runAsync(() async {
        await h.login();
        await h.controller.selectLaboratory('a');
      });
      await tester.pumpWidget(LabFlowApp(controller: h.controller));
      await pumpNetwork(tester);
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  const Scaffold(body: Text('Orden ficticia previa')),
            ),
          );
      await tester.pumpAndSettle();
      h.server.handler = (r) => r.path == '/auth/me'
          ? Future.value(
              json({
                'error': {'codigo': 'SIN_PERMISO'},
              }, 403),
            )
          : null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpNetwork(tester);
      expect(find.text('Orden ficticia previa'), findsNothing);
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(h.store.token, isNull);
      expect(h.server.revoked, ['Bearer token-a']);
    },
  );
}
