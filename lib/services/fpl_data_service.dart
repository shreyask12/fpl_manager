import 'dart:convert';
import '../config/api_config.dart';
import '../models/fixture_models.dart';
import 'auth_service.dart';
import 'network_client.dart';

const _requestTimeout = Duration(seconds: 10);

/// Public FPL data (fixtures, live gameweek scoring) via the backend's
/// unauthenticated `/fpl/*` proxy routes.
class FplDataService {
  /// Fetch fixtures, optionally filtered to a single gameweek.
  Future<List<Fixture>> getFixtures({int? event}) async {
    try {
      final response = await apiClient
          .get(Uri.parse(ApiConfig.fixturesEndpoint(event: event)))
          .timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        return list
            .map((f) => Fixture.fromJson(f as Map<String, dynamic>))
            .toList();
      } else {
        throw AuthException('Failed to load fixtures', response.statusCode);
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Fetch live scoring for a gameweek, keyed by player (element) id.
  Future<Map<int, int>> getGameweekLivePoints(int gameweek) async {
    try {
      final response = await apiClient
          .get(Uri.parse(ApiConfig.gameweekLiveEndpoint(gameweek)))
          .timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final elements = json['elements'] as List<dynamic>;
        return {
          for (final e in elements)
            (e as Map<String, dynamic>)['id'] as int:
                ((e['stats'] as Map<String, dynamic>)['total_points'] as int),
        };
      } else {
        throw AuthException(
          'Failed to load live gameweek data',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }

  /// Fetch the gameweek (`started_event`) an entry first played, to tell
  /// apart a brand-new team (created after the current gameweek's deadline,
  /// so it hasn't earned any points yet) from one that's been playing.
  Future<int> getEntryStartedEvent(int entryId) async {
    try {
      final response = await apiClient
          .get(Uri.parse(ApiConfig.entrySummaryEndpoint(entryId)))
          .timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return json['started_event'] as int;
      } else {
        throw AuthException(
          'Failed to load entry summary',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Network error: $e');
    }
  }
}
