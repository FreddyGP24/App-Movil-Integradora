import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';

// El titular introduce su contraseña en el teléfono. Nunca se compila ni se registra.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('TT-04: nube real, aislamiento A/B y revocación desde Android', (
    tester,
  ) async {
    final previousPointerMode = binding.shouldPropagateDevicePointerEvents;
    binding.shouldPropagateDevicePointerEvents = true;
    addTearDown(() {
      binding.shouldPropagateDevicePointerEvents = previousPointerMode;
    });
    expect(
      AppConfig.apiBaseUrl,
      'https://labflow-saas-production.up.railway.app/api/v1',
    );
    final controller = AppController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(LabFlowApp(controller: controller));
    await tester.runAsync(() async {
      await controller.initialize().timeout(const Duration(seconds: 30));
      if (controller.signedIn) await controller.logout();
    });
    await tester.pumpAndSettle();
    const expectedAccount = String.fromEnvironment('TT04_TEST_ACCOUNT');
    if (expectedAccount.isNotEmpty) {
      await tester.enterText(find.byType(TextFormField).first, expectedAccount);
    }
    Future<void> until(bool Function() ready, {int seconds = 45}) async {
      final limit = DateTime.now().add(Duration(seconds: seconds));
      while (!ready() && DateTime.now().isBefore(limit)) {
        await tester.pump(const Duration(milliseconds: 250));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(ready(), true, reason: 'No se alcanzó el estado esperado.');
      await tester.pumpAndSettle();
    }

    // ignore: avoid_print
    print('TT04_ACCEPTANCE_WAITING_FOR_USER_LOGIN');
    await until(() => controller.signedIn, seconds: 300);
    binding.shouldPropagateDevicePointerEvents = false;
    if (expectedAccount.isNotEmpty) {
      expect(
        controller.user!.email,
        expectedAccount,
        reason:
            'Usa la cuenta de aceptación con acceso a los dos laboratorios ficticios.',
      );
    }
    // ignore: avoid_print
    print(
      'ACCEPTANCE_LABS ${controller.laboratories.map((l) => '${l.id}:${l.name}:${l.role}').join(', ')}',
    );
    if (controller.authenticated) controller.chooseLaboratory();
    await tester.pumpAndSettle();
    await binding.convertFlutterSurfaceToImage();
    await tester.pump();
    final results = <Map<String, Object?>>[];
    const controls = [
      (
        'A',
        '01a158db-2a68-714e-83d1-122fe5b4dc91',
        '01a158d8-16ad-71bc-a0cb-aaabf32c2ced',
      ),
      (
        'B',
        '01a158d8-16ad-71bc-a0cb-aaabf32c2ced',
        '01a158db-2a68-714e-83d1-122fe5b4dc91',
      ),
    ];
    for (final control in controls) {
      final lab = controller.laboratories.singleWhere(
        (l) =>
            l.name.trim().toLowerCase() ==
            'laboratorio ficticio tt-03 ${control.$1.toLowerCase()}',
      );
      await tester.tap(find.text(lab.name));
      await until(() => controller.authenticated);
      await until(
        () => find
            .text('Paciente Ficticio Aceptacion TT ${control.$1}')
            .evaluate()
            .isNotEmpty,
      );
      await tester.tap(
        find.text('Paciente Ficticio Aceptacion TT ${control.$1}'),
      );
      await until(
        () =>
            find.text('Expediente del paciente').evaluate().isNotEmpty &&
            find
                .text('Paciente Ficticio Aceptacion TT ${control.$1}')
                .evaluate()
                .isNotEmpty,
      );
      final own = await controller.labApi.patient(control.$2);
      expect(own.$1.id, control.$2);
      await expectLater(
        controller.labApi.patient(control.$3),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'HTTP', 404)
              .having((e) => e.code, 'codigo', 'NO_ENCONTRADO'),
        ),
      );
      await binding.takeScreenshot('paciente-web-laboratorio-${control.$1}');
      results.add({
        'laboratorio': control.$1,
        'paciente_web': control.$2,
        'consulta_propia': 200,
        'consulta_ajena': 404,
      });
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      if (control.$1 == 'A') {
        await tester.tap(find.text('Cambiar laboratorio'));
        await tester.pumpAndSettle();
      }
    }
    final previousToken = await controller.store.readToken();
    await tester.tap(find.text('Cerrar sesión'));
    await until(() => !controller.signedIn);
    expect(await controller.store.readToken(), isNull);
    final replay = await Dio().get<Map<String, dynamic>>(
      '${AppConfig.apiBaseUrl}/auth/me',
      options: Options(
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $previousToken',
        },
        validateStatus: (_) => true,
      ),
    );
    expect(replay.statusCode, 401);
    expect(replay.data?['error']?['codigo'], 'NO_AUTENTICADO');
    await binding.takeScreenshot('sesion-cerrada-android');
    binding.reportData = {
      ...?binding.reportData,
      'task': 'TT-04.04',
      'api_base': AppConfig.apiBaseUrl,
      'results': results,
      'logout': true,
      'secure_token_removed': true,
      'revoked_token_http': 401,
    };
  }, timeout: const Timeout(Duration(minutes: 10)));
}
