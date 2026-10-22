import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Identity for the server exchange. Never persist this as a LIDIA session.
class GoogleIdToken {
  const GoogleIdToken(this.idToken);
  final String idToken;

  @override
  String toString() => 'GoogleIdToken(<redacted>)';
}

class GoogleAccessException implements Exception {
  const GoogleAccessException(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class GoogleIdentityProvider {
  Future<GoogleIdToken?> authenticate();
}

/// Small SDK boundary, also used by tests without a Google account.
abstract interface class GoogleIdentitySdk {
  Future<void> initialize(String serverClientId);
  bool get supportsAuthentication;
  Future<String?> authenticate();
  Future<void> signOut();
}

class _GoogleIdentitySdk implements GoogleIdentitySdk {
  static final shared = _GoogleIdentitySdk();
  final _google = GoogleSignIn.instance;
  Future<void>? _initialization;

  @override
  Future<void> initialize(String serverClientId) =>
      _initialization ??= _google.initialize(serverClientId: serverClientId);

  @override
  bool get supportsAuthentication => _google.supportsAuthenticate();

  @override
  Future<String?> authenticate() async =>
      (await _google.authenticate()).authentication.idToken;

  @override
  Future<void> signOut() => _google.signOut();
}

class GoogleIdentityService implements GoogleIdentityProvider {
  GoogleIdentityService({
    this.serverClientId = const String.fromEnvironment(
      'GOOGLE_SERVER_CLIENT_ID',
    ),
    GoogleIdentitySdk? sdk,
    bool? isAndroid,
  }) : _sdk = sdk ?? _GoogleIdentitySdk.shared,
       _isAndroid =
           isAndroid ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  final String serverClientId;
  final GoogleIdentitySdk _sdk;
  final bool _isAndroid;
  bool _busy = false;

  static bool validClientId(String value) =>
      value == value.trim() &&
      RegExp(
        r'^\d+-[a-zA-Z0-9_-]+\.apps\.googleusercontent\.com$',
      ).hasMatch(value);

  @override
  Future<GoogleIdToken?> authenticate() async {
    if (!_isAndroid) {
      throw const GoogleAccessException(
        'El acceso con Google está disponible en Android.',
      );
    }
    if (!validClientId(serverClientId)) {
      throw const GoogleAccessException(
        'Google no está configurado para esta aplicación. Puedes entrar con correo y contraseña.',
      );
    }
    if (_busy) {
      throw const GoogleAccessException(
        'Espera a que termine el acceso con Google.',
      );
    }
    _busy = true;
    var started = false;
    try {
      await _sdk.initialize(serverClientId);
      if (!_sdk.supportsAuthentication) {
        throw const GoogleAccessException(
          'Google no está disponible en este dispositivo. Puedes entrar con correo y contraseña.',
        );
      }
      started = true;
      final idToken = await _sdk.authenticate();
      if (idToken == null || idToken.isEmpty) {
        throw const GoogleAccessException(
          'Google no pudo confirmar tu identidad. Intenta de nuevo.',
        );
      }
      return GoogleIdToken(idToken);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      throw const GoogleAccessException(
        'No se pudo acceder a Google. Comprueba tu conexión e intenta de nuevo, o entra con correo y contraseña.',
      );
    } on GoogleAccessException {
      rethrow;
    } catch (_) {
      throw const GoogleAccessException(
        'No se pudo acceder a Google. Intenta de nuevo o entra con correo y contraseña.',
      );
    } finally {
      if (started) {
        try {
          await _sdk.signOut();
        } catch (_) {
          // A provider cleanup failure cannot expose its diagnostics or token.
        }
      }
      _busy = false;
    }
  }
}
