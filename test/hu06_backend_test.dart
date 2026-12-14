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
    'HU-06.04 web reset accepts new Flutter login and revokes the prior mobile token',
    () async {
      expect(const bool.fromEnvironment('HU06_DISPOSABLE_BACKEND'), isTrue);
      expect(AppConfig.apiBaseUrl, 'http://127.0.0.1:18066/api/v1');
      final fixtureFile = File(
        const String.fromEnvironment('HU06_FIXTURE_FILE'),
      );
      final fixture = jsonDecode(await fixtureFile.readAsString()) as Map;
      final store = Store();
      final controller = AppController(secureStore: store);
      final browser = HttpClient();
      addTearDown(() {
        controller.dispose();
        browser.close(force: true);
      });
      await controller.initialize();
      final oldPassword = fixture['password'] as String;
      await controller.login(
        email: fixture['correo'] as String,
        password: oldPassword,
      );
      await controller.selectLaboratory(fixture['tenant_a'] as String);
      final oldToken = store.token!;
      await controller.requestPasswordRecovery(fixture['correo'] as String);
      final messages =
          jsonDecode(
                await File(
                  '${fixtureFile.parent.path}/mail.json',
                ).readAsString(),
              )
              as List;
      final link = Uri.parse(
        messages.where((m) => m['url'] != null).last['url'] as String,
      );
      expect(link.scheme, 'http');
      expect(link.host, '127.0.0.1');
      expect(link.port, 18066);
      expect(link.path, '/reset-password');
      expect(link.hasQuery, isFalse);
      final fragment = Uri.splitQueryString(link.fragment);
      final page = await (await browser.getUrl(
        link.replace(fragment: ''),
      )).close();
      expect(page.statusCode, 200);
      final cookies = page.cookies;
      final html = await utf8.decoder.bind(page).join();
      final csrf = RegExp(
        r'name="_token"\s+value="([^"]+)"',
      ).firstMatch(html)?.group(1);
      expect(
        csrf != null && csrf.isNotEmpty,
        isTrue,
        reason: 'The real reset form must include CSRF.',
      );
      final newPassword =
          'NuevaFicticia-HU06-${DateTime.now().microsecondsSinceEpoch}';
      Future<HttpClientResponse> submit() async {
        final request = await browser.postUrl(link.replace(fragment: ''));
        request.followRedirects = false;
        request.cookies.addAll(cookies);
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        request.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
        );
        request.write(
          Uri(
            queryParameters: {
              '_token': csrf!,
              'correo': fragment['correo']!,
              'token': fragment['token']!,
              'password': newPassword,
              'password_confirmation': newPassword,
            },
          ).query,
        );
        return request.close();
      }

      final changed = await submit();
      expect(changed.statusCode, 200);
      await changed.drain<void>();
      await controller.revalidateSessionOnResume();
      expect(store.token, isNull);
      expect(controller.signedIn, isFalse);
      await expectLater(
        controller.apiClient.get('/auth/me', token: oldToken),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'HTTP', 401)),
      );
      await expectLater(
        controller.login(
          email: fixture['correo'] as String,
          password: oldPassword,
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'HTTP', 401)),
      );
      await controller.login(
        email: fixture['correo'] as String,
        password: newPassword,
      );
      expect(controller.signedIn, isTrue);
      await controller.logout();
      final replay = await submit();
      expect(replay.statusCode, 422);
      final error = jsonDecode(await utf8.decoder.bind(replay).join()) as Map;
      expect((error['error'] as Map)['codigo'], 'ENLACE_INVALIDO');
      fixture['password'] = newPassword;
      await fixtureFile.writeAsString(jsonEncode(fixture));
      await File('build/HU-06.04-backend-result.json').writeAsString(
        jsonEncode({
          'task': 'HU-06.04',
          'web_form_served': true,
          'csrf_and_session_cookie_submitted': true,
          'web_http_reset_completed': true,
          'new_flutter_login_verified': true,
          'old_password_rejected': true,
          'old_token_rejected': true,
          'mobile_context_cleared_on_resume': true,
          'one_use_link_verified': true,
          'browser_javascript_or_physical_device_executed': false,
        }),
      );
    },
    skip: !runBackend,
  );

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
      expect(controller.authenticated, isTrue);
      expect(controller.activeTenantId, fixture['tenant_a']);
      expect(store.token?.length, 64);
      expect(controller.laboratories.single.role, 'QUIMICO');
      await expectLater(
        controller.selectLaboratory(fixture['tenant_b'] as String),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'HTTP', 403)),
      );
      expect(controller.activeTenantId, fixture['tenant_a']);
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
