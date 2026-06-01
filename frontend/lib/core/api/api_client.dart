import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../providers/auth_provider.dart';

// ---------------------------------------------------------------------------
// Dio instance provider
// Recreated automatically when the auth token changes (ref.watch).
// ---------------------------------------------------------------------------
final apiClientProvider = Provider<Dio>((ref) {
  final token = ref.watch(authNotifierProvider).user?.token;

  final dio = Dio(BaseOptions(
    baseUrl:        ApiConfig.baseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    headers: {
      'Content-Type': 'application/json',
      'Accept':       'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    },
  ));

  // Log responses in debug; on 401 trigger logout
  dio.interceptors.add(InterceptorsWrapper(
    onError: (DioException e, ErrorInterceptorHandler handler) {
      if (e.response?.statusCode == 401) {
        ref.read(authNotifierProvider.notifier).logout();
      }
      handler.next(e);
    },
  ));

  return dio;
});

// ---------------------------------------------------------------------------
// Typed API error — wraps server messages for display in the UI
// ---------------------------------------------------------------------------
class ApiException implements Exception {
  final String message;
  final int?   statusCode;
  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;

  factory ApiException.fromDio(DioException e) {
    final status = e.response?.statusCode;
    final body   = e.response?.data;
    String msg;

    if (body is Map && body.containsKey('message')) {
      msg = body['message'] as String;
    } else if (e.type == DioExceptionType.connectionTimeout ||
               e.type == DioExceptionType.receiveTimeout) {
      msg = 'Connection timed out. Is the server running?';
    } else if (e.type == DioExceptionType.connectionError) {
      msg = 'Cannot reach the server. Check your network or backend URL.';
    } else {
      msg = e.message ?? 'An unexpected error occurred.';
    }

    return ApiException(msg, statusCode: status);
  }
}
