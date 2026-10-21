import 'package:flutter/foundation.dart';

class AppConfig {
  static const environment = String.fromEnvironment(
    'API_ENVIRONMENT',
    defaultValue: 'production',
  );
  static const allowLocalHttp = bool.fromEnvironment('API_ALLOW_LOCAL_HTTP');
  static const _rawBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://labflow-saas-production.up.railway.app/api/v1',
  );
  static String get apiBaseUrl => normalize(_rawBaseUrl);

  static String normalize(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !{'https', 'http'}.contains(uri.scheme)) {
      throw StateError('API_BASE_URL no es una URL válida.');
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    if (path.isNotEmpty && path != '/api/v1') {
      throw StateError('Usa el origen de la API o su prefijo /api/v1.');
    }
    return uri.replace(path: '/api/v1').toString();
  }

  static void validateUrl(
    String value, {
    String apiEnvironment = environment,
    bool localHttp = allowLocalHttp,
  }) {
    final uri = Uri.parse(normalize(value));
    if (!{'development', 'staging', 'production'}.contains(apiEnvironment)) {
      throw StateError('API_ENVIRONMENT no es válido.');
    }
    final local = {
      'localhost',
      '127.0.0.1',
      '10.0.2.2',
      '::1',
    }.contains(uri.host);
    if (uri.scheme != 'https' &&
        (kReleaseMode ||
            kProfileMode ||
            apiEnvironment != 'development' ||
            !localHttp ||
            !local)) {
      throw StateError(
        'La API debe usar HTTPS. HTTP local requiere desarrollo y autorización explícita.',
      );
    }
  }

  static void validate() => validateUrl(apiBaseUrl);
}
