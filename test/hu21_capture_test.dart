import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/ai_capture.dart';
import 'package:labflow_mobile/models/result_draft.dart';
import 'package:labflow_mobile/services/ai_capture_editor.dart';
import 'package:labflow_mobile/services/ai_photo.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'hu18_draft_test.dart' as draft;

Future<AiPhoto> fixturePhoto({int width = 200, int height = 200}) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xffff0000),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return AiPhoto(data!.buffer.asUint8List(), width, height);
}

Map<String, dynamic> proposalResponse({
  String state = 'completado',
  int revision = 0,
  Map<String, String> decisions = const {},
  Map<String, String?> values = const {},
  bool numberMissing = false,
  Map<String, dynamic>? summary,
  String? unitlessReading,
  Map<String, String>? numericReading,
}) => {
  'data': {
    'id': 'execution-1',
    'tenant_id': 'a',
    'orden_clinica_id': 'order-a',
    'detalle_orden_id': 'detail-1',
    'muestra_id': 'sample-1',
    'estado': state,
    'solo_numericos': true,
    'revision_propuestas': revision,
    'codigo_error': null,
    if (state == 'completado' && summary != null) 'resumen_extraccion': summary,
    'propuestas': state != 'completado'
        ? []
        : [
            {
              'id': 'proposal-numero',
              'detalle_orden_id': 'detail-1',
              'parametro_id': 'numero-1',
              if (unitlessReading != null) ...{
                'texto_leido': unitlessReading,
                'valor_propuesto': null,
                'unidad_leida': null,
                'estado_extraccion': 'ambiguo',
                'motivo_pendiente': 'UNIDAD_AUSENTE',
              } else ...{
                'texto_leido': numberMissing ? null : '80 mg/dL',
                'valor_propuesto': numberMissing ? null : '80',
                'unidad_leida': numberMissing ? null : 'mg/dL',
                'estado_extraccion': numberMissing ? 'ausente' : 'legible',
                'motivo_pendiente': numberMissing ? 'DATO_AUSENTE' : null,
                ...?numericReading,
              },
              'decision': decisions['proposal-numero'] ?? 'pendiente',
              'valor_confirmado': values['detail-1:numero-1'],
            },
          ],
  },
};

class AiServer {
  AiServer(this.photo);
  final AiPhoto photo;
  final drafts = draft.DraftServer();
  final uploads = <RequestOptions>[],
      processes = <RequestOptions>[],
      confirmations = <RequestOptions>[];
  final bodies = <String>[];
  final receipts = <String, String>{};
  final decisions = <String, String>{};
  int proposalRevision = 0;
  String state = 'pendiente';
  bool loseUpload = false, loseProcess = false, loseConfirm = false;
  bool denyImage = false, brokenStatus = false;
  bool numberMissing = false, legacyUpload = false;
  String? unitlessReading;
  Map<String, String>? numericReading;
  Map<String, dynamic>? summary;
  String? processLimit;
  bool processIdentityExpired = false;
  Map<String, List<String>>? reject;
  Completer<void>? reading, release;

  Map<String, dynamic> get response => proposalResponse(
    state: state,
    revision: proposalRevision,
    decisions: decisions,
    values: drafts.values,
    numberMissing: numberMissing,
    unitlessReading: unitlessReading,
    numericReading: numericReading,
    summary: summary,
  );
  Future<ResponseBody>? handle(RequestOptions request) {
    if (request.path.endsWith('/borrador')) return drafts.handle(request);
    if (request.path == '/ordenes/order-a/ia') return upload(request);
    if (request.path == '/ia/execution-1/procesar') return process(request);
    if (request.path == '/ia/execution-1') return status(request);
    if (request.path.startsWith('/ia/execution-1/imagen')) {
      return Future.value(
        denyImage
            ? auth.json({
                'error': {'codigo': 'SIN_PERMISO'},
              }, 403)
            : ResponseBody.fromBytes(
                photo.bytes,
                200,
                headers: {
                  'content-type': ['image/png'],
                },
              ),
      );
    }
    if (request.path == '/ordenes/order-a/ia/execution-1/confirmar') {
      return confirm(request);
    }
    return null;
  }

