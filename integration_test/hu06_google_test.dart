import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:labflow_mobile/screens/login_screen.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/services/google_identity.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('HU-06.01 Google obtiene identidad desde el APK instalado', (
    tester,
  ) async {
    final clientId = const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
    expect(
      GoogleIdentityService.validClientId(clientId),
      isTrue,
      reason: 'Configura el Client ID web público antes de instalar el APK.',
    );
    final controller = AppController();
    addTearDown(controller.dispose);
    final received = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          controller: controller,
          onGoogleIdentity: (identity) async {
            // Check only the requested audience, without logging or saving the JWT.
            // Cryptographic verification and LIDIA permissions belong to HU-06.02.
            bool matchingAudience;
            try {
              final parts = identity.idToken.split('.');
              final payload =
                  jsonDecode(
                        utf8.decode(
                          base64Url.decode(base64Url.normalize(parts[1])),
                        ),
                      )
                      as Map;
              matchingAudience =
                  parts.length == 3 && payload['aud'] == clientId;
            } catch (_) {
              matchingAudience = false;
            }
            if (!received.isCompleted) {
              if (matchingAudience) {
                received.complete();
              } else {
                received.completeError(
                  StateError('Google no devolvió la audiencia esperada.'),
                );
              }
            }
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('continue-with-google')));
    await tester.runAsync(
      () => received.future.timeout(const Duration(minutes: 3)),
    );
    await tester.pumpAndSettle();
    expect(controller.signedIn, isFalse);
    binding.reportData = {
      'task': 'HU-06.01',
      'google_identity_received': true,
      'server_audience_matches': true,
      'lidia_session_created': false,
      'secrets_recorded': false,
    };
  }, skip: !const bool.fromEnvironment('RUN_GOOGLE_ANDROID_ACCEPTANCE'));
}
