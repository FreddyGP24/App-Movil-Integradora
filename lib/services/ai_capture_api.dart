import 'dart:typed_data';

import '../models/ai_capture.dart';
import '../models/result_draft.dart';
import 'ai_photo.dart';
import 'api_client.dart';

class AiCaptureApi {
  const AiCaptureApi(this.client);
  final ApiClient client;
  String _order(ResultDraft draft) =>
      '/ordenes/${Uri.encodeComponent(draft.target.orderId)}';
  String _execution(String id) => '/ia/${Uri.encodeComponent(id)}';
  AiExecution _parse(
    Map<String, dynamic> response,
    ResultDraft draft,
    String detail, {
    String? expectedId,
  }) {
    try {
      return AiExecution.parse(response, draft, detail, expectedId: expectedId);
    } on FormatException {
      throw ApiException(
        'La propuesta no corresponde a la muestra o tiene un formato inválido.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<AiExecution> upload(
    ResultDraft draft,
    String detail,
    AiPhoto photo,
    String key,
  ) async {
    final study = draft.aiStudies.where((s) => s.id == detail).firstOrNull;
    if (!draft.canEdit || draft.token == null || study == null) {
      throw ApiException('Revisa la identidad y el estudio de la muestra.');
    }
    final response = await client.uploadImage(
      '${_order(draft)}/ia',
      fields: {
        'detalle_orden_id': detail,
        'muestra_id': draft.target.sampleId,
        'confirmar_identidad': '1',
        'identidad_token': draft.token!,
        'contenido_anonimizado': '1',
        'solo_numericos': '1',
      },
      bytes: photo.bytes,
      idempotencyKey: key,
    );
    final data = response['data'];
    if (study.fields.length != study.numericFields.length &&
        (data is! Map || data['solo_numericos'] != true)) {
      throw ApiException(
        'Actualiza la API para poder usar fotos en estudios con campos de distintos tipos. Puedes capturar los valores manualmente.',
        statusCode: 422,
      );
    }
    return _parse(response, draft, detail);
  }

  Future<AiExecution> process(
    ResultDraft draft,
    AiExecution execution,
    AiPhoto photo,
  ) async => _parse(
    await client.post(
      '${_execution(execution.id)}/procesar',
      data: {
        'confirmar_identidad': true,
        'identidad_token': draft.token,
        'confirmar_piloto_ficticio': true,
        'recorte': {'x': 0, 'y': 0, 'ancho': photo.width, 'alto': photo.height},
        'ocultar': <Object>[],
      },
    ),
    draft,
    execution.detailId,
    expectedId: execution.id,
  );
  Future<AiExecution> status(ResultDraft draft, AiExecution execution) async =>
      _parse(
        await client.get(_execution(execution.id)),
        draft,
        execution.detailId,
        expectedId: execution.id,
      );
  Future<Uint8List> image(AiExecution execution) =>
      client.bytes('${_execution(execution.id)}/imagen?version=preparada');

  Future<(AiExecution, ResultDraft)> confirm(AiReviewAttempt attempt) async {
    final response = await client.post(
      '${_order(attempt.draft)}${_execution(attempt.execution.id)}/confirmar',
      data: attempt.toJson(),
      idempotencyKey: attempt.requestId,
    );
    try {
      final data = response['data'] as Map;
      final draft = ResultDraft.fromResponse({
        'data': data['borrador'],
      }, attempt.draft.target);
      final execution = AiExecution.parse(
        {'data': data['propuesta']},
        draft,
        attempt.execution.detailId,
        expectedId: attempt.execution.id,
      );
      final accepted = attempt.decisions
          .where((d) => d.decision == 'aceptada')
          .toList();
      if (execution.revision != attempt.execution.revision + 1 ||
          draft.revision !=
              attempt.draft.revision + (accepted.isEmpty ? 0 : 1)) {
        throw const FormatException();
      }
      for (final decision in attempt.decisions) {
        final row = execution.proposals.singleWhere(
          (p) => p.id == decision.proposal.id,
        );
        if (row.decision != decision.decision ||
            (decision.decision == 'aceptada' &&
                (row.field.normalize(row.confirmedValue) !=
                        row.field.normalize(decision.value) ||
                    row.field.normalize(draft.values[row.field.key]) !=
                        row.field.normalize(decision.value)))) {
          throw const FormatException();
        }
      }
      return (execution, draft);
    } catch (_) {
      throw ApiException(
        'No se pudo verificar el guardado. Reintenta la misma confirmación.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }
}
