import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'api_client.dart';
import 'lab_api.dart';
import 'secure_store.dart';

class AppController extends ChangeNotifier {
  AppController({SecureStore? secureStore, ApiClient? client})
      : store = secureStore ?? SecureStore() {
    apiClient = client ?? ApiClient(store);
    apiClient.onUnauthorized = _forgetSession;
    labApi = LabApi(apiClient);
  }

  final SecureStore store;
  late final ApiClient apiClient;
  late final LabApi labApi;
  UserProfile? user;
  List<Laboratory> laboratories = [];
  String? activeTenantId;
  String? initializationError;
  bool initializing = true;

  bool get signedIn => user != null;
  bool get authenticated => signedIn && activeTenantId != null;

  Future<void> initialize() async {
    initializationError = null;
    initializing = true;
    if (await store.readToken() != null) {
      try {
        _readContext(_data(await apiClient.get('/auth/me')));
      } on ApiException catch (error) {
        if (error.statusCode == 401 || error.statusCode == 403) {
          await _forgetSession();
        } else {
          initializationError = error.message;
        }
      }
    }
    initializing = false;
    notifyListeners();
  }

  Future<void> login({required String email, required String password}) async {
    await _acceptSession(_data(await apiClient.post('/auth/login', data: {
      'correo': email.trim().toLowerCase(),
      'password': password,
      'dispositivo': 'Flutter Android ${await store.deviceId()}',
    })));
  }

  Future<void> selectLaboratory(String id) async {
    await _acceptSession(_data(await apiClient.post('/auth/tenant', data: {'tenant_id': id})));
  }

  void chooseLaboratory() {
    activeTenantId = null;
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await apiClient.post('/auth/logout');
    } on ApiException catch (error) {
      if (error.statusCode != 401) rethrow;
    }
    await _forgetSession();
  }

  Future<void> _acceptSession(Map<String, dynamic> data) async {
    final token = data['token'];
    if (token is! String || token.isEmpty) {
      throw ApiException('El servidor no devolvió una sesión válida.');
    }
    await store.writeToken(token);
    _readContext(data);
    notifyListeners();
  }

  void _readContext(Map<String, dynamic> data) {
    laboratories = (data['laboratorios'] as List<dynamic>)
        .map((value) => Laboratory.fromJson(Map<String, dynamic>.from(value as Map)))
        .toList();
    activeTenantId = data['tenant_activo_id'] as String?;
    Laboratory? active;
    for (final lab in laboratories) {
      if (lab.id == activeTenantId) active = lab;
    }
    if (active == null) activeTenantId = null;
    final account = Map<String, dynamic>.from(data['cuenta'] as Map);
    user = UserProfile(
      id: account['id'] as String,
      name: account['nombre'] as String,
      email: account['correo'] as String,
      role: active?.role ?? '',
      laboratory: active?.name ?? '',
      hasDigitalSignature: false,
    );
  }

  Future<void> _forgetSession() async {
    await store.clearToken();
    user = null;
    activeTenantId = null;
    laboratories = [];
    notifyListeners();
  }

  Map<String, dynamic> _data(Map<String, dynamic> response) =>
      Map<String, dynamic>.from(response['data'] as Map);
}
