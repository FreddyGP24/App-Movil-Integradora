import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/models/report_catalog.dart';
import 'package:labflow_mobile/models/report_sharing.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/services/secure_store.dart';
import 'package:labflow_mobile/services/report_sharing.dart';

class _SheetProbe implements ReportShareSheet {
  _SheetProbe(this.callback);
  final Future<ReportShareAction> Function(Uri) callback;
  @override
  Future<ReportShareAction> open(Uri link) => callback(link);
}

class _MemoryStore extends SecureStore {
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
  Future<String> deviceId() async => 'hu25-acceptance-fictitious';
}

void main() {
  const enabled = bool.fromEnvironment('RUN_HU25_LOCAL_ACCEPTANCE');
  late Map<String, dynamic> fixture;
  late AppController controller;

  setUp(() async {
    fixture =
        jsonDecode(
              await File(
                Platform.environment['HU25_ACCEPTANCE_FIXTURE']!,
              ).readAsString(),
            )
            as Map<String, dynamic>;
    final uri = Uri.parse(fixture['api_url'] as String);
    if (fixture['fixture_only'] != true || uri.host != '127.0.0.1') {
      throw StateError('Esta aceptación sólo admite un fixture local aislado.');
    }
    final store = _MemoryStore();
    controller = AppController(
      secureStore: store,
      client: ApiClient(store, dio: Dio(BaseOptions(baseUrl: uri.toString()))),
    );
    await controller.initialize();
  });
  tearDown(() async {
    await controller.logout();
    controller.dispose();
  });

  Future<void> login(String profile) async {
    final account = fixture[profile] as Map;
    await controller.login(
      email: account['email'] as String,
      password: account['password'] as String,
    );
    await controller.selectLaboratory(account['laboratory_id'] as String);
    expect(controller.user!.role, 'QUIMICO');
    expect(controller.authenticated, isTrue);
  }

  test(
    'HU-25.01 Flutter consulta estados, versiones y aislamiento en Laravel HTTP real',
    () async {
      await login('ready');
      final a = fixture['ready'] as Map;
      final catalog = await controller.labApi.reportCatalog(
        a['order_id'] as String,
        laboratoryId: a['laboratory_id'] as String,
      );
      expect(catalog.status, ReportStatus.available);
      expect(catalog.versions.map((v) => v.number), [2, 1]);
      expect(catalog.versions.every((v) => v.canOpen), isTrue);
      final draft = await controller.labApi.reportCatalog(
        fixture['draft_order_id'] as String,
        laboratoryId: a['laboratory_id'] as String,
      );
      expect(draft.status, ReportStatus.draft);
      expect(draft.versions, isEmpty);
      await expectLater(
        controller.labApi.reportCatalog(
          fixture['foreign']['order_id'] as String,
          laboratoryId: a['laboratory_id'] as String,
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)),
      );
      await controller.logout();
      await login('pending');
      final p = fixture['pending'] as Map;
      final pending = await controller.labApi.reportCatalog(
        p['order_id'] as String,
        laboratoryId: p['laboratory_id'] as String,
      );
      expect(pending.status, ReportStatus.pending);
      expect(pending.versions.single.canOpen, isFalse);
      expect(pending.versions.single.pdfPath, isNull);
    },
    skip: !enabled,
  );

  test(
    'HU-25.02 Flutter descarga el mismo PDF conservado para cada versión web',
    () async {
      await login('ready');
      final a = fixture['ready'] as Map;
      final catalog = await controller.labApi.reportCatalog(
        a['order_id'] as String,
        laboratoryId: a['laboratory_id'] as String,
      );
      for (final version in catalog.versions) {
        final bytes = await controller.labApi.authorizedReportPdf(
          a['order_id'] as String,
          version,
          laboratoryId: a['laboratory_id'] as String,
        );
        final expected = (fixture['versions'] as List).singleWhere(
          (v) => v['id'] == version.id,
        );
        expect(sha256.convert(bytes).toString(), expected['sha256']);
        expect(utf8.decode(bytes.take(5).toList()), '%PDF-');
      }
    },
    skip: !enabled,
  );

  for (final action in [
    ReportShareAction.cancelled,
    ReportShareAction.unconfirmed,
  ]) {
    test(
      'HU-25.03-05 enlace real ${action.value}: PDF exacto y revocación',
      () async {
        await login('ready');
        final a = fixture['ready'] as Map;
        final catalog = await controller.labApi.reportCatalog(
          a['order_id'] as String,
          laboratoryId: a['laboratory_id'] as String,
        );
        expect(catalog.canShare, isTrue);
        final version = catalog.versions.first;
        final publicClient = Dio(
          BaseOptions(
            responseType: ResponseType.bytes,
            validateStatus: (_) => true,
          ),
        );
        addTearDown(() => publicClient.close(force: true));
        Uri? issuedLink;
        final sharing = ReportSharing(
          controller,
          sheet: _SheetProbe((link) async {
            issuedLink = link;
            final response = await publicClient.getUri<List<int>>(link);
            expect(response.statusCode, 200);
            expect(sha256.convert(response.data!).toString(), version.sha256);
            expect(response.headers.value('referrer-policy'), 'no-referrer');
            return action;
          }),
        );
        final result = await sharing.share(a['order_id'] as String, version);
        expect(result.action, action);
        expect(result.auditRecorded, isTrue);
        expect(issuedLink, isNotNull);
        if (action == ReportShareAction.unconfirmed) {
          expect((await publicClient.getUri(issuedLink!)).statusCode, 200);
          await controller.logout();
        }
        expect((await publicClient.getUri(issuedLink!)).statusCode, 410);
      },
      skip: !enabled,
    );
  }
}
