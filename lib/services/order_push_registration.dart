import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'api_client.dart';

class OrderPushRegistration {
  static const _channel = MethodChannel('com.lidia.labflow_mobile/order_push');
  int _revision = 0;
  int? _registering;

  bool get _onAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> sync(ApiClient client, bool Function() isCurrent) async {
    final revision = _revision;
    if (!_onAndroid || _registering == revision) return;
    _registering = revision;
    try {
      final token = await _channel.invokeMethod<String>('getToken');
      if (token == null || revision != _revision || !isCurrent()) return;
      final response = await client.post(
        '/notificaciones/ordenes/dispositivo',
        data: {'token': token},
      );
      final data = response['data'];
      if (data is! Map || revision != _revision || !isCurrent()) return;
      final scope = data['scope'];
      final rawExpiry = data['vigente_hasta'];
      final expires = rawExpiry is String ? DateTime.tryParse(rawExpiry) : null;
      if (scope is! String || expires == null || !expires.isUtc) return;
      await _channel.invokeMethod<void>('bind', {
        'scope': scope,
        'expiresAt': expires.millisecondsSinceEpoch,
      });
    } on ApiException {
      // Registration is best effort and retries when the session is resumed.
    } on PlatformException {
      // Firebase or Google Play services may be unavailable on the device.
    } on MissingPluginException {
      // The app may be running without the Android bridge.
    } finally {
      if (_registering == revision) _registering = null;
    }
  }

  Future<void> clear() async {
    _revision++;
    if (!_onAndroid) return;
    try {
      await _channel.invokeMethod<void>('clear');
    } on PlatformException {
      // The API also checks revocation and laboratory membership before sending.
    } on MissingPluginException {
      // No Android registration to clear.
    }
  }
}
