import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/models/result_draft.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';

import 'hu05_test.dart' as auth;

void main() {
  test(
    'HU-18 Laravel real: tipos, borrador parcial, reintento, conflicto y lectura compartida',
    () async {
      expect(AppConfig.apiBaseUrl, 'http://127.0.0.1:18078/api/v1');
      final controller = AppController(secureStore: auth.Store());
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.login(
        email: 'quimico.a@example.test',
        password: 'Ficticia-TT01-2026!',
      );
      const tenant = '10000000-0000-4000-8000-000000000100';
      await controller.selectLaboratory(tenant);
      final sample = await controller.labApi.resolveSample(
        'FICTICIA-HU18-001',
        laboratoryId: tenant,
      );
      final draft = await controller.labApi.resultsDraft(sample.target);
      expect(draft.revision, 0);
      expect(draft.canEdit, true);
      expect(draft.fields.map((f) => f.type).toSet(), {
        'numero',
        'texto',
        'seleccion',
      });
      final number = draft.fields.firstWhere((f) => f.type == 'numero');
      expect(number.unit, 'mg/dL');
      expect(number.references.single, contains('70 a 100'));
      final first = DraftSaveAttempt(
        draft: draft,
        values: [DraftValue(number, '80,50')],
        confirmWarnings: false,
      );
      final saved = await controller.labApi.saveResultsDraft(first);
      expect(saved.values[number.key], '80.50');
      expect(saved.revision, 1);
      final retry = await controller.labApi.saveResultsDraft(first);
      expect(retry.revision, 1);
      expect(retry.savedAt, saved.savedAt);
      await expectLater(
        controller.labApi.saveResultsDraft(
          DraftSaveAttempt(
            draft: draft,
            values: [DraftValue(number, '90')],
            confirmWarnings: false,
          ),
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'conflict', 409),
        ),
      );
      final text = saved.fields.firstWhere((f) => f.type == 'texto');
      final selection = saved.fields.firstWhere((f) => f.type == 'seleccion');
      final all = await controller.labApi.saveResultsDraft(
        DraftSaveAttempt(
          draft: saved,
          values: [
            DraftValue(text, 'Capturado desde móvil HU18'),
            DraftValue(selection, 'Negativo'),
          ],
          confirmWarnings: false,
        ),
      );
      final reopened = await controller.labApi.resultsDraft(sample.target);
      expect(reopened.revision, 2);
      expect(reopened.values, all.values);
      expect(reopened.values[number.key], '80.50');
      expect(reopened.values[text.key], 'Capturado desde móvil HU18');
      expect(reopened.values[selection.key], 'Negativo');
      expect(reopened.savedAt, isNotNull);
      await controller.logout();
    },
    skip: !const bool.fromEnvironment('RUN_HU18_BACKEND_ACCEPTANCE'),
  );
}
