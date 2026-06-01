class LoginRequest {
  final String username;
  final String password;
  const LoginRequest({required this.username, required this.password});

  Map<String, dynamic> toJson() => {'username': username, 'password': password};
}

class LoginResponse {
  final String token;
  final String username;
  final String role;
  final DateTime expiresAt;

  const LoginResponse({
    required this.token,
    required this.username,
    required this.role,
    required this.expiresAt,
  });

  factory LoginResponse.fromJson(Map<String, dynamic> j) => LoginResponse(
        token:     j['token'] as String,
        username:  j['username'] as String,
        role:      j['role'] as String,
        expiresAt: DateTime.parse(j['expiresAt'] as String),
      );
}

class AuthUser {
  final String token;
  final String username;
  final String role;
  final DateTime expiresAt;

  const AuthUser({
    required this.token,
    required this.username,
    required this.role,
    required this.expiresAt,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  factory AuthUser.fromLoginResponse(LoginResponse r) => AuthUser(
        token:     r.token,
        username:  r.username,
        role:      r.role,
        expiresAt: r.expiresAt,
      );
}
