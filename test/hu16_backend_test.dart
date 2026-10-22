import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';

import 'hu05_test.dart' as auth;

void main() {
  test(
    'HU-16 Laravel real: misma identidad, muestra ajena, código inválido y revocación',
    () async {
      expect(AppConfig.apiBaseUrl, 'http://127.0.0.1:18076/api/v1');
      final controller = AppController(secureStore: auth.Store());
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.login(
        email: 'quimico.a@example.test',
        password: 'Ficticia-TT01-2026!',
      );
      const tenant = '10000000-0000-4000-8000-000000000100';
      await controller.selectLaboratory(tenant);
      final result = await controller.labApi.resolveSample(
        'FICTICIA-A-001',
        laboratoryId: tenant,
      );
      expect(result.target.sampleId, '10000000-0000-4000-8000-000000000120');
      expect(result.target.patientId, '10000000-0000-4000-8000-000000000114');
      expect(result.target.orderId, '10000000-0000-4000-8000-000000000118');
      expect(result.target.detailIds, ['10000000-0000-4000-8000-000000000119']);
      expect(result.order.summary.patientName, 'Paciente ficticio A');
      expect(result.order.patientFolio, isNotEmpty);
      final direct = await controller.apiClient.get(
        '/muestras/resolver',
        query: {'codigo': 'FICTICIA-A-001'},
      );
      expect(direct['data']['id'], result.sample.id);
      expect(direct['data']['paciente']['id'], result.order.summary.patientId);
      for (final code in ['FICTICIA-B-001', 'INEXISTENTE']) {
        await expectLater(
          controller.labApi.resolveSample(code, laboratoryId: tenant),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'status', 404),
          ),
        );
      }
      await expectLater(
        controller.labApi.resolveSample(
          'FICTICIA-A-001 ',
          laboratoryId: tenant,
        ),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'CODIGO_INVALIDO'),
        ),
      );
      await controller.logout();
      await expectLater(
        controller.labApi.resolveSample('FICTICIA-A-001', laboratoryId: tenant),
        throwsA(isA<ApiException>()),
      );
    },
    skip: !const bool.fromEnvironment('RUN_HU16_BACKEND_ACCEPTANCE'),
  );
}
