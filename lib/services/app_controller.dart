import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/models.dart';
import '../core/access_profile.dart';
import 'api_client.dart';
import 'lab_api.dart';
import 'secure_store.dart';
import 'google_identity.dart';
import 'order_push_registration.dart';

class AppController extends ChangeNotifier {
  AppController({
    SecureStore? secureStore,
    ApiClient? client,
    DateTime Function()? now,
    OrderPushRegistration? orderPush,
  }) : store = secureStore ?? SecureStore(),
       _now = now ?? DateTime.now,
       _orderPush = orderPush {
    apiClient = client ?? ApiClient(store);
    apiClient.onUnauthorized = () =>
        _endSession('Tu sesión ya no es válida. Inicia sesión de nuevo.');
    apiClient.beforeAuthorizedRequest = checkExpiration;
    labApi = LabApi(apiClient);
  }

  final SecureStore store;
  final DateTime Function() _now;
  late final ApiClient apiClient;
  bool get ownerAdministration => apiClient.profile == AccessProfile.owner;
  late final LabApi labApi;
  UserProfile? user;
  List<Laboratory> laboratories = [];
  String? activeTenantId;
  String? initializationError;
  String? sessionMessage;
  bool initializing = true;
  bool clearingSession = false;
  bool cleanupRequired = false;
  bool selectingLaboratory = false;
  bool checkingSession = false;
  int navigationVersion = 0;
  int _version = 0;
  bool _disposed = false;
  _SessionContext? _context;
  Timer? _expiryTimer;
  Future<void>? _ending;
  Future<void>? _resuming;
  Future<void> _storageQueue = Future.value();
  final OrderPushRegistration? _orderPush;

  bool get signedIn => user != null;
  bool get authenticated =>
      signedIn &&
      user?.role == (ownerAdministration ? 'DUENO' : 'QUIMICO') &&
      activeTenantId != null &&
      !selectingLaboratory;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _checkVersion(int version) {
    if (_disposed || version != _version) {
      throw ApiException(
        'La sesión cambió. Vuelve a iniciar sesión.',
        code: 'CONTEXTO_CAMBIADO',
        statusCode: 409,
      );
    }
  }

  void _available() {
    if (cleanupRequired) {
      throw ApiException(
        SecureStore.errorMessage,
        code: 'ALMACENAMIENTO_SEGURO',
      );
    }
    if (_disposed ||
        _ending != null ||
        selectingLaboratory ||
        checkingSession) {
      throw ApiException(
        'Espera a que termine la operación actual.',
        code: 'CONTEXTO_CAMBIADO',
        statusCode: 409,
      );
    }
  }

  Future<T> _storage<T>(Future<T> Function() operation) {
    final next = _storageQueue.then((_) async {
      try {
        return await operation();
      } on ApiException {
        rethrow;
      } catch (_) {
        throw ApiException(
          SecureStore.errorMessage,
          code: 'ALMACENAMIENTO_SEGURO',
        );
      }
    });
    _storageQueue = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return next;
  }

  Future<void> initialize() async {
    _available();
    final version = ++_version;
    initializationError = null;
    initializing = true;
    _clearContext();
    String? restoredToken;
    try {
      final token = await _storage(store.readToken);
      restoredToken = token;
      _checkVersion(version);
      if (token != null) {
        final data = _data(await apiClient.get('/auth/me', token: token));
        _checkVersion(version);
        final next = _parse(data, token: token);
        if (!next.expiresAt.isAfter(_now())) {
          await _endSession('Tu sesión venció. Vuelve a iniciar sesión.');
        } else {
          _activate(next);
        }
      }
    } on ApiException catch (error) {
      if (version != _version) return;
      if ({401, 403}.contains(error.statusCode)) {
        await _endSession(
          error.statusCode == 403
              ? mobileRoleMessage
              : 'Tu sesión ya no es válida. Inicia sesión de nuevo.',
          revokeToken: restoredToken,
        );
      } else {
        initializationError = error.message;
      }
    } catch (_) {
      if (version == _version) {
        initializationError =
            'No se pudo recuperar la sesión. Intenta de nuevo.';
      }
    } finally {
      if (version == _version) {
        initializing = false;
        _notify();
      }
    }
  }

  Future<void> login({required String email, required String password}) =>
      _login('/auth/login', {
        'correo': email.trim().toLowerCase(),
        'password': password,
      });

  Future<void> loginWithGoogle(GoogleIdToken identity) {
    if (identity.idToken.isEmpty || identity.idToken.length > 16384) {
      throw ApiException(
        'Google no pudo confirmar tu identidad. Intenta de nuevo.',
        code: 'VALIDACION',
        statusCode: 422,
      );
    }
    return _login('/auth/google', {'id_token': identity.idToken});
  }

