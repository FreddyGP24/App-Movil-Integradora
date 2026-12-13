import 'widget_network.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/services/secure_store.dart';
import 'hu15_detail_test.dart' as detail;
import 'hu15_test.dart' as listing;

class MemoryStore extends SecureStore {
  String? token;
  @override
  Future<String?> readToken() async => token;
  @override
  Future<void> writeToken(String value) async {
    token = value;
  }

  @override
  Future<void> clearToken() async {
    token = null;
  }

  @override
  Future<String> deviceId() async => 'test-device';
}

class Backend implements HttpClientAdapter {
  bool failLogout = false;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions request,
    Stream<Uint8List>? stream,
    Future<dynamic>? cancel,
  ) async {
    requests.add(request);
    final token = request.headers['Authorization']?.toString();
    final activeLab = token == 'Bearer token-b' ? 'b' : 'a';
    final lab = request.data is Map ? request.data['tenant_id'] : null;
    final data = {
      'token': lab == null ? 'initial' : 'token-$lab',
      'tipo_token': 'Bearer',
      'expira_at': '2099-01-01T00:00:00Z',
      'cuenta': {
        'id': 'account',
        'nombre': 'Cuenta ficticia',
        'correo': 'qa@example.test',
      },
      'tenant_activo_id': lab,
      'laboratorios': [
        {'id': 'a', 'nombre': 'Laboratorio A', 'rol': 'QUIMICO'},
        {'id': 'b', 'nombre': 'Laboratorio B', 'rol': 'QUIMICO'},
      ],
    };
    var status = 200;
    Object? body = {'data': data};
    if (request.path == '/auth/logout') {
      status = failLogout ? 503 : 204;
      body = failLogout
          ? {
              'error': {
                'codigo': 'ERROR_INTERNO',
                'mensaje': 'Temporalmente no disponible',
                'campos': {},
              },
            }
          : null;
    } else if (request.path == '/ordenes') {
      body = listing.page([
        listing.order(lab: activeLab, id: 'order-$activeLab'),
      ]);
    } else if (request.path == '/ordenes/order-$activeLab') {
      body = detail.detailResponse(lab: activeLab, id: 'order-$activeLab');
    } else if (request.path == '/ordenes/order-$activeLab/muestras') {
      body = detail.samplesResponse(lab: activeLab, id: 'order-$activeLab');
    } else if (request.path == '/denied') {
      status = 422;
      body = {
        'error': {
          'codigo': 'VALIDACION',
          'mensaje': 'Revisa los campos',
          'campos': {
            'correo': ['Inválido'],
          },
        },
      };
    }
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late MemoryStore store;
  late Backend backend;
  late AppController controller;
  setUp(() {
    store = MemoryStore();
    backend = Backend();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
      ..httpClientAdapter = backend;
    controller = AppController(
      secureStore: store,
      client: ApiClient(store, dio: dio),
    );
  });

  tearDown(() => controller.dispose());

  test(
    'login v1 requires selection; logout clears local access even on server failure',
    () async {
      await controller.initialize();
      await controller.login(email: ' QA@EXAMPLE.TEST ', password: 'ficticia');
      expect(controller.signedIn, true);
      expect(controller.authenticated, false);
      expect(backend.requests.last.data, {
        'correo': 'qa@example.test',
        'password': 'ficticia',
        'dispositivo': 'Flutter Android test-device',
      });
      expect(store.token, 'initial');
      await controller.selectLaboratory('a');
      expect(controller.user!.laboratory, 'Laboratorio A');
      expect(store.token, 'token-a');
      backend.failLogout = true;
      await controller.logout();
      expect(controller.authenticated, false);
      expect(store.token, isNull);
      expect(controller.sessionMessage, contains('No se pudo confirmar'));
      backend.failLogout = false;
      await controller.logout();
      expect(store.token, isNull);
      expect(controller.signedIn, false);
    },
  );

  test('v1 error code and field messages reach the client', () async {
    await expectLater(
      controller.apiClient.get('/denied'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'VALIDACION').having(
          (e) => e.errors['correo'],
          'fields',
          ['Inválido'],
        ),
      ),
    );
  });

  testWidgets('switching laboratories discards the previous order list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await controller.initialize();
      await controller.login(email: 'qa@example.test', password: 'ficticia');
    });
    await tester.pumpWidget(LabFlowApp(controller: controller));
    expect(find.text('Elegir laboratorio'), findsOneWidget);
    await tester.tap(find.text('Laboratorio A'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await pumpNetwork(tester);
    expect(find.byKey(const Key('order-order-a')), findsOneWidget);
    await tester.tap(find.text('Perfil'));
    await pumpNetwork(tester);
    await tester.scrollUntilVisible(
      find.text('Cambiar laboratorio'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Cambiar laboratorio'));
    await pumpNetwork(tester);
    await tester.tap(find.text('Laboratorio B'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await pumpNetwork(tester);
    expect(find.byKey(const Key('order-order-b')), findsOneWidget);
    expect(find.byKey(const Key('order-order-a')), findsNothing);
    await tester.tap(find.text('Perfil'));
    await pumpNetwork(tester);
    await tester.scrollUntilVisible(
      find.text('Cerrar sesión'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Cerrar sesión'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await pumpNetwork(tester);
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('logout also removes a pushed order detail route', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await controller.initialize();
      await controller.login(email: 'qa@example.test', password: 'ficticia');
      await controller.selectLaboratory('a');
    });
    await tester.pumpWidget(LabFlowApp(controller: controller));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await pumpNetwork(tester);
    await tester.tap(find.byKey(const Key('order-order-a')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await pumpNetwork(tester);
    expect(find.text('Detalle de la orden'), findsOneWidget);
    await tester.runAsync(controller.logout);
    await pumpNetwork(tester);
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Detalle de la orden'), findsNothing);
    expect(find.text('Paciente ficticio a'), findsNothing);
  });
}
