import 'dart:convert';
import '../config/api_config.dart';
import 'auth_service.dart';
import 'network_client.dart';

const _requestTimeout = Duration(seconds: 10);

class TeamService {
  /// Fetch the logged-in user's team - requires session ID.
  /// Proxies through the backend, which uses the stored FPL access token,
  /// so a successful response confirms the extracted token is actually
  /// valid against FPL's API (not just that our own session lookup works).
  Future<Map<String, dynamic>> getMyTeam(String sessionId) async {
    try {
      final response = await apiClient.get(
        Uri.parse(ApiConfig.myTeamEndpoint),
        headers: {
          'X-Session-Id': sessionId,
        },
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw AuthException(
          _extractDetail(response.body) ?? 'Failed to get team',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Ask FPL's official auto-picker to generate a valid 15-man squad
  /// (2/5/5/3, ≤£100m, ≤3-per-club) - requires session ID. Returns the list
  /// of picked player (element) IDs. Does not persist the squad server-side.
  Future<List<int>> autopick({
    required String teamName,
    int? favouriteTeam,
    required String sessionId,
  }) async {
    try {
      final response = await apiClient.post(
        Uri.parse(ApiConfig.autopickEndpoint),
        headers: {
          'X-Session-Id': sessionId,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'name': teamName,
          'favourite_team': favouriteTeam,
          'picks': [],
        }),
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final picks = json['picks'] as List<dynamic>;
        return picks
            .map((p) => (p as Map<String, dynamic>)['element'] as int)
            .toList();
      } else {
        throw AuthException(
          _extractDetail(response.body) ?? 'Auto-select failed',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Create the user's team (entry) on FPL with the given team name,
  /// favourite club, and the 15-player squad - requires session ID. Returns
  /// the newly created entry ID. Fails with 409 if a team already exists.
  Future<int> createTeam({
    required String teamName,
    int? favouriteTeam,
    required List<Map<String, int>> picks,
    required String sessionId,
  }) async {
    try {
      final response = await apiClient.post(
        Uri.parse(ApiConfig.createTeamEndpoint),
        headers: {
          'X-Session-Id': sessionId,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'name': teamName,
          'favourite_team': favouriteTeam,
          'picks': picks,
        }),
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return json['entry_id'] as int;
      } else {
        throw AuthException(
          _extractDetail(response.body) ?? 'Team creation failed',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Submit pending transfers to FPL via the backend's `/team/transfers`.
  /// Each [TransferItem] is one player-out/in swap. Returns the raw response
  /// body (FPL confirms with a message/updated values).
  Future<Map<String, dynamic>> makeTransfers({
    required List<TransferItem> transfers,
    required String sessionId,
    int? event,
  }) async {
    try {
      final response = await apiClient.post(
        Uri.parse(ApiConfig.transfersEndpoint),
        headers: {
          'X-Session-Id': sessionId,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'transfers': [
            for (final t in transfers)
              {
                'element_in': t.elementIn,
                'element_out': t.elementOut,
                'purchase_price': t.purchasePrice,
                'selling_price': t.sellingPrice,
              },
          ],
          'chip': null,
          'event': ?event,
        }),
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw AuthException(
          _extractDetail(response.body) ?? 'Transfers failed',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Best-effort extraction of a `{"detail": "..."}` error message. Backend
  /// error bodies aren't always JSON (e.g. a raw 500 "Internal Server
  /// Error"), so this falls back to null rather than throwing.
  String? _extractDetail(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return decoded['detail'] as String?;
      }
    } catch (_) {
      // Not JSON - fall through.
    }
    return null;
  }
}

/// One player-out/in swap in a transfer submission. Prices are in tenths of
/// £1m (`now_cost` / `selling_price`), matching FPL and the backend contract.
class TransferItem {
  final int elementIn;
  final int elementOut;
  final int purchasePrice;
  final int sellingPrice;

  const TransferItem({
    required this.elementIn,
    required this.elementOut,
    required this.purchasePrice,
    required this.sellingPrice,
  });
}