  Future<void> _login(String path, Map<String, dynamic> credentials) async {
    _available();
    final version = ++_version;
    final device = await _storage(store.deviceId);
    _checkVersion(version);
    final data = _data(
      await apiClient.post(
        path,
        data: {...credentials, 'dispositivo': 'Flutter Android $device'},
      ),
    );
    final token = data['token'];
    late final _SessionContext next;
    try {
      _checkVersion(version);
      next = _parse(data);
      if (!next.expiresAt.isAfter(_now())) throw _expired();
      await _save(next, version);
      _checkVersion(version);
      if (!next.expiresAt.isAfter(_now())) {
        await _endSession('Tu sesión venció. Vuelve a iniciar sesión.');
        throw _expired();
      }
      sessionMessage = null;
      clearOrderNotifications();
      _activate(next);
    } catch (_) {
      if (token is String) await apiClient.revoke(token);
      rethrow;
    }
    if (!ownerAdministration &&
        next.tenantId == null &&
        next.laboratories.length == 1) {
      await selectLaboratory(next.laboratories.single.id);
    } else {
      _notify();
    }
  }

  static const recoveryMessage =
      'Si la cuenta puede recuperar su acceso, recibirá un correo con los pasos a seguir. Si usas exclusivamente Google, inicia sesión con Google; este formulario no cambia tu contraseña de Google ni crea una contraseña local.';

