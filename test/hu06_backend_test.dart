import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/app_config.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/services/google_identity.dart';

import 'hu05_test.dart' show Store;

const runBackend = bool.fromEnvironment('RUN_HU06_BACKEND_ACCEPTANCE');

void main() {
  test(
    'HU-06.03 Dart requests the shared recovery Mailable from real Laravel',
    () async {
      expect(const bool.fromEnvironment('HU06_DISPOSABLE_BACKEND'), isTrue);
      expect(AppConfig.apiBaseUrl, 'http://127.0.0.1:18066/api/v1');
      final fixtureFile = File(
        const String.fromEnvironment('HU06_FIXTURE_FILE'),
      );
      final fixture = jsonDecode(await fixtureFile.readAsString()) as Map;
      final store = Store();
      final controller = AppController(secureStore: store);
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.requestPasswordRecovery(fixture['correo'] as String);
      await controller.requestPasswordRecovery(
        fixture['google_only_correo'] as String,
      );
      await controller.requestPasswordRecovery('missing.hu06@example.test');
      final messages =
          jsonDecode(
                await File(
                  '${fixtureFile.parent.path}/mail.json',
                ).readAsString(),
              )
              as List;
      final local = messages.where((m) => m['url'] != null).last as Map;
      final link = Uri.parse(local['url'] as String);
      expect(link.host, '127.0.0.1');
      expect(link.port, 18066);
      expect(link.path, '/reset-password');
      expect(link.hasQuery, isFalse);
      expect(link.fragment.isNotEmpty, isTrue);
      expect((local['html'] as String).contains('60 minutos'), isTrue);
      final googleOnly = messages.where((m) => m['url'] == null).last as Map;
      expect((googleOnly['html'] as String).contains('Google'), isTrue);
      expect(store.token, isNull);
      expect(controller.signedIn, isFalse);
      await File('build/HU-06.03-backend-result.json').writeAsString(
        jsonEncode({
          'task': 'HU-06.03',
          'backend': 'Laravel real; disposable SQLite',
          'same_mailable_as_web': true,
          'secure_fragment_link': true,
          'google_only_guidance_without_reset_link': true,
          'mail_transport':
              'local Mail fake; no external SMTP delivery claimed',
        }),
      );
    },
    skip: !runBackend,
  );

  test(
    'HU-06.02 Dart exchanges signed test JWT with real Laravel and cannot bypass memberships',
    () async {
      expect(const bool.fromEnvironment('HU06_DISPOSABLE_BACKEND'), isTrue);
      expect(AppConfig.apiBaseUrl, 'http://127.0.0.1:18066/api/v1');
      final fixture =
          jsonDecode(
                await File(
                  const String.fromEnvironment('HU06_FIXTURE_FILE'),
                ).readAsString(),
              )
              as Map;
      final identities = fixture['identities'] as Map;
      final store = Store();
      final controller = AppController(secureStore: store);
      addTearDown(controller.dispose);
      await controller.initialize();
      for (final mode in [
        'wrong_audience',
        'expired',
        'unlinked',
        'no_membership',
      ]) {
        var rejected = false;
        try {
          await controller.loginWithGoogle(
            GoogleIdToken(identities[mode] as String),
          );
        } on ApiException catch (error) {
          rejected = mode == 'no_membership'
              ? error.statusCode == 403
              : error.statusCode == 401;
        }
        expect(
          rejected,
          isTrue,
          reason: 'Laravel must reject the $mode fixture.',
        );
        expect(controller.signedIn, isFalse);
        expect(store.token, isNull);
      }
      await controller.loginWithGoogle(
        GoogleIdToken(identities['valid'] as String),
      );
      expect(controller.signedIn, isTrue);
      expect(controller.authenticated, isFalse);
      expect(store.token?.length, 64);
      expect(
        controller.laboratories.every((lab) => lab.role == 'QUIMICO'),
        isTrue,
      );
      await expectLater(
        controller.selectLaboratory(fixture['tenant_b'] as String),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'HTTP', 403)),
      );
      await controller.selectLaboratory(fixture['tenant_a'] as String);
      expect(controller.authenticated, isTrue);
      expect(controller.user!.role, 'QUIMICO');
      await controller.logout();
      expect(store.token, isNull);
      await File('build/HU-06.02-backend-result.json').writeAsString(
        jsonEncode({
          'task': 'HU-06.02',
          'backend': 'Laravel real; disposable SQLite',
          'google_provider': 'signed fictitious RSA tokens and local JWKS',
          'invalid_identities_rejected': true,
          'membership_isolation_verified': true,
          'server_role_preserved': true,
          'logout_confirmed': true,
        }),
      );
    },
    skip: !runBackend,
  );
}
