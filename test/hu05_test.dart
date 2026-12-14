import 'widget_network.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/services/secure_store.dart';

Map<String, dynamic> context({
  String token = 'initial',
  String? lab,
  DateTime? expiry,
}) => {
  'token': token,
  'tipo_token': 'Bearer',
  'expira_at': (expiry ?? DateTime.utc(2099)).toIso8601String(),
  'cuenta': {
    'id': 'account',
    'nombre': 'Cuenta ficticia HU05',
    'correo': 'qa@example.test',
  },
  'tenant_activo_id': lab,
  'laboratorios': [
    {'id': 'a', 'nombre': 'Laboratorio A', 'rol': 'QUIMICO'},
    {'id': 'b', 'nombre': 'Laboratorio B', 'rol': 'QUIMICO'},
  ],
};
ResponseBody json(Object? data, [int status = 200]) => ResponseBody.fromString(
  data == null ? '' : jsonEncode(data),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

class Store extends SecureStore {
  String? token;
  bool failDelete = false;
  bool failRead = false;
  Completer<void>? writing;
  Completer<void>? release;
  @override
  Future<String?> readToken() async {
    if (failRead) throw StateError('detalle privado');
    return token;
  }

  @override
  Future<void> writeToken(String value) async {
    if (writing != null) {
      writing!.complete();
      await release!.future;
    }
    token = value;
  }

  @override
  Future<void> clearToken() async {
    if (failDelete) throw StateError('detalle privado');
    token = null;
  }

  @override
  Future<String> deviceId() async => 'fixture-device';
}

class Server implements HttpClientAdapter {
  Future<ResponseBody>? Function(RequestOptions)? handler;
  final requests = <RequestOptions>[];
  final revoked = <String>[];
  int loginCount = 0;
  DateTime? expiry;
  @override
  Future<ResponseBody> fetch(
    RequestOptions request,
    Stream<Uint8List>? stream,
    Future<dynamic>? cancel,
  ) async {
    requests.add(request);
    final special = handler?.call(request);
    if (special != null) return special;
    if (request.path == '/auth/logout') {
      revoked.add(request.headers['Authorization'] as String);
      return json(null, 204);
    }
    if (request.path == '/auth/login') {
      return json({
        'data': context(
          token: ++loginCount == 1 ? 'initial' : 'new-login',
          expiry: expiry,
        ),
      });
    }
    if (request.path == '/auth/tenant') {
      final lab = request.data['tenant_id'] as String;
      return json({
        'data': context(token: 'token-$lab', lab: lab, expiry: expiry),
      });
    }
    if (request.path == '/auth/me') {
      final data =
          context(
              token: request.headers['Authorization'].toString().substring(7),
              lab: request.headers['X-Tenant-Id'] as String?,
              expiry: expiry,
            )
            ..remove('token')
            ..remove('tipo_token');
      return json({'data': data});
    }
    if (request.path == '/ordenes') {
      return json({
        'data': [],
        'meta': {
          'pagina': request.queryParameters['pagina'],
          'por_pagina': request.queryParameters['por_pagina'],
          'total': 0,
          'pendientes_quimico': true,
        },
      });
    }
    return json({
      'data': [],
      'meta': {'total': 0},
    });
  }

  @override
  void close({bool force = false}) {}
}

class Harness {
  Harness({DateTime Function()? now}) {
    final dio = Dio(BaseOptions(baseUrl: 'https://fixture.test/api/v1'))
      ..httpClientAdapter = server;
    controller = AppController(
      secureStore: store,
      client: ApiClient(store, dio: dio),
      now: now,
    );
    addTearDown(controller.dispose);
  }
  final store = Store();
  final server = Server();
  late final AppController controller;
  Future<void> login() async {
    await controller.initialize();
    await controller.login(email: ' QA@EXAMPLE.TEST ', password: ' exacta ');
  }
}

final changed = isA<ApiException>().having(
  (e) => e.code,
  'code',
  'CONTEXTO_CAMBIADO',
);

void main() {
  test(
    'HU-05.01 configura origen o prefijo y exige HTTPS salvo desarrollo local explícito',
    () {
      expect(
        AppConfig.normalize('https://api.test'),
        'https://api.test/api/v1',
      );
      expect(
        AppConfig.normalize('https://api.test/api/v1/'),
        'https://api.test/api/v1',
      );
      for (final value in [
        'https://api.test/login',
        'https://u:p@api.test',
        'https://api.test?token=x',
        'https://api.test#x',
      ]) {
        expect(() => AppConfig.normalize(value), throwsStateError);
      }
      expect(
        () => AppConfig.validateUrl(
          'http://127.0.0.1:18053',
          apiEnvironment: 'production',
          localHttp: true,
        ),
        throwsStateError,
      );
      expect(
        () => AppConfig.validateUrl(
          'http://10.0.2.2:18053',
          apiEnvironment: 'development',
          localHttp: true,
        ),
        returnsNormally,
      );
      expect(
        () => AppConfig.validateUrl(
          'http://example.test',
          apiEnvironment: 'development',
          localHttp: true,
        ),
        throwsStateError,
      );
    },
  );

  test(
    'HU-05.02 login conserva contraseña exacta y valida contexto antes de guardar',
    () async {
      final h = Harness();
      await h.login();
      expect(h.server.requests.last.data, {
        'correo': 'qa@example.test',
        'password': ' exacta ',
        'dispositivo': 'Flutter Android fixture-device',
      });
      expect(h.store.token, 'initial');
      expect(h.controller.signedIn, true);
      expect(h.controller.authenticated, false);
    },
  );

  test(
    'HU-05.02 sesión incompleta no concede acceso y revoca token recibido',
    () async {
      final h = Harness();
      h.server.handler = (request) => request.path == '/auth/login'
          ? Future.value(json({'data': context()..remove('expira_at')}))
          : null;
      await expectLater(h.login(), throwsA(isA<ApiException>()));
      expect(h.store.token, isNull);
      expect(h.controller.signedIn, false);
      expect(h.server.revoked, ['Bearer initial']);
    },
  );

  test(
    'HU-05.03 restaura mediante auth/me sin persistir identidad o contraseña',
    () async {
      final h = Harness();
      h.store.token = 'saved';
      await h.controller.initialize();
      expect(h.server.requests.single.path, '/auth/me');
      expect(h.server.requests.single.headers['Authorization'], 'Bearer saved');
      expect(h.controller.user!.email, 'qa@example.test');
      expect(h.store.token, 'saved');
    },
  );

  test(
    'HU-05.03 fallo de lectura no muestra cuenta y admite reintento',
    () async {
      final h = Harness();
      h.store.failRead = true;
      await h.controller.initialize();
      expect(h.controller.signedIn, false);
      expect(
        h.controller.initializationError,
        contains('almacenamiento seguro'),
      );
      h.store.failRead = false;
      await h.controller.initialize();
      expect(h.controller.initializationError, isNull);
    },
  );

  test(
    'HU-05.04 no selecciona laboratorio sin membresía ni llama al servidor',
    () async {
      final h = Harness();
      await h.login();
      final count = h.server.requests.length;
      await expectLater(
        h.controller.selectLaboratory('foreign'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'HTTP', 403)),
      );
      expect(h.server.requests.length, count);
      expect(h.controller.authenticated, false);
    },
  );

  test(
    'HU-05.04 selección rota y vincula cabeceras al laboratorio del servidor',
    () async {
      final h = Harness();
      await h.login();
      await h.controller.selectLaboratory('a');
      await h.controller.apiClient.get('/pacientes');
      expect(h.server.requests.last.headers['Authorization'], 'Bearer token-a');
      expect(h.server.requests.last.headers['X-Tenant-Id'], 'a');
      h.controller.chooseLaboratory();
      await h.controller.selectLaboratory('b');
      expect(h.store.token, 'token-b');
      expect(h.controller.user!.laboratory, 'Laboratorio B');
    },
  );

  for (final status in [200, 401]) {
    test(
      'HU-05.04 respuesta tardía $status de A no aparece en B ni borra su token',
      () async {
        final h = Harness();
        final pending = Completer<ResponseBody>();
        final started = Completer<void>();
        await h.login();
        await h.controller.selectLaboratory('a');
        h.server.handler = (request) {
          if (request.path == '/old') {
            started.complete();
            return pending.future;
          }
          return null;
        };
        final rejected = expectLater(
          h.controller.apiClient.get('/old'),
          throwsA(changed),
        );
        await started.future;
        h.controller.chooseLaboratory();
        await h.controller.selectLaboratory('b');
        pending.complete(
          json(
            status == 200
                ? {'data': 'anterior'}
                : {
                    'error': {'codigo': 'NO_AUTENTICADO'},
                  },
            status,
          ),
        );
        await rejected;
        expect(h.store.token, 'token-b');
        expect(h.controller.activeTenantId, 'b');
      },
    );
  }

  test(
    'HU-05.05 salir retira contexto antes de esperar red y borra el token',
    () async {
      final h = Harness();
      await h.login();
      await h.controller.selectLaboratory('a');
      final pending = Completer<ResponseBody>();
      h.server.handler = (request) =>
          request.path == '/auth/logout' ? pending.future : null;
      final closing = h.controller.logout();
      expect(h.controller.signedIn, false);
      expect(h.controller.laboratories, isEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(h.store.token, isNull);
      pending.complete(json(null, 204));
      await closing;
      expect(h.controller.sessionMessage, 'Sesión cerrada.');
    },
  );

  test(
    'HU-05.05 sin red cierra localmente e informa revocación sin confirmar',
    () async {
      final h = Harness();
      await h.login();
      h.server.handler = (request) => request.path == '/auth/logout'
          ? Future.value(
              json({
                'error': {'mensaje': 'secreto privado'},
              }, 503),
            )
          : null;
      await h.controller.logout();
      expect(h.controller.signedIn, false);
      expect(h.store.token, isNull);
      expect(h.controller.sessionMessage, contains('No se pudo confirmar'));
      expect(h.controller.sessionMessage, isNot(contains('secreto privado')));
    },
  );

  test(
    'HU-05.05 fallo al borrar bloquea acceso hasta limpiar, sin restaurar el token viejo',
    () async {
      final h = Harness();
      await h.login();
      h.store.failDelete = true;
      await h.controller.logout();
      expect(h.controller.cleanupRequired, true);
      await expectLater(
        h.controller.initialize(),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        h.controller.login(email: 'qa@example.test', password: 'ficticia'),
        throwsA(isA<ApiException>()),
      );
      h.store.failDelete = false;
      await h.controller.retrySessionCleanup();
      expect(h.controller.cleanupRequired, false);
      expect(h.store.token, isNull);
    },
  );

  test(
    'HU-05.05 salir durante guardado serializa el borrado posterior',
    () async {
      final h = Harness();
      await h.controller.initialize();
      h.store.writing = Completer<void>();
      h.store.release = Completer<void>();
      final rejected = expectLater(
        h.controller.login(email: 'qa@example.test', password: 'ficticia'),
        throwsA(changed),
      );
      await h.store.writing!.future;
      final closing = h.controller.logout();
      h.store.release!.complete();
      await Future.wait([closing, rejected]);
      expect(h.store.token, isNull);
      expect(h.controller.signedIn, false);
      expect(h.server.revoked, contains('Bearer initial'));
    },
  );

  test(
    'HU-05.05 token rotado tardío se revoca y no restaura la sesión cerrada',
    () async {
      final h = Harness();
      await h.login();
      final pending = Completer<ResponseBody>();
      final started = Completer<void>();
      h.server.handler = (request) {
        if (request.path == '/auth/tenant') {
          started.complete();
          return pending.future;
        }
        return null;
      };
      final rejected = expectLater(
        h.controller.selectLaboratory('a'),
        throwsA(changed),
      );
      await started.future;
      await h.controller.logout();
      pending.complete(json({'data': context(token: 'late', lab: 'a')}));
      await rejected;
      expect(h.server.revoked, contains('Bearer late'));
      expect(h.store.token, isNull);
      expect(h.controller.signedIn, false);
    },
  );

  test('HU-05.05 temporizador vence sin nueva interacción', () async {
    var now = DateTime.utc(2026);
    final expires = now.add(const Duration(milliseconds: 10));
    final h = Harness(now: () => now);
    h.server.expiry = expires;
    await h.login();
    now = expires;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(h.store.token, isNull);
    expect(h.controller.signedIn, false);
    expect(h.controller.sessionMessage, contains('venció'));
  });

  for (final status in [401, 403]) {
    test(
      'HU-05.05 $status distingue sesión inválida de permiso insuficiente',
      () async {
        final h = Harness();
        await h.login();
        h.server.handler = (request) => request.path == '/check'
            ? Future.value(json({'error': {}}, status))
            : null;
        await expectLater(
          h.controller.apiClient.get('/check'),
          throwsA(isA<ApiException>()),
        );
        expect(h.controller.signedIn, status == 403);
        expect(h.store.token == null, status == 401);
      },
    );
  }

  test('HU-05.01 no envía credenciales a una URL ajena', () async {
    final h = Harness();
    await h.login();
    final count = h.server.requests.length;
    await expectLater(
      h.controller.apiClient.get('https://other.test/api/v1/auth/me'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'RUTA_INVALIDA'),
      ),
    );
    expect(h.server.requests.length, count);
  });

  testWidgets(
    'HU-05.05 vencimiento al reanudar retira rutas y laboratorio visible',
    (tester) async {
      var now = DateTime.utc(2026);
      final h = Harness(now: () => now);
      await tester.runAsync(() async {
        await h.login();
        await h.controller.selectLaboratory('a');
      });
      await tester.pumpWidget(LabFlowApp(controller: h.controller));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await pumpNetwork(tester);
      expect(find.text('Laboratorio activo: Laboratorio A'), findsOneWidget);
      final root = tester.element(find.byType(NavigationBar));
      unawaited(
        Navigator.of(root).push<void>(
          MaterialPageRoute(
            builder: (_) =>
                const Scaffold(body: Text('Datos de la sesión anterior')),
          ),
        ),
      );
      await pumpNetwork(tester);
      now = DateTime.utc(2100);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpNetwork(tester);
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(find.text('Datos de la sesión anterior'), findsNothing);
      expect(find.byKey(const Key('active-laboratory')), findsNothing);
      expect(h.store.token, isNull);
    },
  );

  testWidgets(
    'HU-05.05 borrado fallido muestra Reintentar y oculta el formulario',
    (tester) async {
      final h = Harness();
      await tester.runAsync(h.login);
      await tester.pumpWidget(LabFlowApp(controller: h.controller));
      h.store.failDelete = true;
      await tester.runAsync(h.controller.logout);
      await pumpNetwork(tester);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      h.store.failDelete = false;
      await tester.tap(find.text('Reintentar'));
      await pumpNetwork(tester);
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(h.store.token, isNull);
    },
  );

  for (final status in [401, 0]) {
    test(
      'HU-05.02 error de credenciales o red $status no muestra secretos ni concede acceso',
      () async {
        final h = Harness();
        h.server.handler = (request) {
          if (request.path != '/auth/login') return null;
          if (status == 0) {
            return Future.error(
              DioException(
                requestOptions: request,
                type: DioExceptionType.connectionError,
                error: StateError('secreto privado'),
              ),
            );
          }
          return Future.value(
            json({
              'error': {
                'codigo': 'NO_AUTENTICADO',
                'mensaje': 'secreto privado',
              },
            }, 401),
          );
        };
        await h.controller.initialize();
        await expectLater(
          h.controller.login(email: 'qa@example.test', password: 'ficticia'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'mensaje',
              allOf(
                contains(status == 401 ? 'contraseña' : 'comunicarse'),
                isNot(contains('secreto privado')),
              ),
            ),
          ),
        );
        expect(h.store.token, isNull);
        expect(h.controller.signedIn, false);
      },
    );
  }

  test(
    'HU-05.04 no acepta cambio silencioso de cuenta ni persiste el token recibido',
    () async {
      final h = Harness();
      await h.login();
      h.server.handler = (request) {
        if (request.path != '/auth/tenant') return null;
        final invalid = context(token: 'foreign-token', lab: 'b');
        (invalid['cuenta'] as Map)['id'] = 'other-account';
        return Future.value(json({'data': invalid}));
      };
      await expectLater(
        h.controller.selectLaboratory('b'),
        throwsA(isA<ApiException>()),
      );
      expect(h.store.token, isNull);
      expect(h.controller.signedIn, false);
      expect(h.server.revoked, contains('Bearer foreign-token'));
    },
  );
}
