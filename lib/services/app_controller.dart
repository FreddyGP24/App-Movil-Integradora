import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'api_client.dart';
import 'lab_api.dart';
import 'secure_store.dart';

class AppController extends ChangeNotifier {
  AppController() {
    apiClient = ApiClient(store);
    labApi = LabApi(apiClient);
  }

  final SecureStore store = SecureStore();
  late final ApiClient apiClient;
  late final LabApi labApi;
  UserProfile? user;
  bool initializing = true;

  bool get authenticated => user != null;

  Future<void> initialize() async {
    final token = await store.readToken();
    if (token != null) {
      try {
        final json = await apiClient.get('/auth/me');
        user = UserProfile.fromJson(Map<String, dynamic>.from(json['user'] as Map));
      } catch (_) {
        await store.clearToken();
      }
    }
    initializing = false;
    notifyListeners();
  }

  Future<void> login({required String laboratory, required String email, required String password}) async {
    final json = await apiClient.post('/auth/login', data: {
      'laboratory': laboratory.trim().toLowerCase(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'device_id': await store.deviceId(),
      'device_name': 'Flutter Android',
    });
    await store.writeToken(json['token'] as String);
    user = UserProfile.fromJson(Map<String, dynamic>.from(json['user'] as Map));
    notifyListeners();
  }

  Future<void> logout() async {
    try { await apiClient.post('/auth/logout'); } catch (_) { /* El token local se elimina aunque el servidor no responda. */ }
    await store.clearToken();
    user = null;
    notifyListeners();
  }
}
