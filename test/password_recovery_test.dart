import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';

import 'hu05_test.dart' show Harness, json;
import 'widget_network.dart';

void main() {
  test(
    'HU-06.03 public request normalizes only email and never sends bearer or laboratory',
    () async {
      final h = Harness();
      h.store.token = 'previous-lidia';
      h.store.failRead = true;
      h.controller.apiClient.resumeSession(tenantId: 'previous-lab');
      h.controller.apiClient.suspendSession();
      h.server.handler = (_) => Future.value(
        json({
          'data': {'mensaje': AppController.recoveryMessage},
        }, 202),
      );
      await h.controller.requestPasswordRecovery(' QA@EXAMPLE.TEST ');
      final request = h.server.requests.single;
      expect(request.path, '/auth/forgot-password');
      expect(request.data, {'correo': 'qa@example.test'});
      expect(request.headers.containsKey('Authorization'), isFalse);
      expect(request.headers.containsKey('X-Tenant-Id'), isFalse);
      expect(h.store.token, 'previous-lidia');
      expect(h.controller.signedIn, isFalse);
    },
  );

  test(
    'HU-06.03 rejects invalid mail before HTTP and requires the accepted API contract',
    () async {
      final h = Harness();
      for (final email in [
        '',
        'bad@',
        'q a@example.test',
        '${'a' * 255}@example.test',
      ]) {
        await expectLater(
          h.controller.requestPasswordRecovery(email),
          throwsA(isA<ApiException>()),
        );
      }
      expect(h.server.requests, isEmpty);
      for (final response in [
        json({
          'data': {'mensaje': 'ok'},
        }, 200),
        json({'data': {}}, 202),
      ]) {
        h.server.handler = (_) => Future.value(response);
        await expectLater(
          h.controller.requestPasswordRecovery('qa@example.test'),
          throwsA(isA<ApiException>()),
        );
      }
    },
  );

  Future<Harness> openRecovery(WidgetTester tester) async {
    final h = Harness();
    await h.controller.initialize();
    await tester.pumpWidget(LabFlowApp(controller: h.controller));
    await tester.ensureVisible(find.text('Olvidé mi contraseña'));
    await tester.tap(find.text('Olvidé mi contraseña'));
    await tester.pumpAndSettle();
    return h;
  }

  testWidgets(
    'HU-06.03 login opens recovery, sends once and returns without disclosing account existence',
    (tester) async {
      final h = await openRecovery(tester);
      final response = Completer<void>();
      h.server.handler = (_) => response.future.then(
        (_) => json({
          'data': {
            'mensaje': 'A server message must not reveal a registered account.',
          },
        }, 202),
      );
      await tester.enterText(
        find.byKey(const Key('recovery-email')),
        ' QA@EXAMPLE.TEST ',
      );
      await tester.ensureVisible(find.byKey(const Key('request-recovery')));
      await tester.tap(find.byKey(const Key('request-recovery')));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('request-recovery')))
            .onPressed,
        isNull,
      );
      response.complete();
      await pumpNetwork(tester);
      expect(h.server.requests.length, 1);
      expect(find.text(AppController.recoveryMessage), findsOneWidget);
      expect(find.textContaining('A server message'), findsNothing);
      expect(h.store.token, isNull);
      await tester.tap(find.text('Volver al acceso'));
      await tester.pumpAndSettle();
      expect(find.text('Iniciar sesión'), findsOneWidget);
    },
  );

  testWidgets('HU-06.03 invalid mail stays usable and makes no request', (
    tester,
  ) async {
    final h = await openRecovery(tester);
    await tester.enterText(find.byKey(const Key('recovery-email')), 'bad@');
    await tester.ensureVisible(find.byKey(const Key('request-recovery')));
    await tester.tap(find.byKey(const Key('request-recovery')));
    await tester.pumpAndSettle();
    expect(find.text('Escribe un correo válido.'), findsOneWidget);
    expect(h.server.requests, isEmpty);
    await tester.tap(find.text('Volver al acceso'));
    await tester.pumpAndSettle();
  });
}
