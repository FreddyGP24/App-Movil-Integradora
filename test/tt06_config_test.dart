import 'package:flutter_test/flutter_test.dart';
import '../tool/tt06_config.dart';

void main() {
  final api = {
    'API_BASE_URL': 'https://labflow-saas-production.up.railway.app/api/v1',
    'API_ENVIRONMENT': 'production',
    'API_ALLOW_LOCAL_HTTP': false,
  };
  final google = {
    'GOOGLE_SERVER_CLIENT_ID': '123-fictitious.apps.googleusercontent.com',
  };
  test('TT-06 acepta únicamente el destino HTTPS de pruebas', () {
    expect(() => validateTt06Configuration(api, google), returnsNormally);
    for (final url in [
      'http://127.0.0.1:8000/api/v1',
      'https://foreign.example/api/v1',
    ]) {
      expect(
        () => validateTt06Configuration({...api, 'API_BASE_URL': url}, google),
        throwsFormatException,
      );
    }
    expect(
      () => validateTt06Configuration({
        ...api,
        'API_ALLOW_LOCAL_HTTP': true,
      }, google),
      throwsFormatException,
    );
  });
  test('TT-06 rechaza secretos y Google sin configurar antes de compilar', () {
    expect(
      () => validateTt06Configuration(api, {
        ...google,
        'CLIENT_SECRET': 'fictitious',
      }),
      throwsFormatException,
    );
    expect(
      () =>
          validateTt06Configuration({...api, 'PASSWORD': 'fictitious'}, google),
      throwsFormatException,
    );
    for (final id in [
      '',
      ' 123-fictitious.apps.googleusercontent.com',
      'not-a-client',
    ]) {
      expect(
        () => validateTt06Configuration(api, {'GOOGLE_SERVER_CLIENT_ID': id}),
        throwsFormatException,
      );
    }
  });
}
