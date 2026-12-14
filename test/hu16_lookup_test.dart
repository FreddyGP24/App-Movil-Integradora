import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/order_actions.dart';

import 'hu05_test.dart' as auth;
import 'hu15_detail_test.dart' as detail;

Map<String, dynamic> resolved({int sample = 0}) => {
  'data': detail.samplesResponse()['data']['muestras'][sample],
};

Future<ResponseBody>? lookupHandler(RequestOptions request) =>
    request.path == '/muestras/resolver'
    ? Future.value(auth.json(resolved()))
    : detail.detailHandler(request);

Future<void> ready(auth.Harness h) async {
  await h.login();
  await h.controller.selectLaboratory('a');
  h.server.handler = lookupHandler;
}

void main() {
  test(
    'HU-16 una muestra rechazada en la orden bloquea la entrada a captura',
    () async {
      final h = auth.Harness();
      await ready(h);
      h.server.handler = (request) {
        if (request.path == '/ordenes/order-a/muestras') {
          final body = detail.samplesResponse();
          body['data']['muestras'][1]['estado'] = 'rechazada';
          body['data']['muestras'][1]['vigente'] = false;
          return Future.value(auth.json(body));
        }
        return lookupHandler(request);
      };
      final data = await h.controller.labApi.resolveSample(
        'M-RECIPIENTE-1',
        laboratoryId: 'a',
      );
      expect(
        OrderActionService.available(
          h.controller,
          data.order,
          OrderAction.capture,
          sample: data.sample,
        ),
        false,
      );
    },
  );
  test(
    'HU-16.03 resuelve con el contrato PC, token y laboratorio activos',
    () async {
      final h = auth.Harness();
      await ready(h);
      final data = await h.controller.labApi.resolveSample(
        'M-RECIPIENTE-1',
        laboratoryId: 'a',
      );
      final requests = h.server.requests
          .where((r) => !r.path.startsWith('/auth'))
          .toList();
      expect(requests.map((r) => r.path), [
        '/muestras/resolver',
        '/ordenes/order-a',
        '/ordenes/order-a/muestras',
      ]);
      expect(requests.first.queryParameters, {'codigo': 'M-RECIPIENTE-1'});
      for (final request in requests) {
        expect(request.headers['Authorization'], 'Bearer token-a');
        expect(request.headers['X-Tenant-Id'], 'a');
      }
      expect(data.target.sampleId, 'sample-1');
      expect(data.target.patientId, 'patient-a');
      expect(data.order.patientFolio, 'PAC-000001');
      expect(data.sample.studies.single.name, 'Glucosa conservada');
      expect(data.target.detailIds, ['detail-1']);
    },
  );

  test(
    'HU-16 resuelve el código compacto conservando el código original',
    () async {
      final h = auth.Harness();
      await ready(h);
      const compact = '827304619524';
      final result = await h.controller.labApi.resolveSample(
        compact,
        laboratoryId: 'a',
      );

      final lookup = h.server.requests.singleWhere(
        (request) => request.path == '/muestras/resolver',
      );
      expect(lookup.queryParameters, {'codigo': compact});
      expect(result.target.sampleId, 'sample-1');
      expect(result.target.sampleCode, 'M-RECIPIENTE-1');
      expect(result.target.patientId, 'patient-a');
      expect(result.target.detailIds, ['detail-1']);
    },
  );

  test(
    'HU-16 confirma el código original en el detalle tras leer la etiqueta compacta',
    () async {
      final h = auth.Harness();
      await ready(h);
      h.server.handler = (request) {
        if (request.path == '/ordenes/order-a/muestras') {
          final response = detail.samplesResponse();
          response['data']['muestras'][0]['codigo'] = 'M-DIFERENTE';
          return Future.value(auth.json(response));
        }
        return lookupHandler(request);
      };

      await expectLater(
        h.controller.labApi.resolveSample('827304619524', laboratoryId: 'a'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.code,
            'code',
            'RESPUESTA_INVALIDA',
          ),
        ),
      );
    },
  );

  test(
    'HU-16.05 código inválido no envía peticiones ni corrige el identificador',
    () async {
      final h = auth.Harness();
      await ready(h);
      final before = h.server.requests.length;
      for (final code in ['', ' X', 'X ', 'X\n', 'X\r', 'X\t', 'á', 'A' * 51]) {
        await expectLater(
          h.controller.labApi.resolveSample(code, laboratoryId: 'a'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'CODIGO_INVALIDO',
            ),
          ),
        );
      }
      expect(h.server.requests.length, before);
    },
  );

  test(
    'HU-16.03 conserva caracteres reservados en codigo como query, sin usarlos de ruta',
    () async {
      final h = auth.Harness();
      await ready(h);
      const code = 'M-?/#&+%';
      h.server.handler = (request) {
        if (request.path == '/muestras/resolver') {
          final body = resolved();
          body['data']['codigo'] = code;
          return Future.value(auth.json(body));
        }
        if (request.path == '/ordenes/order-a/muestras') {
          final body = detail.samplesResponse();
          body['data']['muestras'][0]['codigo'] = code;
          return Future.value(auth.json(body));
        }
        return detail.detailHandler(request);
      };
      final data = await h.controller.labApi.resolveSample(
        code,
        laboratoryId: 'a',
      );
      expect(data.sample.code, code);
      final lookup = h.server.requests.firstWhere(
        (r) => r.path == '/muestras/resolver',
      );
      expect(lookup.queryParameters['codigo'], code);
      expect(lookup.uri.path, '/api/v1/muestras/resolver');
    },
  );

  test(
    'HU-16.05 rechaza identidad alterada y asociaciones incompatibles',
    () async {
      final h = auth.Harness();
      await ready(h);
      final mutations = <void Function(Map<String, dynamic>)>[
        (d) => d['codigo'] = 'OTRO',
        (d) => d['paciente']['id'] = 'patient-b',
        (d) => d['paciente']['nombre_completo'] = 'Otro paciente',
        (d) => d['paciente']['folio'] = 'PAC-OTRO',
        (d) => d['orden']['folio'] = 'ORD-OTRA',
        (d) => d['estudios'][0]['estudio_id'] = 'study-2',
        (d) => d['estudios'].add(d['estudios'][0]),
        (d) => d['estudios'] = [],
        (d) => d['vigente'] = 'true',
        (d) => d['paciente'] = null,
      ];
      for (final mutate in mutations) {
        h.server.handler = (request) {
          if (request.path == '/muestras/resolver') {
            final body = resolved();
            mutate(body['data']);
            return Future.value(auth.json(body));
          }
          return detail.detailHandler(request);
        };
        await expectLater(
          h.controller.labApi.resolveSample(
            'M-RECIPIENTE-1',
            laboratoryId: 'a',
          ),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'RESPUESTA_INVALIDA',
            ),
          ),
        );
      }
    },
  );

  test(
    'HU-16.05 rechazada o cancelada se detiene antes de abrir el detalle',
    () async {
      final h = auth.Harness();
      await ready(h);
      for (final status in ['rechazada', 'cancelada', 'desconocida']) {
        h.server.handler = (request) {
          if (request.path == '/muestras/resolver') {
            final body = resolved();
            body['data']['estado'] = status;
            body['data']['vigente'] = false;
            return Future.value(auth.json(body));
          }
          return detail.detailHandler(request);
        };
        final before = h.server.requests.length;
        await expectLater(
          h.controller.labApi.resolveSample(
            'M-RECIPIENTE-1',
            laboratoryId: 'a',
          ),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'MUESTRA_NO_VIGENTE',
            ),
          ),
        );
        expect(h.server.requests.length - before, 1);
      }
    },
  );

  test('HU-16.03 no acepta una orden de otro laboratorio', () async {
    final h = auth.Harness();
    await ready(h);
    h.server.handler = (request) => request.path == '/ordenes/order-a'
        ? Future.value(auth.json(detail.detailResponse(lab: 'b')))
        : lookupHandler(request);
    await expectLater(
      h.controller.labApi.resolveSample('M-RECIPIENTE-1', laboratoryId: 'a'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'RESPUESTA_INVALIDA'),
      ),
    );
  });

  test(
    'HU-16.05 muestra desconocida o ajena mantiene el 404 del servidor',
    () async {
      final h = auth.Harness();
      await ready(h);
      h.server.handler = (_) => Future.value(
        auth.json({
          'error': {'codigo': 'NO_ENCONTRADO'},
        }, 404),
      );
      await expectLater(
        h.controller.labApi.resolveSample('AJENA', laboratoryId: 'a'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
      );
    },
  );

  test(
    'HU-16.03 cambio de laboratorio descarta una resolución pendiente',
    () async {
      final h = auth.Harness();
      await ready(h);
      final gate = Completer<ResponseBody>();
      h.server.handler = (request) => request.path == '/muestras/resolver'
          ? gate.future
          : detail.detailHandler(request);
      final result = h.controller.labApi.resolveSample(
        'M-RECIPIENTE-1',
        laboratoryId: 'a',
      );
      final expectation = expectLater(
        result,
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'CONTEXTO_CAMBIADO',
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await h.controller.selectLaboratory('b');
      gate.complete(auth.json(resolved()));
      await expectation;
      expect(
        h.server.requests.where((r) => r.path.startsWith('/ordenes')),
        isEmpty,
      );
    },
  );
}
