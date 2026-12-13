import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/access_profile.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/screens/owner_administration_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/services/owner_staff.dart';
import 'package:labflow_mobile/services/secure_store.dart';
import 'agenda_test.dart' as agenda_fixture;
import 'hu15_detail_test.dart' as detail;
import 'hu15_test.dart' as listing;
import 'widget_network.dart';

class OwnerStore extends SecureStore {
  String? token;
  bool failDelete = false;
  @override
  Future<String?> readToken() async => token;
  @override
  Future<void> writeToken(String value) async {
    token = value;
  }

  @override
  Future<void> clearToken() async {
    if (failDelete) throw StateError('locked');
    token = null;
  }

  @override
  Future<String> deviceId() async => 'owner-fixture-device';
}

ResponseBody json(Object? body, [int status = 200]) => ResponseBody.fromString(
  body == null ? '' : jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

class OwnerBackend implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final revoked = <String>[];
  Future<ResponseBody>? Function(RequestOptions)? handler;
  bool wrongProfile = false;
  bool wrongTenant = false;
  bool disabledAccount = false;
  int writes = 0;
  final version = List.filled(64, 'a').join();
  @override
  Future<ResponseBody> fetch(
    RequestOptions r,
    Stream<Uint8List>? stream,
    Future<dynamic>? cancel,
  ) async {
    requests.add(r);
    final special = handler?.call(r);
    if (special != null) return special;
    if (r.path == '/dueno/auth/logout') {
      revoked.add(r.headers['Authorization'] as String);
      return json(null, 204);
    }
    if (r.path == '/auth/forgot-password') {
      return json({
        'data': {'mensaje': 'Solicitud recibida'},
      }, 202);
    }
    if (r.path == '/dueno/ordenes') {
      final tenant = r.headers['X-Tenant-Id'] as String;
      return json(listing.page([listing.order(lab: tenant)]));
    }
    if (r.path == '/dueno/ordenes/order-a') {
      final response = detail.detailResponse();
      response['meta']['acciones']['capturar'] = false;
      return json(response);
    }
    if (r.path == '/dueno/ordenes/order-a/muestras') {
      return json(detail.samplesResponse());
    }
    if (r.path == '/dueno/agenda') {
      return json(
        agenda_fixture.agenda(
          from: r.queryParameters['desde'] as String? ?? '2026-12-01',
          to: r.queryParameters['hasta'] as String? ?? '2026-12-01',
        ),
      );
    }
    if (r.path == '/dueno/agenda/avisos') {
      return json({
        'data': [],
        'meta': {'tenant_id': r.headers['X-Tenant-Id']},
      });
    }
    if (r.path == '/dueno/personal') {
      final tenant = r.headers['X-Tenant-Id'];
      return json({
        'data': {
          'laboratorio': {
            'id': wrongTenant ? 'foreign' : tenant,
            'nombre': 'Laboratorio $tenant',
          },
          'roles_permitidos': staffRoles,
          'miembros': [
            {
              'id': 'member-$tenant',
              'nombre': 'Persona $tenant',
              'correo': '$tenant@example.test',
              'rol': 'QUIMICO',
              'activo': true,
              'cuenta_activa': !disabledAccount,
              'gestionable': true,
              'version': version,
            },
          ],
          'invitaciones': [
            {
              'nombre': 'Invitada $tenant',
              'correo': 'inv-$tenant@example.test',
              'rol': 'RECEPCION',
              'estado': 'pendiente',
            },
          ],
        },
      });
    }
    if (r.path == '/dueno/personal/invitaciones') {
      writes++;
      return json({
        'data': {'enviada': true},
      }, 201);
    }
    if (r.path.startsWith('/dueno/personal/miembros/')) {
      writes++;
      return json(null, 204);
    }
    final lab = r.path == '/dueno/auth/tenant'
        ? r.data['tenant_id']
        : r.path == '/dueno/auth/me'
        ? r.headers['X-Tenant-Id']
        : null;
    return json({
      'data': {
        'token': lab == null ? 'owner-initial' : 'owner-$lab',
        'tipo_token': 'Bearer',
        'perfil': wrongProfile ? 'clinico' : 'dueno',
        'expira_at': '2099-01-01T00:00:00Z',
        'cuenta': {
          'id': 'owner',
          'nombre': 'Dueño ficticio',
          'correo': 'owner@example.test',
        },
        'tenant_activo_id': lab,
        'laboratorios': [
          {'id': 'a', 'nombre': 'Laboratorio A', 'rol': 'DUENO'},
          {'id': 'b', 'nombre': 'Laboratorio B', 'rol': 'DUENO'},
        ],
      },
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late OwnerStore store;
  late OwnerBackend server;
  late AppController controller;
  setUp(() {
    store = OwnerStore();
    server = OwnerBackend();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
      ..httpClientAdapter = server;
    controller = AppController(
      secureStore: store,
      client: ApiClient(store, dio: dio, profile: AccessProfile.owner),
    );
  });
  tearDown(() => controller.dispose());
  Future<void> login() async {
    await controller.initialize();
    await controller.login(email: 'owner@example.test', password: 'ficticia');
    await controller.selectLaboratory('a');
  }

  test(
    'owner authentication and logout use separate routes and raw bearer tokens',
    () async {
      await login();
      expect(controller.ownerAdministration, isTrue);
      expect(controller.authenticated, isTrue);
      expect(controller.user!.role, 'DUENO');
      expect(controller.laboratories.map((lab) => lab.id), ['a', 'b']);
      expect(server.requests.first.path, '/dueno/auth/login');
      expect(
        server.requests.first.headers.containsKey('Authorization'),
        isFalse,
      );
      expect(server.requests[1].path, '/dueno/auth/tenant');
      expect(
        server.requests[1].headers['Authorization'],
        'Bearer owner-initial',
      );
      await controller.logout();
      expect(server.revoked, ['Bearer owner-a']);
      expect(store.token, isNull);
    },
  );

  test(
    'owner rejects a clinical session and revokes its issued token',
    () async {
      server.wrongProfile = true;
      await controller.initialize();
      await expectLater(
        controller.login(email: 'owner@example.test', password: 'ficticia'),
        throwsA(isA<ApiException>()),
      );
      expect(controller.signedIn, isFalse);
      expect(store.token, isNull);
      expect(server.revoked, ['Bearer owner-initial']);
    },
  );

  test('password recovery remains shared and unauthenticated', () async {
    await controller.initialize();
    await controller.requestPasswordRecovery('owner@example.test');
    expect(server.requests.single.path, '/auth/forgot-password');
    expect(
      server.requests.single.headers.containsKey('Authorization'),
      isFalse,
    );
  });

  test(
    'logout discards a late owner login and revokes its issued token',
    () async {
      await controller.initialize();
      final entered = Completer<void>();
      final reply = Completer<ResponseBody>();
      server.handler = (r) {
        if (r.path == '/dueno/auth/login') {
          entered.complete();
          return reply.future;
        }
        return null;
      };
      final pending = controller.login(
        email: 'owner@example.test',
        password: 'ficticia',
      );
      final rejected = expectLater(pending, throwsA(isA<ApiException>()));
      await entered.future;
      await controller.logout();
      reply.complete(
        json({
          'data': {'token': 'late-owner'},
        }),
      );
      await rejected;
      expect(server.revoked, ['Bearer late-owner']);
      expect(store.token, isNull);
      expect(controller.signedIn, isFalse);
    },
  );

  test(
    'resume clears and refreshes staff after validating the same owner context',
    () async {
      await login();
      final staff = OwnerStaff(controller);
      addTearDown(staff.dispose);
      await staff.refresh();
      final loadedAgain = Completer<void>();
      staff.addListener(() {
        if (staff.members.isNotEmpty &&
            !staff.busy &&
            !loadedAgain.isCompleted) {
          loadedAgain.complete();
        }
      });
      await controller.revalidateSessionOnResume();
      await loadedAgain.future;
      expect(staff.members.single.name, 'Persona a');
      expect(
        server.requests.where((r) => r.path == '/dueno/personal').length,
        2,
      );
      expect(staff.valid, isTrue);
    },
  );

  test(
    'staff invitation and access edit use the selected lab and version',
    () async {
      await login();
      final staff = OwnerStaff(controller);
      addTearDown(staff.dispose);
      expect(await staff.refresh(), isTrue);
      expect(staff.members.single.name, 'Persona a');
      expect(staff.invitations.single.state, 'pendiente');
      final member = staff.members.single;
      expect(await staff.update(member, 'RECEPCION', false), isTrue);
      final write = server.requests.firstWhere((r) => r.method == 'PUT');
      expect(write.headers['X-Tenant-Id'], 'a');
      expect(write.data, {
        'rol': 'RECEPCION',
        'activo': false,
        'version': member.version,
      });
      expect(
        await staff.invite(' Nueva ', ' nueva@example.test ', 'QUIMICO'),
        isTrue,
      );
      expect(server.writes, 2);
    },
  );

  test(
    'roster with foreign laboratory is rejected and never rendered',
    () async {
      await login();
      final staff = OwnerStaff(controller);
      addTearDown(staff.dispose);
      server.wrongTenant = true;
      expect(await staff.refresh(), isFalse);
      expect(staff.members, isEmpty);
      expect(staff.error, contains('este laboratorio'));
    },
  );

  test('late staff response is discarded on A to B switch', () async {
    await login();
    final staff = OwnerStaff(controller);
    addTearDown(staff.dispose);
    final entered = Completer<void>();
    final reply = Completer<ResponseBody>();
    server.handler = (r) {
      if (r.path == '/dueno/personal') {
        entered.complete();
        return reply.future;
      }
      return null;
    };
    final pending = staff.refresh();
    await entered.future;
    await controller.selectLaboratory('b');
    reply.complete(
      json({
        'data': {
          'laboratorio': {'id': 'a'},
          'miembros': [],
          'invitaciones': [],
          'roles_permitidos': staffRoles,
        },
      }),
    );
    expect(await pending, isFalse);
    expect(staff.valid, isFalse);
    expect(staff.members, isEmpty);
    expect(await staff.invite('QA', 'qa@example.test', 'QUIMICO'), isFalse);
    expect(server.writes, 0);
  });

  test('conflict clears obsolete rows and never retries a write', () async {
    await login();
    final staff = OwnerStaff(controller);
    addTearDown(staff.dispose);
    await staff.refresh();
    server.handler = (r) => r.method == 'PUT'
        ? Future.value(
            json({
              'error': {'codigo': 'CONFLICTO'},
            }, 409),
          )
        : null;
    expect(
      await staff.update(staff.members.single, 'RECEPCION', false),
      isFalse,
    );
    expect(staff.members, isEmpty);
    expect(staff.error, contains('Actualiza'));
    expect(server.requests.where((r) => r.method == 'PUT').length, 1);
  });

  test('double submission sends only one invitation', () async {
    await login();
    final staff = OwnerStaff(controller);
    addTearDown(staff.dispose);
    final reply = Completer<ResponseBody>();
    server.handler = (r) =>
        r.path == '/dueno/personal/invitaciones' ? reply.future : null;
    final first = staff.invite('QA', 'qa@example.test', 'QUIMICO');
    expect(await staff.invite('QA', 'qa@example.test', 'QUIMICO'), isFalse);
    reply.complete(
      json({
        'data': {'enviada': true},
      }, 201),
    );
    expect(await first, isTrue);
    expect(
      server.requests
          .where((r) => r.path == '/dueno/personal/invitaciones')
          .length,
      1,
    );
  });

  test('a globally inactive account cannot be activated by owner', () async {
    await login();
    server.disabledAccount = true;
    final staff = OwnerStaff(controller);
    addTearDown(staff.dispose);
    await staff.refresh();
    expect(await staff.update(staff.members.single, 'QUIMICO', true), isFalse);
    expect(server.writes, 0);
  });

  test(
    'secure storage isolates owner and clinical credentials while preserving clinical key',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final clinical = SecureStore(apiBaseUrl: 'https://example.test/api/v1');
      final owner = SecureStore(
        apiBaseUrl: 'https://example.test/api/v1',
        profile: AccessProfile.owner,
      );
      await clinical.writeToken('clinical-only');
      expect(await owner.readToken(), isNull);
      await owner.writeToken('owner-only');
      expect(await clinical.readToken(), 'clinical-only');
      await owner.clearToken();
      expect(await clinical.readToken(), 'clinical-only');
      expect(await owner.readToken(), isNull);
    },
  );

  testWidgets(
    'Dueño inicia en Órdenes de consulta, ve Agenda y abre Personal desde Perfil',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Finder tab(String label) => find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      );
      await tester.runAsync(login);
      await tester.pumpWidget(LabFlowApp(controller: controller));
      await pumpNetwork(tester);
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.selectedIndex, 0);
      expect(
        bar.destinations.cast<NavigationDestination>().map(
          (item) => item.label,
        ),
        ['Órdenes', 'Agenda', 'Perfil'],
      );
      expect(find.text('Pacientes'), findsNothing);
      expect(find.byKey(const Key('open-sample-scanner')), findsNothing);
      await tester.drag(
        find.byKey(const Key('order-order-a')),
        const Offset(160, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Escanear muestra'), findsNothing);
      expect(find.text('Personal'), findsNothing);
      await tester.tap(find.byKey(const Key('order-order-a')));
      await pumpNetwork(tester);
      expect(find.text('Detalle de la orden'), findsOneWidget);
      expect(find.text('Glucosa conservada'), findsOneWidget);
      expect(find.text('Capturar resultados'), findsNothing);
      expect(find.text('Ver estado y versiones del reporte'), findsNothing);
      await tester.tap(find.byType(BackButton));
      await pumpNetwork(tester);

      await tester.tap(tab('Agenda'));
      await tester.pump(const Duration(seconds: 2));
      await pumpNetwork(tester);
      expect(find.text('Diciembre 2026'), findsOneWidget);
      expect(
        server.requests.where(
          (r) => ['/ordenes', '/agenda', '/pacientes'].contains(r.path),
        ),
        isEmpty,
      );
      await tester.tap(tab('Perfil'));
      await tester.pump(const Duration(seconds: 2));
      await pumpNetwork(tester);
      await tester.tap(find.text('Personal'));
      await pumpNetwork(tester);
      expect(find.text('Persona a'), findsOneWidget);
      await tester.tap(find.text('Invitar personal'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre'),
        'Persona nueva',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Correo de invitación'),
        'nueva@example.test',
      );
      await tester.tap(find.text('Enviar invitación'));
      await pumpNetwork(tester);
      expect(server.writes, 1);
      expect(
        find.text('Invitación enviada. El acceso requiere aceptación.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'leaving owner area clears session before returning to clinical login',
    (tester) async {
      await tester.runAsync(login);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => OwnerAdministrationScreen(
                      controller: controller,
                      appBuilder: (c) => LabFlowApp(controller: c),
                    ),
                  ),
                ),
                child: const Text('Entrar'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Entrar'));
      await pumpNetwork(tester);
      await tester.tap(find.byIcon(Icons.arrow_back).first);
      await pumpNetwork(tester);
      expect(find.text('Entrar'), findsOneWidget);
      expect(controller.signedIn, isFalse);
      expect(store.token, isNull);
      expect(server.revoked, ['Bearer owner-a']);
    },
  );
}
