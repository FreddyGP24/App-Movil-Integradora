import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/order_consultation.dart';
import 'package:labflow_mobile/models/result_draft.dart';
import 'package:labflow_mobile/services/result_draft_editor.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;

final target = OrderWorkTarget(
  laboratoryId: 'a',
  orderId: 'order-a',
  patientId: 'patient-a',
  sampleId: 'sample-1',
  sampleCode: 'M-RECIPIENTE-1',
  detailIds: ['detail-1'],
);

Map<String, dynamic> draftResponse({
  int revision = 0,
  Map<String, String?> values = const {},
  String status = 'recibida',
  Map<int, List<String>> fieldTypes = const {},
}) => {
  'data': {
    'orden_clinica_id': 'order-a',
    'tenant_id': 'a',
    'estado': 'borrador',
    'editable': true,
    'bloqueo': null,
    'identidad_token': 'identity-$revision',
    'revision': revision,
    'guardado_at': revision == 0 ? null : '2026-10-22T18:00:00Z',
    'orden': {
      'folio': 'ORD-000001',
      'paciente': {
        'id': 'patient-a',
        'folio': 'PAC-000001',
        'nombre_completo': 'Paciente ficticio a',
      },
    },
    'estudios': [
      for (var i = 1; i <= 2; i++)
        {
          'detalle_id': 'detail-$i',
          'estudio_id': 'study-$i',
          'nombre': 'Estudio conservado $i',
          'muestra': {
            'id': 'sample-$i',
            'codigo_barras': 'M-RECIPIENTE-$i',
            'estatus': status,
            'recipiente': 'Tubo $i',
          },
          'parametros': [
            for (final type
                in fieldTypes[i] ?? ['numero', 'texto', 'seleccion'])
              {
                'id': '$type-$i',
                'nombre': 'Parámetro $type $i',
                'tipo_captura': type,
                'requerido': type != 'seleccion',
                'unidad_medida': type == 'numero' ? 'mg/dL' : null,
                'opciones': type == 'seleccion'
                    ? ['Negativo', 'Positivo']
                    : null,
                'referencias': type == 'numero'
                    ? [
                        {
                          'genero_aplica': 'Ambos',
                          'edad_min_dias': 0,
                          'edad_max_dias': 43800,
                          'valor_min': '70.00',
                          'valor_max': '100.00',
                          'texto_referencia': '70 a 100',
                        },
                      ]
                    : [],
              },
          ],
        },
    ],
    'resultados': [
      for (final entry in values.entries)
        {
          'detalle_orden_id': entry.key.split(':')[0],
          'parametro_id': entry.key.split(':')[1],
          'resultado': {
            'tipo': entry.key.split(':')[1].split('-')[0],
            'valor': entry.value,
          },
          'evaluacion': null,
        },
    ],
  },
};

/// Models the shared revision/receipt contract. Real Laravel acceptance is separate.
class DraftServer {
  int revision = 0;
  Map<int, List<String>> fieldTypes = const {};
  final values = <String, String?>{'detail-2:numero-2': '99'};
  final receipts = <String, String>{};
  final puts = <RequestOptions>[];
  final bodies = <String>[];
  bool loseNextResponse = false;
  Map<String, List<String>>? reject;
  int? deny;
  Completer<void>? writing, resume;
  Future<ResponseBody>? handle(RequestOptions request) {
    if (!request.path.endsWith('/borrador')) return null;
    return respond(request);
  }

  Future<ResponseBody> respond(RequestOptions request) async {
    if (deny != null) return auth.json({'message': 'Acceso denegado'}, deny!);
    if (request.method == 'GET') {
      return auth.json(
        draftResponse(
          revision: revision,
          values: values,
          fieldTypes: fieldTypes,
        ),
      );
    }
    puts.add(request);
    bodies.add(jsonEncode(request.data));
    writing?.complete();
    await resume?.future;
    if (reject != null) {
      return auth.json({'message': 'Revisa los datos', 'errors': reject}, 422);
    }
    final body = request.data as Map;
    final key = request.headers['Idempotency-Key'] as String;
    if (receipts[key] != null) {
      if (receipts[key] != jsonEncode(body)) {
        return auth.json({'message': 'Conflicto de solicitud'}, 409);
      }
    } else {
      if (body['revision'] != revision) {
        return auth.json({'message': 'Conflicto de revisión'}, 409);
      }
      for (final row in body['resultados']) {
        final field = '${row['detalle_orden_id']}:${row['parametro_id']}';
        final raw = row['resultado']['valor'] as String?;
        values[field] = row['resultado']['tipo'] == 'numero'
            ? raw?.trim().replaceAll(',', '.')
            : raw?.trim();
      }
      receipts[key] = jsonEncode(body);
      revision++;
    }
    if (loseNextResponse) {
      loseNextResponse = false;
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.receiveTimeout,
      );
    }
    return auth.json(
      draftResponse(revision: revision, values: values, fieldTypes: fieldTypes),
    );
  }
}

