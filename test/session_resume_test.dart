import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/main.dart';

import 'hu05_test.dart' show Harness, context, json;
import 'widget_network.dart';

void main() {
  test(
    'HU-06.04 resuming validates server revocation and removes encrypted access',
    () async {
      final h = Harness();
      await h.login();
      await h.controller.selectLaboratory('a');
      h.server.handler = (r) => r.path == '/auth/me'
          ? Future.value(
              json({
                'error': {'codigo': 'NO_AUTENTICADO'},
              }, 401),
            )
          : null;
      await h.controller.revalidateSessionOnResume();
      expect(h.controller.signedIn, isFalse);
      expect(h.controller.laboratories, isEmpty);
      expect(h.store.token, isNull);
      expect(h.controller.checkingSession, isFalse);
    },
  );

  test(
    'HU-06.04 valid resume preserves route/context and shares concurrent validation',
    () async {
      final h = Harness();
      await h.login();
      await h.controller.selectLaboratory('a');
      final previousNavigation = h.controller.navigationVersion;
      final started = Completer<void>();
      final response = Completer<ResponseBody>();
      h.server.handler = (r) {
        if (r.path != '/auth/me') return null;
        started.complete();
        return response.future;
      };
      final first = h.controller.revalidateSessionOnResume();
      final second = h.controller.revalidateSessionOnResume();
      await started.future;
      expect(h.controller.checkingSession, isTrue);
      response.complete(json({'data': context(token: 'token-a', lab: 'a')}));
      await Future.wait([first, second]);
      expect(h.server.requests.where((r) => r.path == '/auth/me').length, 1);
      expect(h.controller.navigationVersion, previousNavigation);
      expect(h.controller.authenticated, isTrue);
      expect(h.store.token, 'token-a');
    },
  );

  test(
    'HU-06.04 an offline resume hides clinical context but permits secure retry',
    () async {
      final h = Harness();
      await h.login();
      await h.controller.selectLaboratory('a');
      h.server.handler = (r) {
        if (r.path != '/auth/me') return null;
        throw DioException.connectionError(
          requestOptions: r,
          reason: 'private-network-detail',
        );
      };
      await h.controller.revalidateSessionOnResume();
      expect(h.controller.user, isNull);
      expect(
        h.controller.initializationError,
        isNot(contains('private-network-detail')),
      );
      expect(h.controller.initializationError, isNotNull);
      expect(h.store.token, 'token-a');
      h.server.handler = null;
      await h.controller.initialize();
      expect(h.controller.authenticated, isTrue);
      expect(h.controller.initializationError, isNull);
    },
  );

  testWidgets(
    'HU-06.04 returning from browser covers old routes until the revoked session is rejected',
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
              builder: (_) => const Scaffold(body: Text('Borrador clínico')),
            ),
          );
      await tester.pumpAndSettle();
      final response = Completer<ResponseBody>();
      h.server.handler = (r) => r.path == '/auth/me' ? response.future : null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(find.text('Comprobando sesión…'), findsOneWidget);
      expect(find.text('Borrador clínico').hitTestable(), findsNothing);
      response.complete(
        json({
          'error': {'codigo': 'NO_AUTENTICADO'},
        }, 401),
      );
      await pumpNetwork(tester);
      expect(find.text('Borrador clínico'), findsNothing);
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(h.store.token, isNull);
    },
  );

  testWidgets('HU-06.04 valid server validation preserves the open route', (
    tester,
  ) async {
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
            builder: (_) => const Scaffold(body: Text('Borrador clínico')),
          ),
        );
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpNetwork(tester);
    expect(h.server.requests.where((r) => r.path == '/auth/me').length, 1);
    expect(find.text('Borrador clínico').hitTestable(), findsOneWidget);
    await tester.runAsync(h.controller.logout);
    await pumpNetwork(tester);
  });
}
