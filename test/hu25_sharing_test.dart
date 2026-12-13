import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/report_catalog.dart';
import 'package:labflow_mobile/models/report_sharing.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/report_sharing.dart';
import 'package:labflow_mobile/widgets/report_share_button.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'hu25_reports_test.dart' as reports;
import 'widget_network.dart';

const attemptId = '10000000-0000-4000-8000-000000000966';

class Sheet implements ReportShareSheet {
  final opened = <Uri>[];
  ReportShareAction action = ReportShareAction.cancelled;
  FutureOr<void> Function()? onOpen;
  @override
  Future<ReportShareAction> open(Uri uri) async {
    opened.add(uri);
    await onOpen?.call();
    return action;
  }
}

class SharingFixture {
  SharingFixture() {
    version = ReportCatalog.fromResponse(
      reports.catalog(electronicallySigned: true),
      orderId: reports.orderId,
      tenantId: 'a',
    ).versions.single;
    h.server.handler = (request) {
      if (request.path.endsWith('/reportes')) {
        final wait = delayedCatalog;
        if (wait != null) return wait.future;
        return Future.value(auth.json(currentCatalog()));
      }
      if (request.path.endsWith('/compartir')) {
        return Future.value(auth.json(grant(), denied ? 403 : 201));
      }
      if (request.path.endsWith('/compartir/$attemptId')) {
        final action = request.data['accion'] as String;
        actions.add(action);
        return Future.value(
          auth.json({
            'data': {
              'intento_id': attemptId,
              'version_id': version.id,
              'estado': action,
              'entrega_confirmada': false,
            },
          }, failOutcomeAudit && action != 'menu_abierto' ? 503 : 200),
        );
      }
      return null;
    };
  }
  final h = auth.Harness();
  final sheet = Sheet();
  late final ReportVersion version;
  bool permission = true;
  bool electronicallySigned = true;
  bool denied = false;
  bool foreignUrl = false;
  bool failOutcomeAudit = false;
  Completer<ResponseBody>? delayedCatalog;
  final actions = <String>[];
  Future<void> ready() => listing.ready(h);
  ReportSharing get service => ReportSharing(h.controller, sheet: sheet);
  Map<String, dynamic> currentCatalog() {
    final response = reports.catalog(
      electronicallySigned: electronicallySigned,
    );
    response['data']['acciones'] = {'compartir': permission};
    return response;
  }

  Map<String, dynamic> grant() {
    final expiry = DateTime.now().toUtc().add(const Duration(minutes: 4));
    final seconds = expiry.millisecondsSinceEpoch ~/ 1000;
    return {
      'data': {
        'intento_id': attemptId,
        'version_id': version.id,
        'version': version.number,
        'sha256': version.sha256,
        'canal': 'sistema',
        'expira_at': DateTime.fromMillisecondsSinceEpoch(
          seconds * 1000,
          isUtc: true,
        ).toIso8601String(),
        'url': Uri.https(
          foreignUrl ? 'otro.test' : 'fixture.test',
          '/reportes/compartidos/a/$attemptId',
          {'expires': '$seconds', 'signature': 'a' * 64},
        ).toString(),
      },
    };
  }
}