void main() {
  late auth.Harness h;
  late DraftServer server;
  late ResultDraftEditor editor;
  setUp(() async {
    h = auth.Harness();
    await listing.ready(h);
    server = DraftServer();
    h.server.handler = server.handle;
    editor = ResultDraftEditor(h.controller, target);
    addTearDown(editor.dispose);
    await editor.load();
  });
  void capture([String value = '80,50']) {
    editor.change(editor.draft!.fields.first, value);
    expect(editor.review(), true);
    editor.confirmIdentity(true);
  }

  test(
    'HU-18.01 respeta tipos, unidades y referencias y limita el formulario al recipiente',
    () {
      final draft = editor.draft!;
      expect(draft.fields.map((f) => f.type), ['numero', 'texto', 'seleccion']);
      expect(draft.fields.first.unit, 'mg/dL');
      expect(
        draft.fields.first.references.single,
        contains('70 a 100 · Ambos'),
      );
      expect(draft.fields.every((f) => f.detailId == 'detail-1'), true);
      expect(draft.values['detail-2:numero-2'], '99');
    },
  );

  test(
    'HU-18.01 rechaza identidades, asociaciones y definiciones incoherentes',
    () {
      for (final mutate in <void Function(Map<String, dynamic>)>[
        (r) => r['data']['tenant_id'] = 'b',
        (r) => r['data']['orden']['paciente']['id'] = 'otro',
        (r) => r['data']['estudios'][0]['muestra']['id'] = 'ajena',
        (r) => r['data']['estudios'][0]['muestra']['codigo_barras'] = 'otro',
        (r) => r['data']['estudios'][0]['parametros'][0]['tipo_captura'] =
            'inventado',
        (r) => r['data']['estudios'][0]['parametros'][2]['opciones'] = [],
        (r) => r['data']['revision'] = -1,
        (r) => r['data']['resultados'] = [
          {
            'detalle_orden_id': 'detail-1',
            'parametro_id': 'numero-1',
            'resultado': {'tipo': 'texto', 'valor': '80'},
          },
        ],
      ]) {
        final response = draftResponse();
        mutate(response);
        expect(
          () => ResultDraft.fromResponse(response, target),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'HU-18.02 exige revisar y confirmar; editar invalida la confirmación',
    () async {
      editor.change(editor.draft!.fields.first, '80');
      await editor.save();
      expect(server.puts, isEmpty);
      editor.review();
      await editor.save();
      expect(server.puts, isEmpty);
      editor.confirmIdentity(true);
      expect(editor.canSave, true);
      editor.edit();
      expect(editor.canSave, false);
      expect(editor.identityConfirmed, false);
      editor.change(editor.draft!.fields.first, 'no-numérico');
      expect(editor.review(), false);
      expect(
        editor.fieldError(editor.draft!.fields.first),
        contains('número válido'),
      );
    },
  );

  test(
    'HU-18.03 guarda parcial con identidad y autor del token, sin liberar ni tocar otra muestra',
    () async {
      capture();
      await editor.save();
      expect(server.revision, 1);
      expect(editor.dirty, false);
      expect(editor.draft!.revision, 1);
      expect(server.values['detail-1:numero-1'], '80.50');
      expect(server.values['detail-2:numero-2'], '99');
      final request = server.puts.single;
      expect(request.headers['Authorization'], 'Bearer token-a');
      expect(request.headers['X-Tenant-Id'], 'a');
      expect(request.data.keys.toSet(), {
        'confirmar_identidad',
        'identidad_token',
        'revision',
        'resultados',
      });
      expect(request.data['resultados'].length, 1);
      expect(request.data['confirmar_identidad'], true);
      expect(
        h.server.requests.any(
          (r) => r.path.contains('liberar') || r.path.contains('release'),
        ),
        false,
      );
      expect(h.store.token, 'token-a');
    },
  );

  test(
    'TT-07 recargar desde IA elimina el aviso de una revisión anterior',
    () async {
      capture('81');
      await editor.save();
      expect(editor.savedMessage, 'Borrador guardado. Revisión 1.');

      server.revision = 2;
      server.values['detail-1:numero-1'] = '80';
      await editor.load();

      expect(editor.draft!.revision, 2);
      expect(editor.values['detail-1:numero-1'], '80');
      expect(editor.savedMessage, isNull);
    },
  );

  test(
    'HU-18.03 muestra errores tanto por índice como por identificador',
    () async {
      capture();
      server.reject = {
        'resultados.0.resultado.valor': ['Límite del servidor'],
      };
      await editor.save();
      expect(
        editor.fieldError(editor.draft!.fields.first),
        'Límite del servidor',
      );
      expect(editor.values['detail-1:numero-1'], '80,50');
      expect(editor.uncertain, false);
      server.reject = {
        'resultados.detail-1.numero-1': ['Valor inválido'],
      };
      await editor.save();
      expect(editor.fieldError(editor.draft!.fields.first), 'Valor inválido');
    },
  );

  test(
    'HU-18.03 confirma advertencias del servidor antes de un nuevo envío',
    () async {
      capture('180');
      server.reject = {
        'confirmar_advertencias': ['Confirma fuera de rango'],
      };
      await editor.save();
      expect(editor.canSave, false);
      expect(editor.warningsNeeded, true);
      final firstKey = server.puts.single.headers['Idempotency-Key'];
      server.reject = null;
      editor.confirmWarnings(true);
      await editor.save();
      expect(server.puts.last.data['confirmar_advertencias'], true);
      expect(server.puts.last.headers['Idempotency-Key'], isNot(firstKey));
      expect(editor.dirty, false);
    },
  );

  test(
    'HU-18.04 respuesta perdida conserva valores y reintenta exactamente una sola operación',
    () async {
      capture();
      server.loseNextResponse = true;
      await editor.save();
      final pending = editor.pending!;
      expect(editor.uncertain, true);
      expect(editor.canChange, false);
      expect(editor.hasUnsaved, true);
      editor.change(editor.draft!.fields.first, '90');
      editor.edit();
      expect(editor.values['detail-1:numero-1'], '80,50');
      await editor.save();
      expect(server.bodies[0], server.bodies[1]);
      expect(server.puts.last.headers['Idempotency-Key'], pending.requestId);
      expect(server.revision, 1);
      expect(server.receipts.length, 1);
      expect(editor.hasUnsaved, false);
    },
  );

  test(
    'HU-18.04 impide doble envío mientras la primera petición está pendiente',
    () async {
      capture();
      server.writing = Completer<void>();
      server.resume = Completer<void>();
      final saving = editor.save();
      await server.writing!.future;
      await editor.save();
      expect(server.puts.length, 1);
      server.resume!.complete();
      await saving;
      expect(editor.hasUnsaved, false);
    },
  );

  test(
    'HU-18.05 conflicto conserva lo local y combina sólo campos modificados tras comparar',
    () async {
      capture();
      server.revision = 1;
      server.values.addAll({
        'detail-1:numero-1': '90',
        'detail-1:texto-1': 'Escrito en web',
      });
      await editor.save();
      expect(editor.conflict, true);
      expect(editor.canSave, false);
      expect(editor.values['detail-1:numero-1'], '80,50');
      await editor.readLatest();
      expect(editor.latest!.values['detail-1:numero-1'], '90');
      expect(editor.useLatest(keepChanges: true), true);
      expect(editor.values['detail-1:texto-1'], 'Escrito en web');
      expect(editor.values['detail-1:numero-1'], '80,50');
      expect(editor.identityConfirmed, false);
      expect(editor.reviewing, false);
      editor.review();
      editor.confirmIdentity(true);
      await editor.save();
      expect(server.revision, 2);
      expect(server.puts.last.data['revision'], 1);
      expect(server.puts.last.data['resultados'].length, 1);
      expect(server.values['detail-1:texto-1'], 'Escrito en web');
    },
  );

  test(
    'HU-18.05 permite descartar cambios y usar el borrador del servidor',
    () async {
      capture();
      server.revision = 1;
      server.values['detail-1:numero-1'] = '90';
      await editor.save();
      await editor.readLatest();
      editor.useLatest(keepChanges: false);
      expect(editor.values['detail-1:numero-1'], '90');
      expect(editor.hasUnsaved, false);
    },
  );

  test('HU-18.05 token vencido exige volver a consultar y confirmar', () async {
    capture();
    server.reject = {
      'identidad_token': ['Venció'],
    };
    await editor.save();
    expect(editor.conflict, true);
    expect(editor.canSave, false);
    await editor.readLatest();
    editor.useLatest(keepChanges: true);
    expect(editor.identityConfirmed, false);
    expect(editor.dirty, true);
  });

  test(
    'HU-18.05 limpia información al cambiar de laboratorio o revocar permisos',
    () async {
      capture();
      await h.controller.selectLaboratory('b');
      expect(editor.contextValid, false);
      expect(editor.values, isEmpty);
      expect(editor.draft, null);
      expect(editor.pending, null);
      await editor.save();
      expect(server.puts, isEmpty);
    },
  );

  test('HU-18.05 descarta respuesta tardía tras cerrar sesión', () async {
    capture();
    server.writing = Completer<void>();
    server.resume = Completer<void>();
    final saving = editor.save();
    await server.writing!.future;
    await h.controller.logout();
    server.resume!.complete();
    await saving;
    expect(editor.values, isEmpty);
    expect(editor.draft, null);
    expect(editor.savedMessage, null);
  });

  test(
    'HU-18.03 conserva texto y selección y permite dejar un requerido pendiente',
    () async {
      for (final field in editor.draft!.fields) {
        editor.change(field, switch (field.type) {
          'numero' => '80',
          'texto' => 'Texto móvil',
          _ => 'Negativo',
        });
      }
      editor.review();
      editor.confirmIdentity(true);
      await editor.save();
      expect(server.values['detail-1:texto-1'], 'Texto móvil');
      expect(server.values['detail-1:seleccion-1'], 'Negativo');
      editor.change(
        editor.draft!.fields.firstWhere((f) => f.type == 'texto'),
        '   ',
      );
      expect(editor.review(), true);
      editor.confirmIdentity(true);
      await editor.save();
      expect(
        server.puts.last.data['resultados'].single['resultado']['valor'],
        null,
      );
      expect(server.values['detail-1:texto-1'], null);
      expect(server.values['detail-1:numero-1'], '80');
      expect(server.values['detail-1:seleccion-1'], 'Negativo');
    },
  );

  test('HU-18 muestra no recibida no permite modificar ni guardar', () {
    final draft = ResultDraft.fromResponse(
      draftResponse(status: 'recolectada'),
      target,
    );
    expect(draft.canEdit, false);
    expect(draft.reason, contains('recibida'));
  });

  test(
    'HU-18 revalidar una sesión vigente oculta temporalmente y conserva los cambios',
    () async {
      capture();
      final started = Completer<void>();
      final response = Completer<ResponseBody>();
      h.server.handler = (request) {
        if (request.path != '/auth/me') return server.handle(request);
        started.complete();
        return response.future;
      };
      final checking = h.controller.revalidateSessionOnResume();
      await started.future;
      expect(editor.ready, false);
      expect(editor.values['detail-1:numero-1'], '80,50');
      response.complete(
        auth.json({'data': auth.context(token: 'token-a', lab: 'a')}),
      );
      await checking;
      expect(editor.ready, true);
      expect(editor.values['detail-1:numero-1'], '80,50');
    },
  );

  test(
    'HU-18 comparar con permisos revocados oculta los datos de la captura',
    () async {
      capture();
      server.revision = 1;
      await editor.save();
      server.deny = 403;
      await editor.readLatest();
      expect(editor.values, isEmpty);
      expect(editor.draft, null);
      expect(editor.latest, null);
    },
  );

  test(
    'HU-18 permiso revocado al guardar borra la información de la vista',
    () async {
      capture();
      server.deny = 403;
      await editor.save();
      expect(editor.values, isEmpty);
      expect(editor.draft, null);
      expect(editor.pending, null);
    },
  );
}
