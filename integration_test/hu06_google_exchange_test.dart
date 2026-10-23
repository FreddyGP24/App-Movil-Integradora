import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:labflow_mobile/screens/login_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('HU-06 intercambio Google real con la API publicada', (
    tester,
  ) async {
    final controller = AppController();
    await controller.initialize();
    if (controller.signedIn) await controller.logout();
    addTearDown(() async {
      await controller.logout();
      controller.dispose();
    });
    final received = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          controller: controller,
          onGoogleIdentity: (identity) async {
            final result = <String, dynamic>{
              'task': 'HU-06',
              'google_identity_received': true,
              'exchange_accepted': false,
              'tokens_or_account_details_recorded': false,
            };
            try {
              // Only boolean diagnostics leave memory. Never record JWT/sub/email.
              final parts = identity.idToken.split('.');
              final header =
                  jsonDecode(
                        utf8.decode(
                          base64Url.decode(base64Url.normalize(parts[0])),
                        ),
                      )
                      as Map;
              final claims =
                  jsonDecode(
                        utf8.decode(
                          base64Url.decode(base64Url.normalize(parts[1])),
                        ),
                      )
                      as Map;
              const webId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
              const androidId = String.fromEnvironment(
                'HU06_ANDROID_CLIENT_ID',
              );
              final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
              result.addAll({
                'rs256': header['alg'] == 'RS256',
                'issuer_allowed': {
                  'accounts.google.com',
                  'https://accounts.google.com',
                }.contains(claims['iss']),
                'audience_matches_web': claims['aud'] == webId,
                'presenter_present': claims['azp'] is String,
                'presenter_matches_web': claims['azp'] == webId,
                'presenter_matches_android':
                    androidId.isNotEmpty && claims['azp'] == androidId,
                'issued_at_not_future':
                    claims['iat'] is int && (claims['iat'] as int) <= now,
                'not_expired':
                    claims['exp'] is int && (claims['exp'] as int) > now,
              });
              await controller.loginWithGoogle(identity);
              result['exchange_accepted'] = controller.signedIn;
              result['authorized_laboratory_count'] =
                  controller.laboratories.length;
            } on ApiException catch (error) {
              result['http_status'] = error.statusCode;
              result['api_code'] = error.code;
            } catch (_) {
              result['diagnostic_failure'] = true;
            } finally {
              if (!received.isCompleted) received.complete(result);
            }
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('continue-with-google')));
    final result = await tester.runAsync(
      () => received.future.timeout(const Duration(minutes: 3)),
    );
    binding.reportData = result;
    await tester.pumpAndSettle();
    expect(result?['audience_matches_web'], isTrue);
    expect(result?['exchange_accepted'], isTrue);
    expect(controller.signedIn, isTrue);
    expect(controller.laboratories, isNotEmpty);
  }, skip: !const bool.fromEnvironment('RUN_HU06_PUBLISHED_ACCEPTANCE'));
}
