import 'dart:typed_data';

import 'package:dio/dio.dart';
import '../core/app_config.dart';
import 'secure_store.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.errors = const {}});
  final String message;
  final int? statusCode;
  final Map<String, List<String>> errors;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this._store) {
    _dio = Dio(BaseOptions(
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
    ));
  }

  final SecureStore _store;
  late final Dio _dio;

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
    if (body is Map) {
      message = body['message']?.toString() ?? message;
      final rawErrors = body['errors'];
      if (rawErrors is Map) {
        for (final entry in rawErrors.entries) {
          final value = entry.value;
          errors[entry.key.toString()] = value is List ? value.map((item) => item.toString()).toList() : [value.toString()];
        }
      }
    }
    return ApiException(message, statusCode: response?.statusCode, errors: errors);
  }
}
