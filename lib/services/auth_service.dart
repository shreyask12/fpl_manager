import 'dart:convert';
import '../config/api_config.dart';
import '../models/auth_models.dart';
import 'network_client.dart';

const _requestTimeout = Duration(seconds: 10);

class AuthException implements Exception {
  final String message;
  final int? statusCode;

  AuthException(this.message, [this.statusCode]);

  @override
  String toString() => 'AuthException: $message${statusCode != null ? ' (Status: $statusCode)' : ''}';
}

class AuthService {
  /// Token-paste login: validate the supplied access token
  Future<LoginResponse> login({
    required String accessToken,
    String? refreshToken,
  }) async {
    try {
      final request = LoginRequest(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );

      final response = await apiClient.post(
        Uri.parse(ApiConfig.loginEndpoint),
        headers: {
          'Content-Type': 'application/json',
        },
        body: request.toJsonString(),
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return LoginResponse.fromJson(json);
      } else {
        final error = jsonDecode(response.body);
        throw AuthException(
          error['detail'] ?? 'Login failed',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Start WebView OIDC flow - returns authorize URL and state
  Future<LoginStartResponse> loginStart() async {
    try {
      final response = await apiClient.post(
        Uri.parse(ApiConfig.loginStartEndpoint),
        headers: {
          'Content-Type': 'application/json',
        },
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return LoginStartResponse.fromJson(json);
      } else {
        final error = jsonDecode(response.body);
        throw AuthException(
          error['detail'] ?? 'Failed to start login',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Complete WebView OIDC flow - exchange code for session
  Future<LoginResponse> loginComplete({
    required String code,
    required String state,
  }) async {
    try {
      final request = LoginCompleteRequest(
        code: code,
        state: state,
      );

      final response = await apiClient.post(
        Uri.parse(ApiConfig.loginCompleteEndpoint),
        headers: {
          'Content-Type': 'application/json',
        },
        body: request.toJsonString(),
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return LoginResponse.fromJson(json);
      } else {
        final error = jsonDecode(response.body);
        throw AuthException(
          error['detail'] ?? 'Login completion failed',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Logout - requires session ID
  Future<void> logout(String sessionId) async {
    try {
      final response = await apiClient.post(
        Uri.parse(ApiConfig.logoutEndpoint),
        headers: {
          'X-Session-Id': sessionId,
          'Content-Type': 'application/json',
        },
      ).timeout(_requestTimeout);

      if (response.statusCode != 200) {
        final error = jsonDecode(response.body);
        throw AuthException(
          error['detail'] ?? 'Logout failed',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Get current user info - requires session ID
  Future<MeResponse> getMe(String sessionId) async {
    try {
      final response = await apiClient.get(
        Uri.parse(ApiConfig.meEndpoint),
        headers: {
          'X-Session-Id': sessionId,
        },
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return MeResponse.fromJson(json);
      } else {
        final error = jsonDecode(response.body);
        throw AuthException(
          error['detail'] ?? 'Failed to get user info',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }
}
