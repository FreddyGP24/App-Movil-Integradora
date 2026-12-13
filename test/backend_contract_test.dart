import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';

import 'widget_test.dart' show MemoryStore;

/// Responses exported by Laravel HTTP tests, never hand-maintained API doubles.
class ExportedBackend implements HttpClientAdapter {
  ExportedBackend(this.document);
  final Map<String, dynamic> document;
  final requests = <RequestOptions>[];
  bool revoked = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions request,
    Stream<Uint8List>? stream,
    Future<dynamic>? cancel,
  ) async {
    requests.add(request);
    final expected = document['expected'] as Map;
    final operation = switch ((request.method, request.path)) {
      ('POST', '/auth/login') => 'login',
      ('POST', '/auth/tenant') => 'selected',
      ('GET', '/auth/me') => revoked ? 'revoked' : 'me',
      ('GET', '/pacientes') => 'patients',
      ('GET', '/ordenes') => 'orders',
      ('POST', '/auth/logout') => 'logout',
      ('GET', final path) when path == '/pacientes/${expected['patient_id']}' =>
        'patient',
      ('GET', final path)
          when path == '/pacientes/${expected['foreign_patient_id']}' =>
        'foreign_patient',
      _ => throw StateError(
        'Unexpected contract operation: ${request.method} ${request.path}',
      ),
    };
    if (operation == 'logout') revoked = true;
    final response = document['cases'][operation] as Map;
    return ResponseBody.fromString(
      response['body'] == null ? '' : jsonEncode(response['body']),
      response['status'] as int,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'TT-04 Flutter consumes real Laravel session, patient, order and error contracts',
    () async {
      const path = String.fromEnvironment(
        'TT04_BACKEND_CONTRACT',
        defaultValue: 'test/fixtures/tt04-backend.json',
      );
      final document =
          jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
      expect(document['format'], 1);
      expect(document['backend_sha'], matches(RegExp(r'^[0-9a-f]{40}$')));
      final expected = document['expected'] as Map;
      final backend = ExportedBackend(document);
      final store = MemoryStore();
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = backend;
      // Preserve the exported expiration. Replay at the instant just before expiry.
      final expiry = DateTime.parse(
        document['cases']['login']['body']['data']['expira_at'] as String,
      );
      final controller = AppController(
        secureStore: store,
        client: ApiClient(store, dio: dio),
        now: () => expiry.subtract(const Duration(minutes: 1)),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.login(
        email: expected['email'] as String,
        password: 'fictitious',
      );
      expect(backend.requests.map((request) => request.path), [
        '/auth/login',
        '/auth/tenant',
      ]);
      expect(backend.requests.first.data['correo'], expected['email']);
      expect(controller.user!.id, expected['account_id']);
      expect(backend.requests.last.data, {'tenant_id': expected['tenant_id']});
      expect(controller.authenticated, true);
      expect(controller.activeTenantId, expected['tenant_id']);
      expect(controller.user!.role, 'QUIMICO');
      expect(store.token, 'fictional-selected-token');
      final patients = await controller.labApi.patients();
      expect(patients.single.id, expected['patient_id']);
      expect(patients.single.fullName, expected['patient_name']);
      expect(patients.single.birthDate, expected['birth_date']);
      final (patient, orders) = await controller.labApi.patient(
        expected['patient_id'] as String,
      );
      expect(patient.id, expected['patient_id']);
      expect(orders.single.id, expected['order_id']);
      expect(orders.single.patientId, patient.id);
      expect(orders.single.patientName, patient.fullName);
      expect(orders.single.status, isNotEmpty);
      await expectLater(
        controller.labApi.patient(expected['foreign_patient_id'] as String),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'HTTP', 404)
              .having((e) => e.code, 'code', 'NO_ENCONTRADO'),
        ),
      );
      await controller.logout();
      expect(controller.signedIn, false);
      expect(store.token, isNull);
      await expectLater(
        controller.apiClient.get('/auth/me', token: 'fictional-selected-token'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'HTTP', 401)),
      );
    },
  );
}
