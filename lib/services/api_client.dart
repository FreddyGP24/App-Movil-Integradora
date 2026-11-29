import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../core/app_config.dart';
import '../core/access_profile.dart';
import 'secure_store.dart';

class ApiException implements Exception {
  ApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.errors = const {},
  });
  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, List<String>> errors;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this._store, {Dio? dio, this.profile = AccessProfile.clinical}) {
    _dio =
        dio ??
        Dio(
          BaseOptions(
            baseUrl: AppConfig.apiBaseUrl,
            connectTimeout: const Duration(seconds: 15),
            sendTimeout: const Duration(seconds: 35),
            receiveTimeout: const Duration(seconds: 40),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
          ),
        );
    AppConfig.validateUrl(_dio.options.baseUrl);
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            final base = Uri.parse(_dio.options.baseUrl);
            final uri = options.uri;
            final prefix = '${base.path.replaceFirst(RegExp(r'/+$'), '')}/';
            if (uri.scheme != base.scheme ||
                uri.host != base.host ||
                uri.port != base.port ||
                !uri.path.startsWith(prefix) ||
                uri.userInfo.isNotEmpty) {
              throw ApiException(
                'La solicitud no pertenece a la API configurada.',
                code: 'RUTA_INVALIDA',
              );
            }
            options.followRedirects = false;
            options.maxRedirects = 0;
            final login = _isPublicAuth(options.path);
            if (!login &&
                options.extra['token'] == null &&
                options.extra['independent'] != true) {
              await beforeAuthorizedRequest?.call();
            }
            _guard(options);
            final token = login
                ? null
                : options.extra['token'] as String? ?? await _store.readToken();
            _guard(options);
            options.headers.remove('Authorization');
            options.headers.remove('X-Tenant-Id');
            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            }
            if (!login &&
                options.extra['independent'] != true &&
                _tenantId != null) {
              options.headers['X-Tenant-Id'] = _tenantId;
            }
            handler.next(options);
          } catch (error) {
            handler.reject(
              DioException(
                requestOptions: options,
                error: error is ApiException
                    ? error
                    : ApiException(
                        SecureStore.errorMessage,
                        code: 'ALMACENAMIENTO_SEGURO',
                      ),
              ),
            );
          }
        },
        onResponse: (response, handler) async {
          try {
            _guard(response.requestOptions);
            if (response.headers.value('X-Lidia-Fixture') != null) {
              throw ApiException(
                'La API configurada devolvió un simulador.',
                code: 'RESPUESTA_INVALIDA',
              );
            }
            handler.next(response);
          } on ApiException catch (error) {
            final path = response.requestOptions.path;
            final body = response.data;
            final token = body is Map && body['data'] is Map
                ? body['data']['token']
                : null;
            if (const {
                  '/auth/login',
                  '/auth/google',
                  '/auth/tenant',
                  '/dueno/auth/login',
                  '/dueno/auth/google',
                  '/dueno/auth/tenant',
                }.contains(path) &&
                token is String) {
              await revoke(token);
            }
            handler.reject(
              DioException(
                requestOptions: response.requestOptions,
                error: error,
              ),
            );
          }
        },
        onError: (error, handler) async {
          if (error.error is ApiException) {
            handler.next(error);
            return;
          }
          try {
            _guard(error.requestOptions);
            if (error.response?.statusCode == 401 &&
                !_isPublicAuth(error.requestOptions.path) &&
                error.requestOptions.extra['independent'] != true) {
              final current = await _store.readToken();
              _guard(error.requestOptions);
              if (current != null &&
                  error.requestOptions.headers['Authorization'] ==
                      'Bearer $current') {
                await onUnauthorized?.call();
              }
            }
            handler.next(error);
          } catch (failure) {
            handler.next(
              DioException(
                requestOptions: error.requestOptions,
                error: failure is ApiException
                    ? failure
                    : ApiException(
                        SecureStore.errorMessage,
                        code: 'ALMACENAMIENTO_SEGURO',
                      ),
              ),
            );
          }
        },
      ),
    );
  }

  final SecureStore _store;
  final AccessProfile profile;
  String _route(String path) =>
      profile == AccessProfile.owner &&
          path.startsWith('/auth/') &&
          !{'/auth/forgot-password', '/auth/reset-password'}.contains(path)
      ? '/dueno$path'
      : path;
  late final Dio _dio;
  String get baseUrl => _dio.options.baseUrl;
  int _version = 0;
  bool _blocked = false;
  String? _tenantId;
  Future<void> Function()? onUnauthorized;
  Future<void> Function()? beforeAuthorizedRequest;

  static bool _isPublicAuth(String path) => const {
    '/auth/login',
    '/auth/google',
    '/dueno/auth/login',
    '/dueno/auth/google',
    '/auth/forgot-password',
  }.contains(path);

  void suspendSession() {
    _version++;
    _blocked = true;
  }

  void resumeSession({String? tenantId}) {
    _version++;
    _blocked = false;
    _tenantId = tenantId;
  }

  void close() {
    suspendSession();
    _dio.close(force: true);
  }

  void _guard(RequestOptions request) {
    if (request.extra['independent'] == true) return;
    if (request.extra['version'] != _version ||
        (_blocked &&
            !_isPublicAuth(request.path) &&
            request.extra['token'] == null)) {
      throw ApiException(
        'La sesión o el laboratorio cambió. Vuelve a consultar.',
        statusCode: 409,
        code: 'CONTEXTO_CAMBIADO',
      );
    }
  }

  Options _options({
    String? token,
    bool independent = false,
    ResponseType? type,
  }) => Options(
    responseType: type,
    extra: {'version': _version, 'token': token, 'independent': independent},
  );

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    String? token,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        _route(path),
        queryParameters: query,
        options: _options(token: token),
      );
      return response.data ?? <String, dynamic>{};
    } on DioException catch (error) {
      throw _convert(error);
    }
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? data,
    String? token,
    int? expectedStatus,
    String? idempotencyKey,
  }) async {
    try {
      final options = _options(token: token);
      if (idempotencyKey != null) {
        options.headers = {'Idempotency-Key': idempotencyKey};
      }
      final response = await _dio.post<Map<String, dynamic>>(
        _route(path),
        data: data ?? <String, dynamic>{},
        options: options,
      );
      if (expectedStatus != null && response.statusCode != expectedStatus) {
        throw ApiException(
          'El servidor devolvió una respuesta inválida.',
          code: 'RESPUESTA_INVALIDA',
        );
      }
      return response.data ?? <String, dynamic>{};
    } on DioException catch (error) {
      throw _convert(error);
    }
  }

  Future<Map<String, dynamic>> uploadImage(
    String path, {
    required Map<String, String> fields,
    required Uint8List bytes,
    required String idempotencyKey,
  }) async {
    try {
      final options = _options();
      options.contentType = 'multipart/form-data';
      options.headers = {'Idempotency-Key': idempotencyKey};
      final response = await _dio.post<Map<String, dynamic>>(
        path,
        data: FormData.fromMap({
          ...fields,
          'imagen': MultipartFile.fromBytes(
            bytes,
            filename: 'captura.png',
            contentType: DioMediaType('image', 'png'),
          ),
        }),
        options: options,
      );
      return response.data ?? <String, dynamic>{};
    } on DioException catch (error) {
      throw _convert(error);
    }
  }

  Future<Map<String, dynamic>> put(
    String path, {
    required Map<String, dynamic> data,
    required String idempotencyKey,
  }) async {
    try {
      final options = _options();
      options.headers = {'Idempotency-Key': idempotencyKey};
      final response = await _dio.put<Map<String, dynamic>>(
        path,
        data: data,
        options: options,
      );
      return response.data ?? <String, dynamic>{};
    } on DioException catch (error) {
      throw _convert(error);
    }
  }

  Future<bool> revoke(String token) async {
    try {
      await _dio.post<void>(
        _route('/auth/logout'),
        options: _options(token: token, independent: true),
      );
      return true;
    } on DioException catch (error) {
      return error.response?.statusCode == 401;
    } catch (_) {
      return false;
    }
  }

  Future<Uint8List> bytes(String path) async {
    try {
      final response = await _dio.get<List<int>>(
        path,
        options: _options(type: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data ?? const <int>[]);
    } on DioException catch (error) {
      throw _convert(error);
    }
  }

  /// Report bytes never follow redirects to storage or accept an HTML login page.
  Future<Uint8List> pdfBytes(String path) async {
    try {
      final response = await _dio.get<List<int>>(
        path,
        options: _options(
          type: ResponseType.bytes,
        ).copyWith(headers: {'Accept': 'application/pdf'}),
      );
      final type = response.headers.value(Headers.contentTypeHeader);
      if (response.statusCode == 202) {
        throw ApiException(
          'El PDF está en generación. Actualiza las versiones.',
          statusCode: 202,
          code: 'PDF_EN_GENERACION',
        );
      }
      if (type?.split(';').first.trim().toLowerCase() != 'application/pdf') {
        throw ApiException(
          'El servidor no devolvió un PDF autorizado.',
          code: 'RESPUESTA_INVALIDA',
        );
      }
      final bytes = Uint8List.fromList(response.data ?? const <int>[]);
      if (bytes.length < 5 ||
          bytes[0] != 0x25 ||
          bytes[1] != 0x50 ||
          bytes[2] != 0x44 ||
          bytes[3] != 0x46 ||
          bytes[4] != 0x2d) {
        throw ApiException(
          'El servidor devolvió un PDF inválido.',
          code: 'RESPUESTA_INVALIDA',
        );
      }
      return bytes;
    } on DioException catch (error) {
      throw _convert(error);
    }
  }

  ApiException _convert(DioException error) {
    if (error.error is ApiException) return error.error as ApiException;
    final status = error.response?.statusCode;
    final body = error.response?.data;
    final errors = <String, List<String>>{};
    String? code;
    if (body is Map) {
      final detail = body['error'] is Map ? body['error'] as Map : body;
      code = detail['codigo']?.toString();
      final raw = detail['campos'] ?? detail['errors'];
      if (status == 422 && raw is Map) {
        for (final entry in raw.entries) {
          final value = entry.value;
          if (value is List && value.every((item) => item is String)) {
            errors[entry.key.toString()] = value.cast<String>();
          }
        }
      }
    }
    final message = switch (status ?? 0) {
      401 => switch (error.requestOptions.path) {
        '/auth/login' ||
        '/dueno/auth/login' => 'Correo o contraseña incorrectos.',
        '/auth/google' || '/dueno/auth/google' =>
          'No se pudo entrar con Google. Comprueba que tu cuenta esté vinculada a LIDIA.',
        '/auth/forgot-password' =>
          'No se pudo solicitar la recuperación. Intenta de nuevo más tarde.',
        _ => 'Tu sesión ya no es válida. Inicia sesión de nuevo.',
      },
      403 => switch (error.requestOptions.path) {
        '/auth/google' =>
          'Tu cuenta no tiene acceso a un laboratorio autorizado.',
        '/auth/forgot-password' =>
          'No se pudo solicitar la recuperación. Intenta de nuevo más tarde.',
        _ => 'No tienes permiso para realizar esta operación.',
      },
      404 =>
        error.requestOptions.path == '/auth/forgot-password'
            ? 'El servicio de recuperación no está disponible. Intenta más tarde.'
            : 'No se encontró la información solicitada.',
      409 => 'No se pudo completar la operación. Actualiza e intenta de nuevo.',
      422 =>
        error.requestOptions.path == '/auth/google'
            ? 'Google no pudo confirmar tu identidad. Intenta de nuevo.'
            : 'Revisa los campos indicados.',
      429 => 'Demasiados intentos. Espera antes de intentar de nuevo.',
      >= 500 =>
        'El servidor no está disponible temporalmente. Intenta más tarde.',
      _ => 'No fue posible comunicarse con el servidor.',
    };
    return ApiException(
      message,
      statusCode: status,
      code: code,
      errors: errors,
    );
  }
}
