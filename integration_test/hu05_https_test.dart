import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/secure_store.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('HU-05.01 Android consulta HTTPS sin credenciales', (
    tester,
  ) async {
    expect(
      AppConfig.apiBaseUrl,
      'https://labflow-saas-production.up.railway.app/api/v1',
    );
    expect(AppConfig.environment, 'production');
    final store = SecureStore();
    // Si existe un acceso previo, detener la prueba antes de hacer una solicitud.
    expect(await store.readToken(), isNull);
    final api = ApiClient(store);
    try {
      await expectLater(
        api.get('/auth/me'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'HTTP', 401)
              .having((e) => e.code, 'codigo', 'NO_AUTENTICADO'),
        ),
      );
    } finally {
      api.close();
    }
  }, skip: !const bool.fromEnvironment('RUN_REMOTE_CONNECTION_CHECK'));
}
