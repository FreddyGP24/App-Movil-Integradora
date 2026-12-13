import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/order_push_registration.dart';
import 'package:labflow_mobile/services/secure_store.dart';

class _RegistrationApi extends ApiClient {
  _RegistrationApi() : super(SecureStore());

  final started = Completer<void>();
  final reply = Completer<Map<String, dynamic>>();

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? data,
    String? token,
    int? expectedStatus,
    String? idempotencyKey,
  }) {
    expect(path, '/notificaciones/ordenes/dispositivo');
    expect(data, {'token': 'fixture-fcm-token'});
    started.complete();
    return reply.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.lidia.labflow_mobile/order_push');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  final expires = DateTime.utc(2099, 2);
  final response = {
    'data': {'scope': 'a' * 64, 'vigente_hasta': expires.toIso8601String()},
  };

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'getToken' ? 'fixture-fcm-token' : null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('stores the returned push scope for the current session', () async {
    final api = _RegistrationApi();
    addTearDown(api.close);
    final registration = OrderPushRegistration();
    final sync = registration.sync(api, () => true);
    await api.started.future;
    api.reply.complete(response);
    await sync;

    expect(calls.map((call) => call.method), ['getToken', 'bind']);
    expect(calls.last.arguments, {
      'scope': 'a' * 64,
      'expiresAt': expires.millisecondsSinceEpoch,
    });
  });

  test(
    'sign-out or a laboratory change discards a late registration',
    () async {
      final api = _RegistrationApi();
      addTearDown(api.close);
      final registration = OrderPushRegistration();
      final sync = registration.sync(api, () => true);
      await api.started.future;
      await registration.clear();
      api.reply.complete(response);
      await sync;

      expect(calls.map((call) => call.method), ['getToken', 'clear']);
    },
  );
}
