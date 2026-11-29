import 'dart:convert';
import 'dart:math';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/app_config.dart';
import '../core/access_profile.dart';

class SecureStore {
  SecureStore({
    String? apiBaseUrl,
    FlutterSecureStorage? storage,
    AccessProfile profile = AccessProfile.clinical,
  }) : _tokenKey =
           'labflow.auth.v1.${base64Url.encode(utf8.encode('${AppConfig.environment}\n${AppConfig.normalize(apiBaseUrl ?? AppConfig.apiBaseUrl)}${profile == AccessProfile.owner ? '\ndueno' : ''}'))}',
       _storage =
           storage ??
           const FlutterSecureStorage(
             aOptions: AndroidOptions(
               storageNamespace: 'labflow_auth_v1',
               resetOnError: false,
             ),
             iOptions: IOSOptions(
               accessibility: KeychainAccessibility.unlocked_this_device,
               synchronizable: false,
             ),
           );
  static const errorMessage =
      'No se pudo acceder al almacenamiento seguro. Desbloquea el dispositivo e intenta de nuevo.';
  static const _deviceKey = 'labflow_device_id';
  final String _tokenKey;
  final FlutterSecureStorage _storage;
  Future<String?> readToken() => _storage.read(key: _tokenKey);
  Future<void> writeToken(String token) =>
      _storage.write(key: _tokenKey, value: token);
  Future<void> clearToken() => _storage.delete(key: _tokenKey);

  Future<String> deviceId() async {
    final existing = await _storage.read(key: _deviceKey);
    if (existing != null && existing.length >= 16) return existing;
    final random = Random.secure();
    final value = List<int>.generate(
      32,
      (_) => random.nextInt(256),
    ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    await _storage.write(key: _deviceKey, value: value);
    return value;
  }
}
