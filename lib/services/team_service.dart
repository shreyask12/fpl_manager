import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_service.dart';

const _requestTimeout = Duration(seconds: 10);

class TeamService {
  /// Fetch the logged-in user's team - requires session ID.
  /// Proxies through the backend, which uses the stored FPL access token,
  /// so a successful response confirms the extracted token is actually
  /// valid against FPL's API (not just that our own session lookup works).
  Future<Map<String, dynamic>> getMyTeam(String sessionId) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.myTeamEndpoint),
        headers: {
          'X-Session-Id': sessionId,
        },
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        final error = jsonDecode(response.body);
        throw AuthException(
          error['detail'] ?? 'Failed to get team',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }
}
