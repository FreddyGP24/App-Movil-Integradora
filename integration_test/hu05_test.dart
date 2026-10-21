import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('LOGIN_DISPOSABLE_DATABASE');
  for (final scenario in ['switch', 'logout', 'revoked', 'expired']) {
    testWidgets('HU-05 actual Android: $scenario con Laravel desechable', (
      tester,
    ) async {
      expect(AppConfig.apiBaseUrl, 'http://127.0.0.1:18053/api/v1');
      expect(AppConfig.environment, 'development');
      var now = DateTime.now();
      final controller = AppController(now: () => now);
      String? token;
      await controller.store.clearToken();
      Future<void> until(bool Function() ready) async {
        final limit = DateTime.now().add(const Duration(seconds: 35));
        while (!ready() && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        expect(ready(), true);
        await tester.pumpAndSettle();
      }

      try {
        await controller.initialize();
        await tester.pumpWidget(LabFlowApp(controller: controller));
        await tester.enterText(
          find.byType(TextFormField).first,
          'quimico.a@example.test',
        );
        await tester.enterText(
          find.byType(TextFormField).last,
          'Ficticia-TT01-2026!',
        );
        await tester.tap(find.text('Iniciar sesión'));
        await until(() => controller.signedIn);
        await tester.tap(find.text('Laboratorio ficticio A'));
        await until(() => controller.authenticated);
        expect(
          find.text('Laboratorio activo: Laboratorio ficticio A'),
          findsOneWidget,
        );
        token = await controller.store.readToken();
        expect(token, isNotNull);
        if (scenario == 'switch') {
          await tester.tap(find.text('Perfil'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Cambiar laboratorio'));
          await tester.tap(find.text('Cambiar laboratorio'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Laboratorio ficticio B'));
          await until(() => controller.authenticated);
          expect(
            find.text('Laboratorio activo: Laboratorio ficticio B'),
            findsOneWidget,
          );
          expect(
            find.text('Laboratorio activo: Laboratorio ficticio A'),
            findsNothing,
          );
          final before = token;
          token = await controller.store.readToken();
          expect(token != before, true);
          await expectLater(
            controller.apiClient.get('/auth/me', token: before),
            throwsA(
              isA<ApiException>().having((e) => e.statusCode, 'HTTP', 401),
            ),
          );
          expect(controller.authenticated, true);
        }
        if (scenario == 'revoked') {
          expect(await controller.apiClient.revoke(token!), true);
          await expectLater(
            controller.apiClient.get('/auth/me'),
            throwsA(
              isA<ApiException>().having((e) => e.statusCode, 'HTTP', 401),
            ),
          );
        } else if (scenario == 'expired') {
          now = now.add(const Duration(days: 1));
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        } else {
          await tester.tap(find.text('Perfil'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Cerrar sesión'));
          await tester.tap(find.text('Cerrar sesión'));
        }
        await until(() => !controller.signedIn && !controller.clearingSession);
        expect(find.text('Iniciar sesión'), findsOneWidget);
        expect(find.byKey(const Key('active-laboratory')), findsNothing);
        expect(find.byType(NavigationBar), findsNothing);
        expect(await controller.store.readToken(), isNull);
        expect(
          Navigator.of(tester.element(find.text('Iniciar sesión'))).canPop(),
          false,
        );
        if (scenario != 'expired') {
          await expectLater(
            controller.apiClient.get('/auth/me', token: token),
            throwsA(
              isA<ApiException>().having((e) => e.statusCode, 'HTTP', 401),
            ),
          );
        }
      } finally {
        if (token != null) await controller.apiClient.revoke(token);
        await controller.store.clearToken();
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    }, skip: !enabled);
  }
}
