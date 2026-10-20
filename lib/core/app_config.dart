class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://labflow-saas-production.up.railway.app/api/v1',
  );

  static void validate() {
    final uri = Uri.tryParse(apiBaseUrl);

    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw StateError('API_BASE_URL no es una URL válida.');
    }

    final isLocal =
        uri.host == 'localhost' ||
        uri.host == '127.0.0.1' ||
        uri.host == '10.0.2.2' ||
        uri.host.startsWith('192.168.') ||
        uri.host.startsWith('10.');

    if (!isLocal && uri.scheme != 'https') {
      throw StateError('La API debe usar HTTPS fuera del entorno local.');
    }
  }
}