  static bool validRecoveryEmail(String value) =>
      value.trim().length <= 254 &&
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());

  Future<void> requestPasswordRecovery(String email) async {
    _available();
    if (!validRecoveryEmail(email)) {
      throw ApiException(
        'Escribe un correo válido.',
        code: 'VALIDACION',
        statusCode: 422,
      );
    }
    final response = await apiClient.post(
      '/auth/forgot-password',
      data: {'correo': email.trim().toLowerCase()},
      expectedStatus: 202,
    );
    final data = response['data'];
    if (data is! Map ||
        data['mensaje'] is! String ||
        (data['mensaje'] as String).trim().isEmpty) {
      throw ApiException(
        'El servidor devolvió una respuesta inválida.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<void> _save(_SessionContext next, int version) async {
    try {
      await _storage(() async {
        _checkVersion(version);
        await store.writeToken(next.token);
      });
    } on ApiException catch (error) {
      if (error.code == 'ALMACENAMIENTO_SEGURO' && version == _version) {
        await _endSession(SecureStore.errorMessage);
      }
      rethrow;
    }
  }

  Future<void> selectLaboratory(String id) async {
    _available();
    if (_context != null && !_context!.expiresAt.isAfter(_now())) {
      await checkExpiration();
    }
    _available();
    final current = _context;
    if (current == null) throw _expired();
    if (!current.laboratories.any((lab) => lab.id == id)) {
      throw ApiException(
        'No tienes acceso a ese laboratorio.',
        statusCode: 403,
        code: 'SIN_PERMISO',
      );
    }
    if (current.tenantId == id) {
      activeTenantId = id;
      _activate(current);
      navigationVersion++;
      _notify();
      return;
    }
    final version = ++_version;
    selectingLaboratory = true;
    clearOrderNotifications();
    sessionMessage = null;
    apiClient.suspendSession();
    _notify();
    String? issuedToken;
    try {
      final data = _data(
        await apiClient.post(
          '/auth/tenant',
          data: {'tenant_id': id},
          token: current.token,
        ),
      );
      issuedToken = data['token'] as String?;
      _checkVersion(version);
      final next = _parse(data);
      if (next.user.id != current.user.id ||
          next.tenantId != id ||
          !next.expiresAt.isAfter(_now())) {
        throw ApiException(
          'No se pudo confirmar el laboratorio seleccionado.',
          code: 'RESPUESTA_INVALIDA',
        );
      }
      await _save(next, version);
      _checkVersion(version);
      if (!next.expiresAt.isAfter(_now())) throw _expired();
      selectingLaboratory = false;
      _activate(next);
      _notify();
    } catch (error) {
      if (issuedToken != null) await apiClient.revoke(issuedToken);
      if (version != _version) rethrow;
      if (issuedToken == null &&
          error is ApiException &&
          {403, 409, 422, 429}.contains(error.statusCode) &&
          current.expiresAt.isAfter(_now())) {
        selectingLaboratory = false;
        apiClient.resumeSession(tenantId: current.tenantId);
        sessionMessage = error.message;
        _notify();
        _syncOrderPush();
      } else {
        await _endSession(
          error is ApiException && error.code == 'ALMACENAMIENTO_SEGURO'
              ? error.message
              : 'No se pudo confirmar el cambio de laboratorio. Inicia sesión de nuevo.',
          revokeToken: current.token,
        );
      }
      rethrow;
    }
  }

  void chooseLaboratory() {
    if (clearingSession || selectingLaboratory) return;
    clearOrderNotifications();
    activeTenantId = null;
    navigationVersion++;
    // Las solicitudes iniciadas en el espacio anterior dejan de ser válidas.
    apiClient.resumeSession(tenantId: _context?.tenantId);
    _notify();
  }

  void _activate(_SessionContext next) {
    _context = next;
    user = next.user;
    laboratories = next.laboratories;
    activeTenantId = next.tenantId;
    initializationError = null;
    initializing = false;
    navigationVersion++;
    apiClient.resumeSession(tenantId: next.tenantId);
    _armExpiry();
    _syncOrderPush();
  }

  void _syncOrderPush() {
    if (ownerAdministration || !authenticated || checkingSession) return;
    final version = _version;
    unawaited(
      _orderPush?.sync(
        apiClient,
        () => !_disposed && version == _version && authenticated,
      ),
    );
  }

  void clearOrderNotifications() {
    if (!ownerAdministration) unawaited(_orderPush?.clear());
  }

  void _clearContext() {
    _expiryTimer?.cancel();
    _context = null;
    user = null;
    activeTenantId = null;
    laboratories = [];
  }

  void _armExpiry() {
    _expiryTimer?.cancel();
    final remaining = _context?.expiresAt.difference(_now());
    if (remaining == null) return;
    final delay = remaining.isNegative
        ? Duration.zero
        : remaining > const Duration(days: 1)
        ? const Duration(days: 1)
        : remaining;
    _expiryTimer = Timer(delay, () async {
      await checkExpiration();
      if (!_disposed && _context != null) _armExpiry();
    });
  }

  Future<void> checkExpiration() async {
    if (_context != null && !_context!.expiresAt.isAfter(_now())) {
      await _endSession(
        'Tu sesión venció. Vuelve a iniciar sesión.',
        keepOrderPush: true,
      );
    }
  }

  Future<void> revalidateSessionOnResume() {
    if (_resuming != null) return _resuming!;
    if (_context == null ||
        initializing ||
        clearingSession ||
        selectingLaboratory) {
      return checkExpiration();
    }
    final pending = _revalidateSession();
    _resuming = pending.whenComplete(() => _resuming = null);
    return _resuming!;
  }

  Future<void> _revalidateSession() async {
    await checkExpiration();
    final current = _context;
    if (current == null || _disposed) return;
    final version = _version;
    checkingSession = true;
    apiClient.suspendSession();
    _notify();
    try {
      final data = _data(await apiClient.get('/auth/me', token: current.token));
      _checkVersion(version);
      final next = _parse(data, token: current.token);
      if (!next.expiresAt.isAfter(_now()) || next.user.id != current.user.id) {
        await _endSession('Tu sesión ya no es válida. Inicia sesión de nuevo.');
        return;
      }
      final changed =
          next.tenantId != current.tenantId ||
          !listEquals(
            next.laboratories.map((l) => '${l.id}:${l.role}').toList(),
            current.laboratories.map((l) => '${l.id}:${l.role}').toList(),
          );
      if (changed) {
        _activate(next);
      } else {
        // Preserve the current route and unsaved form when its identity/role is unchanged.
        _context = next;
        user = next.user;
        laboratories = next.laboratories;
        apiClient.resumeSession(tenantId: next.tenantId);
        _armExpiry();
      }
    } on ApiException catch (error) {
      if (version != _version) return;
      if ({401, 403}.contains(error.statusCode)) {
        await _endSession(
          error.statusCode == 403
              ? mobileRoleMessage
              : 'Tu sesión ya no es válida. Inicia sesión de nuevo.',
          revokeToken: current.token,
        );
      } else {
        // Keep only the encrypted credential for an explicit retry; hide clinical routes.
        _clearContext();
        navigationVersion++;
        initializationError = error.message;
      }
    } finally {
      checkingSession = false;
      _notify();
      _syncOrderPush();
    }
  }

  ApiException _expired() => ApiException(
    'Tu sesión venció. Vuelve a iniciar sesión.',
    statusCode: 401,
    code: 'NO_AUTENTICADO',
  );

  Future<void> logout() =>
      _endSession('Sesión cerrada.', revokeToken: _context?.token);
  Future<void> retrySessionCleanup() =>
      _endSession(sessionMessage ?? 'Inicia sesión de nuevo.');

  Future<void> _endSession(
    String message, {
    String? revokeToken,
    bool keepOrderPush = false,
  }) {
    if (_ending != null) return _ending!;
    final done = Completer<void>();
    _ending = done.future;
    if (!keepOrderPush) clearOrderNotifications();
    _version++;
    navigationVersion++;
    apiClient.suspendSession();
    _clearContext();
    initializing = false;
    selectingLaboratory = false;
    checkingSession = false;
    initializationError = null;
    clearingSession = true;
    sessionMessage = message;
    _notify();
    unawaited(_finishEnd(done, message, revokeToken));
    return done.future;
  }

  Future<void> _finishEnd(
    Completer<void> done,
    String message,
    String? token,
  ) async {
    final remote = token == null ? Future.value(true) : apiClient.revoke(token);
    var failed = false;
    try {
      await _storage(store.clearToken);
    } on ApiException {
      failed = true;
    }
    final confirmed = await remote;
    sessionMessage = confirmed
        ? message
        : 'Sesión cerrada en este dispositivo. No se pudo confirmar el cierre en el servidor.';
    cleanupRequired = failed;
    clearingSession = false;
    _ending = null;
    _notify();
    done.complete();
  }

  Map<String, dynamic> _data(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw ApiException(
        'El servidor devolvió una respuesta inválida.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
    return data;
  }

  static const mobileRoleMessage =
      'La app móvil requiere el perfil Químico en un laboratorio habilitado. Solicita al responsable que revise tu acceso.';

  static ApiException _roleDenied() => ApiException(
    mobileRoleMessage,
    statusCode: 403,
    code: 'PERFIL_MOVIL_NO_PERMITIDO',
  );

  _SessionContext _parse(Map<String, dynamic> data, {String? token}) {
    try {
      if (ownerAdministration
          ? data['perfil'] != 'dueno'
          : data['perfil'] == 'dueno') {
        throw const FormatException();
      }
      token ??= data['token'] as String?;
      final rawAccount = data['cuenta'];
      final rawLabs = data['laboratorios'];
      final rawExpiry = data['expira_at'];
      final tenant = data['tenant_activo_id'];
      if (token == null ||
          token.isEmpty ||
          RegExp(r'\s').hasMatch(token) ||
          (data.containsKey('token') && data['tipo_token'] != 'Bearer') ||
          rawAccount is! Map ||
          rawLabs is! List ||
          rawExpiry is! String ||
          !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(rawExpiry) ||
          !data.containsKey('tenant_activo_id') ||
          (tenant != null && (tenant is! String || tenant.isEmpty))) {
        throw const FormatException();
      }
      final expiration = DateTime.parse(rawExpiry);
      for (final key in ['id', 'nombre', 'correo']) {
        if (rawAccount[key] is! String ||
            (rawAccount[key] as String).trim().isEmpty) {
          throw const FormatException();
        }
      }
      final labs = rawLabs.map((value) {
        if (value is! Map ||
            value['id'] is! String ||
            (value['id'] as String).isEmpty ||
            value['nombre'] is! String ||
            (value['nombre'] as String).trim().isEmpty ||
            !{'DUENO', 'QUIMICO', 'RECEPCION'}.contains(value['rol']) ||
            (ownerAdministration && value['rol'] != 'DUENO')) {
          throw const FormatException();
        }
        return Laboratory.fromJson(Map<String, dynamic>.from(value));
      }).toList();
      if (labs.isEmpty ||
          labs.map((lab) => lab.id).toSet().length != labs.length) {
        throw const FormatException();
      }
      Laboratory? active;
      for (final lab in labs) {
        if (lab.id == tenant) active = lab;
      }
      if (tenant != null && active == null) throw const FormatException();
      // Each profile keeps its own role and routes; ownership grants no clinical access.
      final allowedRole = ownerAdministration ? 'DUENO' : 'QUIMICO';
      final mobileLabs = labs.where((lab) => lab.role == allowedRole).toList();
      if (mobileLabs.isEmpty ||
          (active != null && active.role != allowedRole)) {
        throw _roleDenied();
      }
      return _SessionContext(
        token,
        expiration.toUtc(),
        tenant as String?,
        UserProfile(
          id: rawAccount['id'] as String,
          name: rawAccount['nombre'] as String,
          email: rawAccount['correo'] as String,
          role: active?.role ?? '',
          laboratory: active?.name ?? '',
          hasDigitalSignature: false,
        ),
        List.unmodifiable(mobileLabs),
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        'El servidor no devolvió una sesión válida. Intenta más tarde.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _version++;
    _expiryTimer?.cancel();
    apiClient.close();
    super.dispose();
  }
}

class _SessionContext {
  const _SessionContext(
    this.token,
    this.expiresAt,
    this.tenantId,
    this.user,
    this.laboratories,
  );
  final String token;
  final DateTime expiresAt;
  final String? tenantId;
  final UserProfile user;
  final List<Laboratory> laboratories;
}
