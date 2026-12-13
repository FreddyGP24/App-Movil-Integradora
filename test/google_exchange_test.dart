import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/google_identity.dart';

import 'hu05_test.dart' show Harness, context, json, changed;
import 'hu15_test.dart' show order, page;
import 'widget_network.dart';

class GoogleFixture implements GoogleIdentityProvider {
  @override
  Future<GoogleIdToken?> authenticate() async =>
      const GoogleIdToken('fictitious-google-id');
}

void main() {
  test(
    'HU-06.02 sends only Google identity and device, stores only LIDIA token, then selects a server role',
    () async {
      final h = Harness();
      h.server.handler = (r) => r.path == '/auth/google'
          ? Future.value(json({'data': context(token: 'lidia-google')}))
          : null;
      await h.controller.initialize();
      await h.controller.loginWithGoogle(
        const GoogleIdToken('fictitious-google-id'),
      );
      final request = h.server.requests.first;
      expect(request.path, '/auth/google');
      expect(request.data, {
        'id_token': 'fictitious-google-id',
        'dispositivo': 'Flutter Android fixture-device',
      });
      expect(request.headers.containsKey('Authorization'), isFalse);
      expect(request.headers.containsKey('X-Tenant-Id'), isFalse);
      expect(h.store.token, 'lidia-google');
      expect(h.controller.authenticated, isFalse);
      expect(h.controller.laboratories.map((l) => l.role), [
        'QUIMICO',
        'QUIMICO',
      ]);
      await h.controller.selectLaboratory('b');
      expect(h.controller.user!.role, 'QUIMICO');
      expect(h.store.token, 'token-b');
      expect(h.controller.activeTenantId, 'b');
    },
  );

  test(
    'HU-06.02 public exchange omits a previous token and tenant even while the API session is blocked',
    () async {
      final h = Harness();
      h.store.token = 'previous-lidia-token';
      h.controller.apiClient.resumeSession(tenantId: 'previous-lab');
      h.controller.apiClient.suspendSession();
      h.server.handler = (r) =>
          Future.value(json({'data': context(token: 'new-lidia')}));
      await h.controller.loginWithGoogle(
        const GoogleIdToken('fictitious-google-id'),
      );
      expect(
        h.server.requests.single.headers.containsKey('Authorization'),
        isFalse,
      );
      expect(
        h.server.requests.single.headers.containsKey('X-Tenant-Id'),
        isFalse,
      );
      expect(h.store.token, 'new-lidia');
    },
  );

  test(
    'HU-06.02 401 and 403 cannot create a session or store an identity',
    () async {
      for (final status in [401, 403]) {
        final h = Harness();
        await h.controller.initialize();
        h.server.handler = (r) => Future.value(
          json({
            'error': {
              'codigo': status == 401 ? 'NO_AUTENTICADO' : 'SIN_PERMISO',
              'mensaje': 'private-provider-diagnostic',
            },
          }, status),
        );
        await expectLater(
          h.controller.loginWithGoogle(
            const GoogleIdToken('fictitious-google-id'),
          ),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'HTTP', status)
                .having(
                  (e) => e.message,
                  'safe message',
                  isNot(contains('private-provider-diagnostic')),
                ),
          ),
        );
        expect(h.controller.signedIn, isFalse);
        expect(h.controller.laboratories, isEmpty);
        expect(h.store.token, isNull);
      }
    },
  );

  test(
    'HU-06.02 rejecting Google does not revoke a different existing bearer',
    () async {
      final h = Harness();
      var unauthorized = 0;
      h.store.token = 'previous-lidia-token';
      h.controller.apiClient.onUnauthorized = () async {
        unauthorized++;
      };
      h.server.handler = (r) => Future.value(
        json({
          'error': {'codigo': 'NO_AUTENTICADO'},
        }, 401),
      );
      await expectLater(
        h.controller.apiClient.post(
          '/auth/google',
          data: {'id_token': 'fictitious-google-id'},
        ),
        throwsA(isA<ApiException>()),
      );
      expect(unauthorized, 0);
      expect(h.store.token, 'previous-lidia-token');
    },
  );

  test(
    'HU-06.02 a late minted token after logout is revoked and cannot restore a session',
    () async {
      final h = Harness();
      await h.controller.initialize();
      final response = Completer<Map<String, dynamic>>();
      final started = Completer<void>();
      h.server.handler = (r) {
        if (r.path != '/auth/google') return null;
        started.complete();
        return response.future.then(json);
      };
      final login = h.controller.loginWithGoogle(
        const GoogleIdToken('fictitious-google-id'),
      );
      final rejected = expectLater(login, throwsA(changed));
      await started.future;
      await h.controller.logout();
      response.complete({'data': context(token: 'late-lidia-token')});
      await rejected;
      expect(h.server.revoked, contains('Bearer late-lidia-token'));
      expect(h.store.token, isNull);
      expect(h.controller.signedIn, isFalse);
    },
  );

  test(
    'HU-06.02 an unauthorized tenant or empty memberships in a success response is rejected and revoked',
    () async {
      for (final data in [
        context(token: 'invalid-session', lab: 'foreign'),
        {...context(token: 'invalid-session'), 'laboratorios': []},
      ]) {
        final h = Harness();
        await h.controller.initialize();
        h.server.handler = (r) => r.path == '/auth/google'
            ? Future.value(json({'data': data}))
            : null;
        await expectLater(
          h.controller.loginWithGoogle(
            const GoogleIdToken('fictitious-google-id'),
          ),
          throwsA(isA<ApiException>()),
        );
        expect(h.store.token, isNull);
        expect(h.controller.signedIn, isFalse);
        expect(h.server.revoked, ['Bearer invalid-session']);
      }
    },
  );

  test(
    'HU-06.02 rejects missing or oversized identity before any HTTP request',
    () async {
      final h = Harness();
      for (final identity in ['', 'x' * 16385]) {
        await expectLater(
          () => h.controller.loginWithGoogle(GoogleIdToken(identity)),
          throwsA(isA<ApiException>()),
        );
      }
      expect(h.server.requests, isEmpty);
      expect(h.store.token, isNull);
    },
  );

  testWidgets(
    'HU-06.02 real login button exchanges identity and opens the existing laboratory selector',
    (tester) async {
      final h = Harness();
      await h.controller.initialize();
      h.server.handler = (r) => r.path == '/auth/google'
          ? Future.value(json({'data': context(token: 'lidia-google')}))
          : null;
      await tester.pumpWidget(
        LabFlowApp(
          controller: h.controller,
          googleIdentityProvider: GoogleFixture(),
        ),
      );
      await tester.tap(find.text('Continuar con Google'));
      await pumpNetwork(tester);
      expect(find.text('Elegir laboratorio'), findsOneWidget);
      expect(h.store.token, 'lidia-google');
      expect(find.textContaining('fictitious-google-id'), findsNothing);
      expect(find.textContaining('lidia-google'), findsNothing);
      await tester.runAsync(h.controller.logout);
      await pumpNetwork(tester);
    },
  );

  testWidgets(
    'HU-06.02 Google abre directamente las órdenes del único laboratorio de Químico',
    (tester) async {
      final h = Harness();
      await h.controller.initialize();
      h.server.handler = (r) {
        if (r.path == '/ordenes') {
          return Future.value(json(page([order(lab: 'b')])));
        }
        if (r.path != '/auth/google' && r.path != '/auth/tenant') return null;
        final signingIn = r.path == '/auth/google';
        final data = context(
          token: signingIn ? 'lidia-google' : 'token-b',
          lab: signingIn ? null : 'b',
        );
        data['laboratorios'].removeAt(0);
        return Future.value(json({'data': data}));
      };
      await tester.pumpWidget(
        LabFlowApp(
          controller: h.controller,
          googleIdentityProvider: GoogleFixture(),
        ),
      );

      await tester.tap(find.text('Continuar con Google'));
      await pumpNetwork(tester);
      expect(find.text('Elegir laboratorio'), findsNothing);
      expect(find.text('Laboratorio activo: Laboratorio B'), findsOneWidget);
      expect(find.text('Paciente ficticio b'), findsOneWidget);
      final selection = h.server.requests.singleWhere(
        (r) => r.path == '/auth/tenant',
      );
      expect(selection.data, {'tenant_id': 'b'});
      expect(selection.headers['Authorization'], 'Bearer lidia-google');
      final orders = h.server.requests.singleWhere((r) => r.path == '/ordenes');
      expect(orders.headers['Authorization'], 'Bearer token-b');
      expect(orders.headers['X-Tenant-Id'], 'b');

      h.controller.chooseLaboratory();
      await pumpNetwork(tester);
      expect(find.text('Elegir laboratorio'), findsOneWidget);
      await tester.tap(find.text('Laboratorio B'));
      await pumpNetwork(tester);
      expect(find.text('Paciente ficticio b'), findsOneWidget);
      await tester.runAsync(h.controller.logout);
      await pumpNetwork(tester);
    },
  );
}
