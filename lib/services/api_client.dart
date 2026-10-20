import 'dart:typed_data';

import 'package:dio/dio.dart';
import '../core/app_config.dart';
import 'secure_store.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code, this.errors = const {}});
  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, List<String>> errors;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this._store, {Dio? dio}) {
    _dio = dio ?? Dio(BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 35),
      receiveTimeout: const Duration(seconds: 40),
      headers: const {'Accept': 'application/json', 'Content-Type': 'application/json'},
    ));
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _store.readToken();
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      },
      onError: (error, handler) async {
        if (error.response?.statusCode == 401 && !error.requestOptions.path.endsWith('/auth/login')) {
          final current = await _store.readToken();
          if (current != null && error.requestOptions.headers['Authorization'] == 'Bearer $current') {
            await onUnauthorized?.call();
          }
        }
        handler.next(error);
      },
    ));
  }

  final SecureStore _store;
  late final Dio _dio;
  Future<void> Function()? onUnauthorized;

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(path, queryParameters: query);
      return response.data ?? <String, dynamic>{};
    } on DioException catch (error) { throw _convert(error); }
  }

  Future<Map<String, dynamic>> post(String path, {Map<String, dynamic>? data}) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: data ?? <String, dynamic>{});
      return response.data ?? <String, dynamic>{};
    } on DioException catch (error) { throw _convert(error); }
  }

  Future<Uint8List> bytes(String path) async {
    try {
      final response = await _dio.get<List<int>>(path, options: Options(responseType: ResponseType.bytes));
      return Uint8List.fromList(response.data ?? const <int>[]);
    } on DioException catch (error) { throw _convert(error); }
  }

  ApiException _convert(DioException error) {
    final response = error.response;
    final body = response?.data;
    var message = 'No fue posible comunicarse con el servidor.';
    final errors = <String, List<String>>{};
    String? code;
    if (body is Map) {
      final detail = body['error'] is Map ? body['error'] as Map : body;
      code = detail['codigo']?.toString();
      message = detail['mensaje']?.toString() ?? detail['message']?.toString() ?? message;
      if (code == 'NO_AUTENTICADO') message = 'La sesión o las credenciales no son válidas. Inicia sesión de nuevo.';
      final rawErrors = detail['campos'] ?? detail['errors'];
      if (rawErrors is Map) {
        for (final entry in rawErrors.entries) {
          final value = entry.value;
          errors[entry.key.toString()] = value is List ? value.map((item) => item.toString()).toList() : [value.toString()];
        }
      }
    }
    return ApiException(message, statusCode: response?.statusCode, code: code, errors: errors);
  }
}