void main() {
  for (final revoked in [false, true]) {
    test(
      'TT-07 espera validar la sesion al cerrar compartir (revocada: $revoked)',
      () async {
        final f = SharingFixture();
        await f.ready();
        final started = Completer<void>();
        final validation = Completer<ResponseBody>();
        final previous = f.h.server.handler;
        f.h.server.handler = (request) {
          if (request.path == '/auth/me') {
            started.complete();
            return validation.future;
          }
          return previous?.call(request);
        };
        late Future<void> resume;
        f.sheet.onOpen = () {
          resume = f.h.controller.revalidateSessionOnResume();
        };
        final sharing = f.service.share(reports.orderId, f.version);
        final assertion = revoked
            ? expectLater(sharing, throwsA(isA<ApiException>()))
            : null;
        await started.future;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        validation.complete(
          revoked
              ? auth.json({
                  'error': {'codigo': 'NO_AUTENTICADO'},
                }, 401)
              : auth.json({'data': auth.context(token: 'token-a', lab: 'a')}),
        );
        await resume;
        if (revoked) {
          await assertion;
          expect(f.actions, ['menu_abierto']);
        } else {
          final result = await sharing;
          expect(result.auditRecorded, isTrue);
          expect(f.actions, ['menu_abierto', 'cancelado']);
        }
      },
    );
  }

  for (final action in [
    ReportShareAction.cancelled,
    ReportShareAction.unconfirmed,
    ReportShareAction.unavailable,
  ]) {
    test('HU-25.05 ${action.value} se audita sin confirmar envío', () async {
      final f = SharingFixture();
      await f.ready();
      f.sheet.action = action;
      f.sheet.onOpen = () => expect(f.actions, ['menu_abierto']);
      final result = await f.service.share(reports.orderId, f.version);
      expect(f.actions, ['menu_abierto', action.value]);
      expect(f.actions, isNot(contains('enviado')));
      expect(result.auditRecorded, isTrue);
      expect(result.message.toLowerCase(), contains('no'));
      expect(
        f.sheet.opened.single.queryParameters.containsKey('signature'),
        isTrue,
      );
    });

    test(
      'HU-25.05 ${action.value} espera la sesión al volver del menú',
      () async {
        final f = SharingFixture();
        await f.ready();
        final validationStarted = Completer<void>();
        final validation = Completer<ResponseBody>();
        final handler = f.h.server.handler;
        f.h.server.handler = (request) {
          if (request.path == '/auth/me') {
            validationStarted.complete();
            return validation.future;
          }
          return handler?.call(request);
        };
        f.sheet.action = action;
        f.sheet.onOpen = () async {
          unawaited(f.h.controller.revalidateSessionOnResume());
          await validationStarted.future;
        };
        final sharing = f.service.share(reports.orderId, f.version);
        await validationStarted.future;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(f.actions, ['menu_abierto']);
        validation.complete(auth.json({'data': auth.context(lab: 'a')}));
        final result = await sharing;
        expect(result.auditRecorded, isTrue);
        expect(f.actions, ['menu_abierto', action.value]);
        expect(f.sheet.opened, hasLength(1));
        expect(f.actions, isNot(contains('enviado')));
      },
    );
  }

  test('HU-25.05 sesión revocada al volver no registra el resultado', () async {
    final f = SharingFixture();
    await f.ready();
    final handler = f.h.server.handler;
    f.h.server.handler = (request) => request.path == '/auth/me'
        ? Future.value(auth.json({'message': 'Sin sesión'}, 401))
        : handler?.call(request);
    await expectLater(
      f.service.share(reports.orderId, f.version),
      throwsA(isA<ApiException>()),
    );
    expect(f.h.controller.authenticated, isFalse);
    expect(f.actions, ['menu_abierto']);
    expect(f.sheet.opened, hasLength(1));
  });

  test('HU-25.03 permiso ausente o rechazo servidor no abre el menú', () async {
    final f = SharingFixture();
    await f.ready();
    f.permission = false;
    await expectLater(
      f.service.share(reports.orderId, f.version),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
    expect(
      f.h.server.requests.where((r) => r.path.endsWith('/compartir')),
      isEmpty,
    );
    f.permission = true;
    f.denied = true;
    await expectLater(
      f.service.share(reports.orderId, f.version),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
    expect(f.sheet.opened, isEmpty);
  });

  test('HU-25.03 vuelve a validar la firma antes de pedir el enlace', () async {
    final f = SharingFixture()..electronicallySigned = false;
    await f.ready();
    await expectLater(
      f.service.share(reports.orderId, f.version),
      throwsA(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          'FIRMA_ELECTRONICA_REQUERIDA',
        ),
      ),
    );
    expect(
      f.h.server.requests.where(
        (request) => request.path.endsWith('/compartir'),
      ),
      isEmpty,
    );
    expect(f.sheet.opened, isEmpty);
  });

  testWidgets(
    'HU-25.03 una versión pendiente de firma se puede consultar y no ofrece compartir',
    (tester) async {
      final f = SharingFixture()..electronicallySigned = false;
      await tester.runAsync(f.ready);
      final version = ReportCatalog.fromResponse(
        f.currentCatalog(),
        orderId: reports.orderId,
        tenantId: 'a',
      ).versions.single;
      expect(version.canOpen, isTrue);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                ReportShareButton(
                  controller: f.h.controller,
                  orderId: reports.orderId,
                  orderFolio: 'ORD-FICTICIA',
                  version: version,
                  service: f.service,
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byTooltip('Compartir reporte'), findsNothing);
    },
  );

  test('HU-25.03 un enlace ajeno nunca llega al menú del sistema', () async {
    final f = SharingFixture();
    await f.ready();
    f.foreignUrl = true;
    await expectLater(
      f.service.share(reports.orderId, f.version),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'RESPUESTA_INVALIDA'),
      ),
    );
    expect(f.sheet.opened, isEmpty);
    expect(f.actions, isEmpty);
  });

  test('HU-25.03 Railway acepta el enlace del dominio público de LIDIA', () {
    final f = SharingFixture();
    final response = f.grant();
    final original = Uri.parse(response['data']['url'] as String);
    final canonical = original.replace(host: 'lidiamx.com');
    const railway = 'https://labflow-saas-production.up.railway.app/api/v1';

    ReportShareGrant parse(Uri uri, {String api = railway}) {
      response['data']['url'] = uri.toString();
      return ReportShareGrant.fromResponse(
        response,
        version: f.version,
        laboratoryId: 'a',
        apiBaseUrl: api,
      );
    }

    expect(parse(canonical).uri, canonical);
    expect(
      () => parse(canonical, api: 'https://otro.test/api/v1'),
      throwsFormatException,
    );
    for (final invalid in [
      canonical.replace(scheme: 'http'),
      canonical.replace(port: 444),
      canonical.replace(host: 'lidiamx.com.otro.test'),
      canonical.replace(userInfo: 'ajeno'),
      canonical.replace(path: '/reportes/compartidos/otro/$attemptId'),
      canonical.replace(
        queryParameters: {'expires': '0', 'signature': 'a' * 64},
      ),
    ]) {
      expect(() => parse(invalid), throwsFormatException);
    }
  });

  test(
    'HU-25.05 un fallo al registrar el resultado no inventa confirmación',
    () async {
      final f = SharingFixture();
      await f.ready();
      f.failOutcomeAudit = true;
      final result = await f.service.share(reports.orderId, f.version);
      expect(result.auditRecorded, isFalse);
      expect(result.message, contains('no está confirmada'));
    },
  );

  test(
    'HU-25.04 cambio A-B-A durante consulta invalida la compartición',
    () async {
      final f = SharingFixture();
      await f.ready();
      f.delayedCatalog = Completer<ResponseBody>();
      final sharing = f.service.share(reports.orderId, f.version);
      final assertion = expectLater(sharing, throwsA(isA<ApiException>()));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await f.h.controller.selectLaboratory('b');
      await f.h.controller.selectLaboratory('a');
      f.delayedCatalog!.complete(auth.json(f.currentCatalog()));
      await assertion;
      expect(f.sheet.opened, isEmpty);
    },
  );

  testWidgets(
    'HU-25.03 identidad y versión se confirman antes de preparar enlace',
    (tester) async {
      final f = SharingFixture();
      await tester.runAsync(f.ready);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                ReportShareButton(
                  controller: f.h.controller,
                  orderId: reports.orderId,
                  orderFolio: 'ORD-FICTICIA',
                  patientName: 'Persona ficticia',
                  version: f.version,
                  service: f.service,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Compartir reporte'));
      await pumpNetwork(tester);
      expect(find.textContaining('ORD-FICTICIA'), findsOneWidget);
      expect(find.textContaining('Persona ficticia'), findsOneWidget);
      expect(find.textContaining('Versión: 1'), findsOneWidget);
      expect(
        f.h.server.requests.where((r) => r.path.endsWith('/compartir')),
        isEmpty,
      );
      await tester.tap(find.text('Cancelar'));
      await pumpNetwork(tester);
      expect(f.sheet.opened, isEmpty);
      await tester.tap(find.byTooltip('Compartir reporte'));
      await pumpNetwork(tester);
      await tester.tap(find.text('Abrir menú de compartir'));
      await pumpNetwork(tester);
      expect(f.sheet.opened, hasLength(1));
      expect(f.actions, ['menu_abierto', 'cancelado']);
      expect(find.textContaining('Compartición cancelada'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(f.h.controller.logout);
    },
  );

  testWidgets(
    'HU-25.04 el modal oculta la identidad anterior al cambiar de laboratorio',
    (tester) async {
      final f = SharingFixture();
      await tester.runAsync(f.ready);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                ReportShareButton(
                  controller: f.h.controller,
                  orderId: reports.orderId,
                  orderFolio: 'ORD-FICTICIA',
                  patientName: 'Persona ficticia',
                  version: f.version,
                  service: f.service,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Compartir reporte'));
      await pumpNetwork(tester);
      await tester.runAsync(() async {
        await f.h.controller.selectLaboratory('b');
        await f.h.controller.selectLaboratory('a');
      });
      await pumpNetwork(tester);
      expect(find.textContaining('Persona ficticia'), findsNothing);
      expect(find.text('Abrir menú de compartir'), findsNothing);
      await tester.tap(find.text('Cerrar'));
      await pumpNetwork(tester);
      expect(tester.takeException(), isNull);
      expect(f.sheet.opened, isEmpty);
    },
  );
}