  Future<ResponseBody> upload(RequestOptions request) async {
    uploads.add(request);
    if (loseUpload) {
      loseUpload = false;
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.receiveTimeout,
      );
    }
    final response = proposalResponse(state: 'recibida');
    if (legacyUpload) response['data'].remove('solo_numericos');
    return auth.json(response, uploads.length == 1 ? 201 : 200);
  }

  Future<ResponseBody> process(RequestOptions request) async {
    processes.add(request);
    if (loseProcess) {
      loseProcess = false;
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.receiveTimeout,
      );
    }
    if (processLimit != null) {
      return auth.json({
        'error': {'codigo': processLimit},
      }, 429);
    }
    if (processIdentityExpired) {
      return auth.json({
        'error': {
          'campos': {
            'identidad_token': ['La confirmación venció.'],
          },
        },
      }, 422);
    }
    return auth.json(response, 202);
  }

  Future<ResponseBody> status(RequestOptions request) async {
    reading?.complete();
    await release?.future;
    if (brokenStatus) {
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.connectionError,
      );
    }
    return auth.json(response);
  }

  Future<ResponseBody> confirm(RequestOptions request) async {
    confirmations.add(request);
    bodies.add(jsonEncode(request.data));
    if (reject != null) {
      return auth.json({
        'error': {'codigo': 'VALIDACION', 'campos': reject},
      }, 422);
    }
    final body = request.data as Map;
    final key = request.headers['Idempotency-Key'] as String;
    if (!receipts.containsKey(key)) {
      if (body['revision_borrador'] != drafts.revision ||
          body['revision_propuestas'] != proposalRevision) {
        return auth.json({
          'error': {'codigo': 'CONFLICTO'},
        }, 409);
      }
      var accepted = false;
      for (final row in body['decisiones']) {
        final id = row['propuesta_id'] as String;
        decisions[id] = row['decision'] as String;
        if (row['decision'] == 'aceptada') {
          drafts.values['detail-1:${id.substring('proposal-'.length)}-1'] =
              row['valor'] as String;
          accepted = true;
        }
      }
      if (accepted) drafts.revision++;
      proposalRevision++;
      receipts[key] = jsonEncode(body);
    } else if (receipts[key] != jsonEncode(body)) {
      return auth.json({}, 409);
    }
    if (loseConfirm) {
      loseConfirm = false;
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.receiveTimeout,
      );
    }
    return auth.json({
      'data': {
        'propuesta': response['data'],
        'borrador': draft.draftResponse(
          revision: drafts.revision,
          values: drafts.values,
        )['data'],
      },
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AiPhoto photo;
  late auth.Harness h;
  late AiServer server;
  late AiCaptureEditor editor;
  setUpAll(() async {
    photo = await fixturePhoto();
  });
  setUp(() async {
    h = auth.Harness();
    await listing.ready(h);
    server = AiServer(photo);
    h.server.handler = server.handle;
    editor = AiCaptureEditor(
      h.controller,
      draft.target,
      pollInterval: const Duration(hours: 1),
    );
    await editor.load();
  });
  tearDown(() {
    editor.dispose();
  });
  Future<void> send() async {
    editor.setPhoto(photo);
    editor.confirmFictitious(true);
    editor.confirmIdentity(true);
    await editor.send();
  }

  Future<void> complete() async {
    await send();
    server.state = 'completado';
    await editor.refresh();
  }

  Map<String, dynamic> highlightedSummary(List<String> parameters) => {
    'equipo': {'tipo': 'panel', 'marca': null, 'modelo': null},
    'avisos': ['FALTAN_RESULTADOS'],
    'requeridos': parameters.length,
    'requeridos_detectados': 0,
    'lectura_destacada': {
      'valor': '0.70',
      'unidad': 'mg/dL',
      'parametros': parameters,
    },
  };

  test(
    'La corrección de una lectura convertida se guarda en la unidad del estudio',
    () async {
      server.numberMissing = true;
      server.summary = {
        'equipo': {'tipo': 'medidor_individual'},
        'avisos': ['FALTAN_RESULTADOS'],
        'requeridos': 1,
        'requeridos_detectados': 0,
        'lectura_destacada': {
          'valor': '105',
          'unidad': 'µmol/L',
          'parametros': ['numero-1'],
          'valor_revision': '1.1877828',
          'unidad_revision': 'mg/dL',
        },
      };
      await complete();
      final row = editor.execution!.proposals.single;
      final conversion = editor.execution!.summary!.conversions[row.field.id]!;
      expect(conversion.originalValue, '105');
      expect(conversion.originalUnit, 'µmol/L');
      editor.change(row, '105');
      expect(editor.values[row.id], '1.1877828');
      editor.decide(row, 'aceptada');
      editor.confirmIdentity(true);
      editor.toggleConversionCorrection(row);
      expect(editor.canConfirm, isFalse);
      expect(editor.decisions, isEmpty);
      editor.change(row, '0,93');
      await editor.refresh(userRequested: true);
      final refreshed = editor.execution!.proposals.single;
      expect(editor.correctingConversion(refreshed), isTrue);
      expect(editor.values[refreshed.id], '0,93');
      editor.decide(refreshed, 'aceptada');
      editor.confirmIdentity(true);
      await editor.confirm();
      expect(server.drafts.values['detail-1:numero-1'], '0.93');
      expect(editor.correctingConversion(refreshed), isFalse);
    },
  );

  test(
    'Una lectura sin unidad conserva la coma y respeta cambios manuales al consultar',
    () async {
      server.unitlessReading = ' C = 0,700 ';
      await complete();
      final row = editor.execution!.proposals.single;
      expect(editor.values[row.id], '0,700');
      expect(row.value, isNull);
      expect(editor.decisions, isEmpty);
      editor.change(row, '0,65');
      await editor.refresh(userRequested: true);
      expect(editor.values[row.id], '0,65');
      editor.change(editor.execution!.proposals.single, '');
      await editor.refresh(userRequested: true);
      expect(editor.values[row.id], '');
      expect(server.confirmations, isEmpty);
    },
  );

  test(
    'Una inicial o un par A/C sólo sugieren una cifra del parámetro visible',
    () {
      String? read(
        String name,
        String text, {
        String reason = 'UNIDAD_AUSENTE',
        String? warning,
      }) {
        final form = draft.draftResponse();
        form['data']['estudios'][0]['parametros'][0]['nombre'] = name;
        final response = proposalResponse(
          unitlessReading: text,
          summary: {
            'equipo': {'tipo': 'otro'},
            'avisos': ['FALTAN_RESULTADOS', ?warning],
            'requeridos': 1,
            'requeridos_detectados': 0,
          },
        );
        response['data']['propuestas'][0]['motivo_pendiente'] = reason;
        final result = AiExecution.parse(
          response,
          ResultDraft.fromResponse(form, draft.target),
          'detail-1',
        );
        return result.unitlessLiteral(result.proposals.single);
      }

      const line = 'CRE A=0.014 C=0.70';
      expect(read('Creatinina en Sangre', line), '0.70');
      expect(
        read('Creatinina', 'Prueba: CRE\nResult: A=0,014 C=0,700'),
        '0,700',
      );
      expect(
        read('Urea', 'UREA A=0.112 C=55.3459', reason: 'PERFIL_REQUERIDO'),
        '55.3459',
      );
      expect(read('Glucosa', 'G=92,00'), '92,00');
      expect(read('Glucosa', 'g. 92'), '92');
      expect(read('Triglicéridos', 'T: 138.5'), '138.5');
      expect(read('Colesterol total', line), isNull);
      expect(read('Creatina', line), isNull);
      expect(read('Glucosa', 'U 92'), isNull);
      expect(read('Albúmina', 'A=0.014'), isNull);
      expect(read('Creatinina', line, reason: 'DATO_AMBIGUO'), isNull);
      expect(read('Creatinina', line, warning: 'MUESTRA_AMBIGUA'), isNull);
      for (final text in [
        'A=0.014 C=0.70',
        'CRE A=0.014 C=<0.70',
        '$line C=0.80',
        '$line mg/L',
        'CRE A=0.014',
        'CRE A=0.014 C=0.70-1.10',
      ]) {
        expect(read('Creatinina', text), isNull, reason: text);
      }
    },
  );

  test('No extrae cifras sueltas de una lectura dudosa o de otra muestra', () {
    String? literal(String text, {String? reason, String? warning}) {
      final response = proposalResponse(
        unitlessReading: text,
        summary: {
          'equipo': {'tipo': 'medidor_individual'},
          'avisos': ['FALTAN_RESULTADOS', ?warning],
          'requeridos': 1,
          'requeridos_detectados': 0,
        },
      );
      if (reason != null) {
        response['data']['propuestas'][0]['motivo_pendiente'] = reason;
      }
      final result = AiExecution.parse(response, editor.draft!, 'detail-1');
      return result.unitlessLiteral(result.proposals.single);
    }

    expect(literal('Resultado: 12.30'), '12.30');
    expect(literal('228'), '228');
    for (final text in [
      'C=0.70 C=0.80',
      'A=0.014 C=0.70',
      'Índice: 2',
      'C=<0.70',
      'C=0.70 mg/dL',
      '0.60 - 1.10',
      'GLU=90',
      'C=0,7.1',
    ]) {
      expect(literal(text), isNull, reason: text);
    }
    for (final reason in [
      'DATO_AMBIGUO',
      'UNIDAD_NO_COINCIDE',
      'ANALITO_NO_COINCIDE',
      'PERFIL_REQUERIDO',
    ]) {
      expect(literal('C=0.70', reason: reason), isNull);
    }
    for (final warning in [
      'NO_CORRESPONDE',
      'MUESTRA_AMBIGUA',
      'IMAGEN_ILEGIBLE',
    ]) {
      expect(literal('C=0.70', warning: warning), isNull);
    }
  });

  test(
    'Una sugerencia explícita tiene prioridad sobre el texto sin unidad',
    () async {
      server.unitlessReading = 'C=1.00';
      server.summary = highlightedSummary(['numero-1']);
      await complete();
      expect(editor.values['proposal-numero'], '0.70');
      expect(
        editor.usesHighlighted(editor.execution!.proposals.single),
        isTrue,
      );
    },
  );

  test(
    'La lectura destacada llena la revisión y conserva el borrador hasta confirmar',
    () async {
      server.numberMissing = true;
      server.summary = highlightedSummary(['numero-1']);
      server.proposalRevision = 1;
      server.drafts.revision = 1;
      server.drafts.values['detail-1:numero-1'] = '0.95';
      await editor.load();
      await complete();

      final row = editor.execution!.proposals.single;
      expect(editor.values[row.id], '0.70');
      expect(editor.canUseHighlighted(row), isFalse);
      expect(server.confirmations, isEmpty);
      expect(server.drafts.values['detail-1:numero-1'], '0.95');
      editor.decide(row, 'aceptada');
      await editor.confirm();
      expect(server.confirmations, isEmpty);
      editor.confirmIdentity(true);
      await editor.confirm();
      expect(server.confirmations, hasLength(1));
      expect(server.drafts.values['detail-1:numero-1'], '0.70');
      expect(server.drafts.revision, 2);
    },
  );

  test(
    'Con varios campos el Químico elige dónde colocar una sola lectura',
    () async {
      server.numberMissing = true;
      server.summary = highlightedSummary(['numero-1', 'otro-1']);
      final current = draft.draftResponse();
      final parameters = current['data']['estudios'][0]['parametros'] as List;
      parameters.add({
        ...Map<String, dynamic>.from(parameters.first as Map),
        'id': 'otro-1',
        'nombre': 'Otro parámetro',
      });
      h.server.handler = (request) {
        if (request.path.endsWith('/borrador')) {
          return Future.value(auth.json(current));
        }
        if (request.path == '/ia/execution-1' && server.state == 'completado') {
          final response = server.response;
          final first = Map<String, dynamic>.from(
            (response['data']['propuestas'] as List).single as Map,
          );
          response['data']['propuestas'] = [
            first,
            {...first, 'id': 'proposal-otro', 'parametro_id': 'otro-1'},
          ];
          return Future.value(auth.json(response));
        }
        return server.handle(request);
      };
      await editor.load();
      await complete();

      expect(editor.execution?.state, 'completado', reason: editor.error);
      final proposals = editor.execution!.proposals;
      expect(proposals, hasLength(2));
      final [first, second] = proposals;
      expect(editor.values.values, everyElement(isNull));
      expect(editor.canUseHighlighted(second), isTrue);
      editor.useHighlighted(second);
      expect(editor.values[second.id], '0.70');
      expect(editor.values[first.id], isNull);
      expect(editor.canUseHighlighted(first), isFalse);
      expect(editor.canConfirm, isFalse);
      expect(server.confirmations, isEmpty);

      // Without a field-specific suggestion the same text cannot pick a row.
      server.summary = null;
      server.unitlessReading = 'C=0.70';
      server.proposalRevision++;
      await editor.refresh(userRequested: true);
      expect(editor.execution!.proposals, hasLength(2));
      expect(editor.execution!.proposals.first.text, 'C=0.70');
      expect(editor.values.values, everyElement(isNull));
    },
  );

  test(
    'Un panel puede proponer un valor y rellenar otro para revisión',
    () async {
      final current = draft.draftResponse();
      final fields = current['data']['estudios'][0]['parametros'] as List;
      fields.add({
        ...Map<String, dynamic>.from(fields.first as Map),
        'id': 'creatinina-1',
        'nombre': 'Creatinina',
      });
      server.summary = {
        'equipo': {'tipo': 'panel', 'marca': null, 'modelo': null},
        'avisos': ['FALTAN_RESULTADOS'],
        'requeridos': 2,
        'requeridos_detectados': 1,
        'lectura_pendiente': {
          'valor': '0.70',
          'unidad': null,
          'parametros': ['creatinina-1'],
          'contexto': 'marcador_c',
        },
      };
      h.server.handler = (request) {
        if (request.path.endsWith('/borrador')) {
          return Future.value(auth.json(current));
        }
        if (request.path == '/ia/execution-1' && server.state == 'completado') {
          final response = server.response;
          final proposals = response['data']['propuestas'] as List;
          response['data']['propuestas'] = [
            proposals.single,
            {
              'id': 'proposal-creatinina',
              'detalle_orden_id': 'detail-1',
              'parametro_id': 'creatinina-1',
              'texto_leido': 'CRE A=0.014 C=0.70',
              'valor_propuesto': null,
              'estado_extraccion': 'ambiguo',
              'motivo_pendiente': 'PERFIL_REQUERIDO',
              'decision': 'pendiente',
            },
          ];
          return Future.value(auth.json(response));
        }
        return server.handle(request);
      };
      await editor.load();
      await complete();
      expect(editor.execution?.state, 'completado', reason: editor.error);
      expect(editor.values, {
        'proposal-numero': '80',
        'proposal-creatinina': '0.70',
      });
      expect(editor.decisions, isEmpty);
      expect(server.confirmations, isEmpty);
    },
  );

  test('HU-21.01 identidad y declaración explícitas antes de enviar', () async {
    editor.setPhoto(photo);
    await editor.send();
    expect(server.uploads, isEmpty);
    editor.confirmIdentity(true);
    await editor.send();
    expect(server.uploads, isEmpty);
    editor.confirmFictitious(true);
    await editor.send();
    expect(server.uploads, hasLength(1));
    final form = server.uploads.single.data as FormData;
    expect(
      Map.fromEntries(form.fields),
      containsPair('muestra_id', 'sample-1'),
    );
    expect(
      Map.fromEntries(form.fields),
      containsPair('detalle_orden_id', 'detail-1'),
    );
    expect(form.files.single.value.filename, 'captura.png');
    expect(Map.fromEntries(form.fields), containsPair('solo_numericos', '1'));
    expect(form.files.single.value.contentType.toString(), 'image/png');
    expect(server.uploads.single.headers['Authorization'], 'Bearer token-a');
    expect(server.uploads.single.headers['X-Tenant-Id'], 'a');
    expect(server.processes.single.data['ocultar'], isEmpty);
  });

  test(
    'Una captura estrecha y un recorte se preparan sin perder píxeles',
    () async {
      final image = await fixturePhoto(width: 100, height: 220);
      final upload = await AiPhoto.decode(image.bytes);
      expect((upload.width, upload.height), (150, 220));
      final crop = await upload.prepare(
        const ui.Rect.fromLTWH(25, 40, 100, 100),
        [],
      );
      expect((crop.width, crop.height), (150, 150));
      final codec = await ui.instantiateImageCodec(crop.bytes);
      final frame = (await codec.getNextFrame()).image;
      try {
        final pixels = await frame.toByteData();
        expect(pixels!.getUint32((75 * 150 + 75) * 4), 0xff0000ff);
        expect(pixels.getUint32(0), 0x000000ff);
      } finally {
        frame.dispose();
        codec.dispose();
      }
    },
  );

  test(
    'El servidor indica el motivo del rechazo y permite elegir otra foto',
    () async {
      h.server.handler = (request) => request.path == '/ordenes/order-a/ia'
          ? Future.value(
              auth.json({
                'error': {
                  'codigo': 'VALIDACION',
                  'campos': {
                    'imagen': ['La foto está dañada.'],
                  },
                },
              }, 422),
            )
          : server.handle(request);
      await send();
      expect(editor.errors['imagen'], ['La foto está dañada.']);
      expect(editor.canPrepare, isTrue);
      expect(editor.photo, isNull);
      h.server.handler = server.handle;
      await send();
      expect(server.uploads, hasLength(1));
    },
  );
  test('Una API anterior no procesa la foto de un estudio mixto', () async {
    server.legacyUpload = true;
    await send();
    expect(server.uploads, hasLength(1));
    expect(server.processes, isEmpty);
    expect(editor.error, contains('Actualiza la API'));
  });
  test(
    'HU-21.01 conserva foto al regresar de cámara mientras se valida la sesión',
    () {
      h.controller.checkingSession = true;
      editor.setPhoto(photo);
      expect(editor.photo, same(photo));
      expect(editor.canSend, isFalse);
      h.controller.checkingSession = false;
      expect(editor.canPrepare, isTrue);
      expect(server.uploads, isEmpty);
    },
  );
  test('HU-21.02 reintento de recepción conserva clave y contexto', () async {
    server.loseUpload = true;
    await send();
    expect(editor.canRetrySend, isTrue);
    expect(editor.canPrepare, isFalse);
    await editor.send();
    expect(server.uploads, hasLength(2));
    expect(
      server.uploads[0].headers['Idempotency-Key'],
      server.uploads[1].headers['Idempotency-Key'],
    );
    expect(server.processes, hasLength(1));
  });
  test(
    'HU-21.02 reintento de procesamiento no vuelve a subir imagen',
    () async {
      server.loseProcess = true;
      await send();
      await editor.send();
      expect(server.uploads, hasLength(1));
      expect(server.processes, hasLength(2));
      expect(server.processes[0].data, server.processes[1].data);
    },
  );
  test('HU-21.02 muestra el límite diario y conserva la foto', () async {
    server.processLimit = 'LIMITE_DIARIO_IA';
    await send();
    expect(editor.execution?.state, 'recibida');
    expect(editor.error, contains('límite diario'));
    expect(editor.canRetrySend, isTrue);

    server.state = 'recibida';
    await editor.refresh(userRequested: true);
    expect(editor.error, contains('límite diario'));

    server.processLimit = null;
    server.state = 'pendiente';
    await editor.send();
    expect(editor.execution?.state, 'pendiente');
    expect(editor.canRetrySend, isFalse);
    expect(editor.error, isNull);
    expect(server.uploads, hasLength(1));
    expect(server.processes, hasLength(2));
    expect(server.processes[0].data, server.processes[1].data);
  });

  test('HU-21.02 recupera el progreso tras perder la respuesta', () async {
    server.loseProcess = true;
    await send();
    expect(editor.canRetrySend, isTrue);

    await editor.refresh(userRequested: true);
    expect(editor.execution?.state, 'pendiente');
    expect(editor.canRetrySend, isFalse);
    expect(editor.error, isNull);
    expect(server.processes, hasLength(1));
  });

  test(
    'HU-21.02 permite volver a confirmar la identidad sin subir otra foto',
    () async {
      server.state = 'recibida';
      server.processIdentityExpired = true;
      await send();
      expect(editor.conflict, isTrue);
      expect(editor.canRetrySend, isFalse);

      server.drafts.revision++;
      final (current, received) = (await editor.compare())!;
      editor.useCurrent(current, received);
      expect(editor.canRetrySend, isTrue);

      server.processIdentityExpired = false;
      server.state = 'pendiente';
      await editor.send();
      expect(editor.execution?.state, 'pendiente');
      expect(server.uploads, hasLength(1));
      expect(server.processes.first.data['identidad_token'], 'identity-0');
      expect(server.processes.last.data['identidad_token'], 'identity-1');
    },
  );
  test('HU-21.02 estados y falla no escriben borrador', () async {
    await send();
    expect(editor.execution!.state, 'pendiente');
    server.state = 'en_proceso';
    await editor.refresh();
    expect(editor.execution!.label, 'Procesando');
    server.state = 'fallido';
    await editor.refresh();
    expect(editor.execution!.label, 'Fallido');
    expect(editor.canConfirm, isFalse);
    expect(server.confirmations, isEmpty);
    expect(server.drafts.puts, isEmpty);
  });
  test(
    'HU-21.03 campos ausentes permanecen vacíos y nada se acepta solo',
    () async {
      server.numberMissing = true;
      await complete();
      expect(editor.serverImage, isNotNull);
      expect(editor.decisions, isEmpty);
      expect(editor.values, {'proposal-numero': null});
      expect(editor.canConfirm, isFalse);
      await editor.confirm();
      expect(server.confirmations, isEmpty);
    },
  );
  test('HU-21.03 cambiar valor retira aceptación e identidad', () async {
    await complete();
    final row = editor.execution!.proposals.first;
    editor.decide(row, 'aceptada');
    editor.confirmIdentity(true);
    editor.change(row, '85');
    expect(editor.decisions, isEmpty);
    expect(editor.identityConfirmed, isFalse);
  });
  test(
    'HU-21.04 envía sólo decisiones explícitas y conserva otros campos',
    () async {
      server.drafts.values['detail-1:texto-1'] = 'Observación ficticia';
      await editor.load();
      await complete();
      final row = editor.execution!.proposals.single;
      editor.change(row, '80,50');
      editor.decide(row, 'aceptada');
      editor.confirmIdentity(true);
      await editor.confirm();
      final body = server.confirmations.single.data as Map;
      expect(body['decisiones'], [
        {
          'propuesta_id': 'proposal-numero',
          'decision': 'aceptada',
          'valor': '80.50',
        },
      ]);
      expect(server.drafts.values['detail-1:numero-1'], '80.50');
      expect(server.drafts.values['detail-2:numero-2'], '99');
      expect(server.drafts.values['detail-1:texto-1'], 'Observación ficticia');
      expect(server.drafts.puts, isEmpty);
      expect(editor.message, contains('sin liberar'));
    },
  );
  test('HU-21.04 puede completar un valor numérico ausente', () async {
    server.numberMissing = true;
    await complete();
    final row = editor.execution!.proposals.single;
    editor.change(row, 'Ajena');
    editor.decide(row, 'aceptada');
    editor.confirmIdentity(true);
    await editor.confirm();
    expect(server.confirmations, isEmpty);
    editor.change(row, '85');
    editor.decide(row, 'aceptada');
    editor.confirmIdentity(true);
    await editor.confirm();
    expect(server.drafts.values['detail-1:numero-1'], '85');
  });
  test('HU-21.04 sólo rechazo conserva revisión del borrador', () async {
    await complete();
    editor.decide(editor.execution!.proposals.first, 'rechazada');
    editor.confirmIdentity(true);
    await editor.confirm();
    expect(editor.draft!.revision, 0);
    expect(editor.execution!.revision, 1);
    expect(server.drafts.values['detail-1:numero-1'], isNull);
  });
  test('HU-21.04 advertencias requieren confirmación nueva', () async {
    await complete();
    editor.decide(editor.execution!.proposals.first, 'aceptada');
    editor.confirmIdentity(true);
    server.reject = {
      'confirmar_advertencias': ['Revisa el valor'],
    };
    await editor.confirm();
    expect(editor.warningsNeeded, isTrue);
    expect(editor.canConfirm, isFalse);
    editor.confirmWarnings(true);
    server.reject = null;
    await editor.confirm();
    expect(server.confirmations.last.data['confirmar_advertencias'], isTrue);
  });
  test(
    'HU-21.05 respuesta perdida repite cuerpo/clave sin duplicar revisión',
    () async {
      await complete();
      final row = editor.execution!.proposals.first;
      editor.decide(row, 'aceptada');
      editor.confirmIdentity(true);
      server.loseConfirm = true;
      await editor.confirm();
      expect(editor.uncertain, isTrue);
      expect(editor.canDecide, isFalse);
      editor.change(row, '999');
      expect(editor.values[row.id], '80');
      await editor.confirm();
      expect(server.bodies[0], server.bodies[1]);
      expect(
        server.confirmations[0].headers['Idempotency-Key'],
        server.confirmations[1].headers['Idempotency-Key'],
      );
      expect(server.drafts.revision, 1);
      expect(server.proposalRevision, 1);
      expect(editor.uncertain, isFalse);
    },
  );
  test('HU-21.05 conflicto exige comparar y revisar nuevamente', () async {
    await complete();
    editor.decide(editor.execution!.proposals.first, 'aceptada');
    editor.confirmIdentity(true);
    server.drafts.revision = 1;
    server.drafts.values['detail-1:numero-1'] = '95';
    await editor.confirm();
    expect(editor.conflict, isTrue);
    expect(server.drafts.values['detail-1:numero-1'], '95');
    final current = await editor.compare();
    editor.useCurrent(current!.$1, current.$2);
    expect(editor.decisions, isEmpty);
    expect(editor.draft!.values['detail-1:numero-1'], '95');
    expect(editor.canConfirm, isFalse);
  });
  test(
    'HU-21.05 cambio de laboratorio limpia imagen y descarta respuesta tardía',
    () async {
      await send();
      server.state = 'completado';
      server.reading = Completer();
      server.release = Completer();
      final refresh = editor.refresh();
      await server.reading!.future;
      await h.controller.selectLaboratory('b');
      server.release!.complete();
      await refresh;
      expect(editor.photo, isNull);
      expect(editor.execution, isNull);
      expect(editor.values, isEmpty);
      expect(editor.serverImage, isNull);
      expect(editor.canConfirm, isFalse);
      expect(server.confirmations, isEmpty);
    },
  );
  test(
    'HU-21.05 conexión fallida conserva ejecución y consulta sin reenviar',
    () async {
      await send();
      server.brokenStatus = true;
      await editor.refresh();
      expect(editor.execution!.id, 'execution-1');
      server.brokenStatus = false;
      server.state = 'completado';
      await editor.refresh(userRequested: true);
      expect(editor.serverImage, isNotNull);
      expect(server.uploads, hasLength(1));
      expect(server.processes, hasLength(1));
    },
  );
  test('HU-21.05 imagen privada sin permiso elimina los valores', () async {
    await send();
    server.state = 'completado';
    server.denyImage = true;
    await editor.refresh();
    expect(editor.execution, isNull);
    expect(editor.photo, isNull);
    expect(editor.values, isEmpty);
  });
  for (final key in [
    'tenant_id',
    'orden_clinica_id',
    'detalle_orden_id',
    'muestra_id',
  ]) {
    test('HU-21.05 rechaza propuesta de otro contexto: $key', () {
      final response = proposalResponse();
      response['data'][key] = 'other';
      expect(
        () => AiExecution.parse(response, editor.draft!, 'detail-1'),
        throwsFormatException,
      );
    });
  }
  test('HU-21.03 rechaza parámetros repetidos, ajenos e incompletos', () {
    for (final mode in ['duplicate', 'foreign', 'text', 'missing']) {
      final response = proposalResponse();
      final rows = response['data']['propuestas'] as List;
      if (mode == 'duplicate') rows.add(rows[0]);
      if (mode == 'foreign') rows[0]['parametro_id'] = 'foreign';
      if (mode == 'text') rows[0]['parametro_id'] = 'texto-1';
      if (mode == 'missing') rows.removeLast();
      expect(
        () => AiExecution.parse(response, editor.draft!, 'detail-1'),
        throwsFormatException,
      );
    }
  });
  test(
    'HU-21.01 recorte y cobertura se graban en los píxeles enviados',
    () async {
      final result = await photo.prepare(
        const ui.Rect.fromLTWH(20, 20, 160, 160),
        [const ui.Rect.fromLTWH(20, 20, 30, 30)],
      );
      expect(result.width, 160);
      expect(result.height, 160);
      final codec = await ui.instantiateImageCodec(result.bytes);
      final image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      expect(data!.buffer.asUint8List().sublist(0, 4), [0, 0, 0, 255]);
      expect(
        data.buffer.asUint8List().sublist(
          (100 * 160 + 100) * 4,
          (100 * 160 + 100) * 4 + 4,
        ),
        [255, 0, 0, 255],
      );
      image.dispose();
      codec.dispose();
    },
  );
  test(
    'HU-21.01 rechaza formato falso, archivo grande y recorte pequeño',
    () async {
      await expectLater(
        AiPhoto.decode(Uint8List.fromList([1, 2, 3])),
        throwsException,
      );
      await expectLater(
        AiPhoto.decode(Uint8List(25 * 1024 * 1024 + 1)),
        throwsException,
      );
      await expectLater(
        photo.prepare(const ui.Rect.fromLTWH(0, 0, 40, 40), []),
        throwsException,
      );
      final normalized = await AiPhoto.decode(photo.bytes);
      expect(normalized.width, 200);
    },
  );
}
