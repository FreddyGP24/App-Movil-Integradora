import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/services/google_identity.dart';

import 'hu05_test.dart' show Harness, context, json;
import 'widget_network.dart';

class IdentityFixture implements GoogleIdentityProvider {
  bool cancel = false;
  Object? error;
  @override
  Future<GoogleIdToken?> authenticate() async {
    if (error != null) throw error!;
    return cancel ? null : const GoogleIdToken('fictitious-id-token');
  }
}

void main() {
  for (final status in [0, 401, 403, 422, 429, 503]) {
    testWidgets(
      'HU-06.05 Google failure $status leaves a usable form and a successful retry',
      (tester) async {
        final h = Harness();
        await h.controller.initialize();
        h.server.handler = (r) {
          if (r.path != '/auth/google') return null;
          if (status == 0) {
            throw DioException.connectionError(
              requestOptions: r,
              reason: 'private-diagnostic',
            );
          }
          return Future.value(
            json({
              'error': {
                'codigo': 'FIXTURE',
                'mensaje': 'private-diagnostic',
                'campos': {
                  'id_token': ['private-diagnostic'],
                },
              },
            }, status),
          );
        };
        await tester.pumpWidget(
          LabFlowApp(
            controller: h.controller,
            googleIdentityProvider: IdentityFixture(),
          ),
        );
        await tester.ensureVisible(find.text('Continuar con Google'));
        await tester.tap(find.text('Continuar con Google'));
        await pumpNetwork(tester);
        expect(find.textContaining('private-diagnostic'), findsNothing);
        expect(find.textContaining('fictitious-id-token'), findsNothing);
        expect(h.controller.signedIn, isFalse);
        expect(h.controller.laboratories, isEmpty);
        expect(h.store.token, isNull);
        expect(
          tester
              .widget<OutlinedButton>(
                find.byKey(const Key('continue-with-google')),
              )
              .onPressed,
          isNotNull,
        );
        h.server.handler = (r) => r.path == '/auth/google'
            ? Future.value(json({'data': context(token: 'lidia-retry')}))
            : null;
        await tester.tap(find.text('Continuar con Google'));
        await pumpNetwork(tester);
        expect(find.text('Elegir laboratorio'), findsOneWidget);
        await tester.runAsync(h.controller.logout);
        await pumpNetwork(tester);
      },
    );
  }

  for (final cancel in [true, false]) {
    testWidgets(
      'HU-06.05 provider cancel=$cancel never sends an invalid identity or exposes SDK errors',
      (tester) async {
        final h = Harness();
        await h.controller.initialize();
        final identity = IdentityFixture()..cancel = cancel;
        if (!cancel) identity.error = StateError('private-sdk-diagnostic');
        await tester.pumpWidget(
          LabFlowApp(
            controller: h.controller,
            googleIdentityProvider: identity,
          ),
        );
        await tester.ensureVisible(find.text('Continuar con Google'));
        await tester.tap(find.text('Continuar con Google'));
        await tester.pumpAndSettle();
        expect(h.server.requests, isEmpty);
        expect(find.textContaining('private-sdk-diagnostic'), findsNothing);
        expect(
          tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNotNull,
        );
        expect(h.store.token, isNull);
      },
    );
  }

  for (final status in [0, 422, 429, 503]) {
    testWidgets(
      'HU-06.05 recovery failure $status permits retry and a return to login',
      (tester) async {
        final h = Harness();
        await h.controller.initialize();
        h.server.handler = (r) {
          if (status == 0) {
            throw DioException.connectionError(
              requestOptions: r,
              reason: 'private-diagnostic',
            );
          }
          return Future.value(
            json({
              'error': {'codigo': 'FIXTURE', 'mensaje': 'private-diagnostic'},
            }, status),
          );
        };
        await tester.pumpWidget(LabFlowApp(controller: h.controller));
        await tester.ensureVisible(find.text('Olvidé mi contraseña'));
        await tester.tap(find.text('Olvidé mi contraseña'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('recovery-email')),
          'qa@example.test',
        );
        await tester.ensureVisible(find.byKey(const Key('request-recovery')));
        await tester.tap(find.byKey(const Key('request-recovery')));
        await pumpNetwork(tester);
        expect(find.byKey(const Key('recovery-error')), findsOneWidget);
        expect(find.textContaining('private-diagnostic'), findsNothing);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('request-recovery')))
              .onPressed,
          isNotNull,
        );
        h.server.handler = (_) => Future.value(
          json({
            'data': {'mensaje': AppController.recoveryMessage},
          }, 202),
        );
        await tester.ensureVisible(find.byKey(const Key('request-recovery')));
        await tester.tap(find.byKey(const Key('request-recovery')));
        await pumpNetwork(tester);
        expect(find.text(AppController.recoveryMessage), findsOneWidget);
        expect(h.store.token, isNull);
        await tester.tap(find.text('Volver al acceso'));
        await tester.pumpAndSettle();
        expect(find.text('Iniciar sesión'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'HU-06.05 returning during a recovery request discards its late response',
    (tester) async {
      final h = Harness();
      await h.controller.initialize();
      final response = Completer<ResponseBody>();
      h.server.handler = (_) => response.future;
      await tester.pumpWidget(LabFlowApp(controller: h.controller));
      await tester.ensureVisible(find.text('Olvidé mi contraseña'));
      await tester.tap(find.text('Olvidé mi contraseña'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('recovery-email')),
        'qa@example.test',
      );
      await tester.ensureVisible(find.byKey(const Key('request-recovery')));
      await tester.tap(find.byKey(const Key('request-recovery')));
      await tester.pump();
      await tester.tap(find.text('Volver al acceso'));
      await tester.pumpAndSettle();
      response.complete(
        json({
          'data': {'mensaje': AppController.recoveryMessage},
        }, 202),
      );
      await pumpNetwork(tester);
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(find.byKey(const Key('recovery-result')), findsNothing);
      expect(tester.takeException(), isNull);
      expect(h.store.token, isNull);
    },
  );
}
