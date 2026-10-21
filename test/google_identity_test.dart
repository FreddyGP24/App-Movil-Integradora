import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:labflow_mobile/screens/login_screen.dart';
import 'package:labflow_mobile/services/google_identity.dart';

import 'hu05_test.dart' show Harness;

const clientId = '123456-fixture.apps.googleusercontent.com';

class Sdk implements GoogleIdentitySdk {
  int authentications = 0;
  int cleanups = 0;
  String? initializedFor;
  String? token = 'fictitious-id-token';
  Object? error;
  Completer<String?>? pending;
  bool available = true;
  bool cleanupFails = false;

  @override
  Future<void> initialize(String serverClientId) async {
    initializedFor = serverClientId;
  }

  @override
  bool get supportsAuthentication => available;

  @override
  Future<String?> authenticate() async {
    authentications++;
    if (error != null) throw error!;
    return pending == null ? token : await pending!.future;
  }

  @override
  Future<void> signOut() async {
    cleanups++;
    if (cleanupFails) throw StateError('private-cleanup-detail');
  }
}

GoogleIdentityService provider(Sdk sdk, {String id = clientId}) =>
    GoogleIdentityService(serverClientId: id, sdk: sdk, isAndroid: true);

void main() {
  test(
    'HU-06.01 requires a public server client ID before starting Google',
    () async {
      for (final value in [
        '',
        'secret',
        'https://example.test',
        '  $clientId',
        '$clientId\n',
      ]) {
        final sdk = Sdk();
        await expectLater(
          provider(sdk, id: value).authenticate(),
          throwsA(isA<GoogleAccessException>()),
        );
        expect(sdk.authentications, 0);
        expect(sdk.initializedFor, isNull);
      }
    },
  );

  test(
    'HU-06.01 obtains only an ID token for the configured audience and clears SDK state',
    () async {
      final sdk = Sdk();
      final identity = await provider(sdk).authenticate();
      expect(sdk.initializedFor, clientId);
      expect(identity!.idToken, 'fictitious-id-token');
      expect(identity.toString(), isNot(contains(identity.idToken)));
      expect(sdk.cleanups, 1);
    },
  );

  test('HU-06.01 cancellation returns no identity and permits retry', () async {
    final sdk = Sdk()
      ..error = const GoogleSignInException(
        code: GoogleSignInExceptionCode.canceled,
        description: 'private-sdk-detail',
      );
    final service = provider(sdk);
    expect(await service.authenticate(), isNull);
    expect(sdk.cleanups, 1);
    sdk.error = null;
    expect(await service.authenticate(), isA<GoogleIdToken>());
  });

  test('HU-06.01 provider failures never expose native diagnostics', () async {
    for (final error in [
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.clientConfigurationError,
        description: 'private-sdk-detail',
      ),
      StateError('private-sdk-detail'),
    ]) {
      final sdk = Sdk()..error = error;
      await expectLater(
        provider(sdk).authenticate(),
        throwsA(
          isA<GoogleAccessException>().having(
            (e) => e.toString(),
            'safe error',
            isNot(contains('private-sdk-detail')),
          ),
        ),
      );
      expect(sdk.cleanups, 1);
    }
  });

  test(
    'HU-06.01 empty identity and unsupported devices cannot authenticate',
    () async {
      final sdk = Sdk()..token = null;
      await expectLater(
        provider(sdk).authenticate(),
        throwsA(isA<GoogleAccessException>()),
      );
      sdk.available = false;
      await expectLater(
        provider(sdk).authenticate(),
        throwsA(isA<GoogleAccessException>()),
      );
      expect(sdk.authentications, 1);
      await expectLater(
        GoogleIdentityService(
          serverClientId: clientId,
          sdk: sdk,
          isAndroid: false,
        ).authenticate(),
        throwsA(isA<GoogleAccessException>()),
      );
      expect(sdk.authentications, 1);
    },
  );

  test('HU-06.01 concurrent calls cannot open a second Google flow', () async {
    final sdk = Sdk()..pending = Completer<String?>();
    final service = provider(sdk);
    final first = service.authenticate();
    await Future<void>.delayed(Duration.zero);
    await expectLater(
      service.authenticate(),
      throwsA(isA<GoogleAccessException>()),
    );
    expect(sdk.authentications, 1);
    sdk.pending!.complete('fictitious-id-token');
    await first;
  });

  test(
    'HU-06.01 SDK cleanup failure does not expose details or prevent retry',
    () async {
      final sdk = Sdk()..cleanupFails = true;
      final service = provider(sdk);
      expect(await service.authenticate(), isA<GoogleIdToken>());
      expect(await service.authenticate(), isA<GoogleIdToken>());
      expect(sdk.cleanups, 2);
    },
  );

  Future<Harness> showLogin(
    WidgetTester tester,
    Sdk sdk, {
    Future<void> Function(GoogleIdToken)? onIdentity,
  }) async {
    final harness = Harness();
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          controller: harness.controller,
          googleIdentityProvider: provider(sdk),
          onGoogleIdentity: onIdentity,
        ),
      ),
    );
    return harness;
  }

  testWidgets(
    'HU-06.01 Google button works without password and cannot create a LIDIA session',
    (tester) async {
      final sdk = Sdk();
      final harness = await showLogin(tester, sdk);
      await tester.tap(find.text('Continuar con Google'));
      await tester.pumpAndSettle();
      expect(sdk.authentications, 1);
      expect(
        find.textContaining('Aún no has iniciado sesión en LIDIA'),
        findsOneWidget,
      );
      expect(harness.controller.signedIn, isFalse);
      expect(harness.store.token, isNull);
      expect(harness.server.requests, isEmpty);
      expect(find.text('Escribe tu contraseña.'), findsNothing);
    },
  );

  testWidgets(
    'HU-06.01 waiting disables both login methods and cancellation restores the form',
    (tester) async {
      final sdk = Sdk()..pending = Completer<String?>();
      var identities = 0;
      final harness = await showLogin(
        tester,
        sdk,
        onIdentity: (_) async => identities++,
      );
      final button = find.byKey(const Key('continue-with-google'));
      await tester.tap(button);
      await tester.pump();
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      sdk.pending!.completeError(
        const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Acceso con Google cancelado'),
        findsOneWidget,
      );
      expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
      expect(identities, 0);
      expect(harness.store.token, isNull);
    },
  );

  testWidgets(
    'HU-06.01 delivers identity to its next step once and does not display it',
    (tester) async {
      final sdk = Sdk();
      var identities = 0;
      final harness = await showLogin(
        tester,
        sdk,
        onIdentity: (identity) async {
          expect(identity.idToken, sdk.token);
          identities++;
        },
      );
      await tester.tap(find.text('Continuar con Google'));
      await tester.pumpAndSettle();
      expect(identities, 1);
      expect(find.textContaining('fictitious-id-token'), findsNothing);
      expect(harness.store.token, isNull);
    },
  );

  testWidgets('HU-06.01 leaving the screen discards a late Google identity', (
    tester,
  ) async {
    final sdk = Sdk()..pending = Completer<String?>();
    var identities = 0;
    await showLogin(tester, sdk, onIdentity: (_) async => identities++);
    await tester.tap(find.text('Continuar con Google'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: Text('Otra pantalla')));
    sdk.pending!.complete('fictitious-id-token');
    await tester.pumpAndSettle();
    expect(identities, 0);
    expect(tester.takeException(), isNull);
  });
}
