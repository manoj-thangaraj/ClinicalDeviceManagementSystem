import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models/auth_models.dart';

// ---------------------------------------------------------------------------
// Keys used for SharedPreferences persistence
// ---------------------------------------------------------------------------
const _kToken     = 'auth_token';
const _kUsername  = 'auth_username';
const _kRole      = 'auth_role';
const _kExpiresAt = 'auth_expires_at';

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------
class AuthState {
  final AuthUser? user;
  final bool      isLoading;
  final String?   error;

  const AuthState({this.user, this.isLoading = false, this.error});

  bool get isAuthenticated => user != null && !user!.isExpired;

  AuthState copyWith({AuthUser? user, bool? isLoading, String? error, bool clearUser = false}) =>
      AuthState(
        user:      clearUser ? null : (user ?? this.user),
        isLoading: isLoading ?? this.isLoading,
        error:     error,
      );
}

// ---------------------------------------------------------------------------
// Notifier
// Uses its own Dio instance so it has no circular dependency with
// apiClientProvider, which reads the token FROM this notifier.
// ---------------------------------------------------------------------------
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState()) {
    _restoreSession();
  }

  // Dedicated auth-only Dio — no Authorization header (not yet logged in)
  final _dio = Dio(BaseOptions(
    baseUrl:        ApiConfig.baseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    headers: {'Content-Type': 'application/json'},
  ));

  // ---------------------------------------------------------------------------
  // Restore persisted token on app start
  // ---------------------------------------------------------------------------
  Future<void> _restoreSession() async {
    final prefs     = await SharedPreferences.getInstance();
    final token     = prefs.getString(_kToken);
    final username  = prefs.getString(_kUsername);
    final role      = prefs.getString(_kRole);
    final expiresAt = prefs.getString(_kExpiresAt);

    if (token == null || username == null || role == null || expiresAt == null) return;

    final user = AuthUser(
      token:     token,
      username:  username,
      role:      role,
      expiresAt: DateTime.parse(expiresAt),
    );

    // Silently discard expired tokens
    if (!user.isExpired) {
      state = AuthState(user: user);
    } else {
      await _clearPrefs();
    }
  }

  // ---------------------------------------------------------------------------
  // Login
  // ---------------------------------------------------------------------------
  Future<void> login(String username, String password) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final response = await _dio.post(
        ApiConfig.loginEndpoint,
        data: LoginRequest(username: username, password: password).toJson(),
      );

      final loginResp = LoginResponse.fromJson(response.data as Map<String, dynamic>);
      final user      = AuthUser.fromLoginResponse(loginResp);

      await _persistUser(user);
      state = AuthState(user: user);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final body   = e.response?.data;
      String msg;

      if (status == 401) {
        msg = 'Invalid username or password.';
      } else if (body is Map && body.containsKey('message')) {
        msg = body['message'] as String;
      } else if (e.type == DioExceptionType.connectionError ||
                 e.type == DioExceptionType.connectionTimeout) {
        msg = 'Cannot reach the server. Is the backend running on ${ApiConfig.baseUrl}?';
      } else {
        msg = e.message ?? 'Login failed.';
      }

      state = state.copyWith(isLoading: false, error: msg);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  // ---------------------------------------------------------------------------
  // Logout
  // ---------------------------------------------------------------------------
  void logout() {
    _clearPrefs();
    state = const AuthState();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------
  Future<void> _persistUser(AuthUser user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kToken,     user.token);
    await prefs.setString(_kUsername,  user.username);
    await prefs.setString(_kRole,      user.role);
    await prefs.setString(_kExpiresAt, user.expiresAt.toIso8601String());
  }

  Future<void> _clearPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    await prefs.remove(_kUsername);
    await prefs.remove(_kRole);
    await prefs.remove(_kExpiresAt);
  }
}

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------
final authNotifierProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) => AuthNotifier());
