import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/models/ai_capture.dart';
import 'package:labflow_mobile/services/ai_capture_api.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';

import 'hu05_test.dart' as auth;
import 'hu21_capture_test.dart' as ai;

void main() {
  test(
    'HU-21 Laravel real: recepción, worker, imagen privada, revisión y borrador compartido',
    () async {
      expect(AppConfig.apiBaseUrl, 'http://127.0.0.1:18081/api/v1');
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
        'FICTICIA-HU21-001',
        laboratoryId: tenant,
      );
      final draft = await controller.labApi.resultsDraft(sample.target);
      final api = AiCaptureApi(controller.apiClient);
      final photo = await ai.fixturePhoto();
      final key = aiRequestId();
      final detail = draft.studies.single.id;
      final received = await api.upload(draft, detail, photo, key);
      final retry = await api.upload(draft, detail, photo, key);
      expect(retry.id, received.id);
      expect(received.state, 'recibida');
      final started = await api.process(draft, received, photo);
      expect(started.state, 'pendiente');
      final again = await api.process(draft, received, photo);
      expect(again.id, started.id);
      final http = HttpClient();
      try {
        final response = await (await http.postUrl(
          Uri.parse('http://127.0.0.1:18081/__hu21/worker'),
        )).close();
        await response.drain<void>();
        expect(response.statusCode, 200);
      } finally {
        http.close(force: true);
      }
      final completed = await api.status(draft, started);
      expect(completed.state, 'completado');
      expect(completed.proposals, hasLength(3));
      expect(await api.image(completed), isNotEmpty);
      final number = completed.proposals.singleWhere(
        (p) => p.field.type == 'numero',
      );
      final text = completed.proposals.singleWhere(
        (p) => p.field.type == 'texto',
      );
      final selection = completed.proposals.singleWhere(
        (p) => p.field.type == 'seleccion',
      );
      expect(number.value, '80');
      expect(text.value, isNull);
      expect(selection.value, isNull);
      final attempt = AiReviewAttempt(
        draft: draft,
        execution: completed,
        decisions: [
          AiDecision(number, 'aceptada', '85'),
          AiDecision(text, 'rechazada', null),
        ],
        confirmWarnings: false,
      );
      final (reviewed, saved) = await api.confirm(attempt);
      expect(saved.revision, 1);
      expect(saved.values[number.field.key], '85');
      expect(
        reviewed.proposals.singleWhere((p) => p.id == number.id).confirmedValue,
        '85',
      );
      expect(
        reviewed.proposals.singleWhere((p) => p.id == selection.id).decision,
        'pendiente',
      );
      final (same, sameDraft) = await api.confirm(attempt);
      expect(same.revision, reviewed.revision);
      expect(sameDraft.revision, 1);
      await expectLater(
        api.confirm(
          AiReviewAttempt(
            draft: draft,
            execution: completed,
            decisions: [AiDecision(number, 'aceptada', '99')],
            confirmWarnings: false,
          ),
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'conflict', 409),
        ),
      );
      final webDraft = await controller.labApi.resultsDraft(sample.target);
      expect(webDraft.values[number.field.key], '85');
      expect(webDraft.revision, 1);
      await controller.logout();
    },
    skip: !const bool.fromEnvironment('RUN_HU21_BACKEND_ACCEPTANCE'),
  );
}
