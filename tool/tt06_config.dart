void validateTt06Configuration(
  Map<String, dynamic> api,
  Map<String, dynamic> google,
) {
  const apiKeys = {'API_BASE_URL', 'API_ENVIRONMENT', 'API_ALLOW_LOCAL_HTTP'};
  if (api.keys.toSet().difference(apiKeys).isNotEmpty ||
      api['API_BASE_URL'] !=
          'https://labflow-saas-production.up.railway.app/api/v1' ||
      !{'staging', 'production'}.contains(api['API_ENVIRONMENT']) ||
      api['API_ALLOW_LOCAL_HTTP'] != false) {
    throw FormatException(
      'TT-06 requiere el HTTPS de pruebas y configuración pública sin campos adicionales.',
    );
  }
  if (google.length != 1 || !google.containsKey('GOOGLE_SERVER_CLIENT_ID')) {
    throw FormatException(
      'El archivo Google sólo debe contener GOOGLE_SERVER_CLIENT_ID; excluye secretos.',
    );
  }
  final id = google['GOOGLE_SERVER_CLIENT_ID'];
  if (id is! String ||
      !RegExp(
        r'^\d+-[a-zA-Z0-9_-]+\.apps\.googleusercontent\.com$',
      ).hasMatch(id)) {
    throw FormatException(
      'Falta un Client ID web de Google válido, sin espacios exteriores.',
    );
  }
}
