import 'dart:async';

import 'package:dio/dio.dart';

import 'config.dart';
import 'storage.dart';

class ApiException implements Exception {
  final String code;
  final String detail;
  final int? status;
  ApiException(this.code, this.detail, [this.status]);

  factory ApiException.from(Object e) {
    if (e is ApiException) return e;
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['code'] != null) {
        var detail = data['detail']?.toString() ?? '';
        final fields = data['fields'];
        if (fields is Map && fields.isNotEmpty) {
          detail = '$detail: ${fields.values.first is List ? (fields.values.first as List).first : fields.values.first}';
        }
        return ApiException(data['code'].toString(), detail, e.response?.statusCode);
      }
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        return ApiException('network', 'Internet yoki server bilan aloqa yo\'q');
      }
      return ApiException('http_${e.response?.statusCode ?? 0}', e.message ?? 'Xatolik', e.response?.statusCode);
    }
    return ApiException('unknown', e.toString());
  }

  @override
  String toString() => detail.isEmpty ? code : detail;
}

/// Dio mijoz: Bearer token qo'shadi, 401 bo'lsa refresh qilib so'rovni qaytaradi.
class Api {
  Api._(this.dio);
  final Dio dio;

  static Api? _instance;
  static void Function()? onSessionExpired;

  static Future<Api> instance() async {
    final url = await AppConfig.apiUrl();
    if (_instance != null && _instance!.dio.options.baseUrl == '$url/api/v1') {
      return _instance!;
    }
    final dio = Dio(BaseOptions(
      baseUrl: '$url/api/v1',
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      contentType: 'application/json',
    ));
    final api = Api._(dio);
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        if (options.extra['noAuth'] != true) {
          final token = await TokenStorage.access();
          if (token != null) options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (e, handler) async {
        final req = e.requestOptions;
        if (e.response?.statusCode == 401 && req.extra['noAuth'] != true && req.extra['retried'] != true) {
          final ok = await api._refresh();
          if (ok) {
            req.extra['retried'] = true;
            req.headers['Authorization'] = 'Bearer ${await TokenStorage.access()}';
            try {
              return handler.resolve(await dio.fetch(req));
            } on DioException catch (e2) {
              return handler.next(e2);
            }
          }
          onSessionExpired?.call();
        }
        handler.next(e);
      },
    ));
    _instance = api;
    return api;
  }

  Completer<bool>? _refreshing;

  /// Refresh token rotatsiyasi. Fon servisi ham refresh qilishi mumkin, shuning uchun
  /// muvaffaqiyatsiz bo'lsa saqlangan tokenni qayta o'qib ko'ramiz.
  Future<bool> _refresh() async {
    if (_refreshing != null) return _refreshing!.future;
    final c = Completer<bool>();
    _refreshing = c;
    try {
      final used = await TokenStorage.refresh();
      if (used == null) {
        c.complete(false);
      } else {
        try {
          final r = await dio.post('/auth/token/refresh/',
              data: {'refresh': used}, options: Options(extra: {'noAuth': true}));
          await TokenStorage.save(r.data['access'], r.data['refresh'] ?? used);
          c.complete(true);
        } on DioException {
          final now = await TokenStorage.refresh();
          c.complete(now != null && now != used);
        }
      }
    } catch (_) {
      if (!c.isCompleted) c.complete(false);
    } finally {
      _refreshing = null;
    }
    return c.future;
  }

  static Future<T> call<T>(Future<T> Function(Dio dio) fn) async {
    try {
      final api = await instance();
      return await fn(api.dio);
    } catch (e) {
      throw ApiException.from(e);
    }
  }
}
