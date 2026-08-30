import 'dart:convert';
import '../models/player_models.dart';
import 'network_client.dart';

const _requestTimeout = Duration(seconds: 10);
const _bootstrapUrl = 'https://fantasy.premierleague.com/api/bootstrap-static/';

class BootstrapException implements Exception {
  final String message;
  final int? statusCode;

  BootstrapException(this.message, [this.statusCode]);

  @override
  String toString() =>
      'BootstrapException: $message${statusCode != null ? ' (Status: $statusCode)' : ''}';
}

/// Result of fetching bootstrap-static: all players, clubs, and gameweeks.
class BootstrapData {
  final List<Player> players;
  final List<FplTeam> teams;
  final List<GameweekEvent> events;

  BootstrapData({
    required this.players,
    required this.teams,
    required this.events,
  });
}

class BootstrapService {
  /// Fetch player and club data directly from FPL's public bootstrap-static
  /// endpoint. No auth required, but FPL blocks requests without a browser-like
  /// User-Agent.
  Future<BootstrapData> fetch() async {
    try {
      final response = await apiClient.get(
        Uri.parse(_bootstrapUrl),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36',
        },
      ).timeout(_requestTimeout);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final elements = json['elements'] as List<dynamic>;
        final teams = json['teams'] as List<dynamic>;
        final events = json['events'] as List<dynamic>;

        return BootstrapData(
          players: elements
              .map((e) => Player.fromJson(e as Map<String, dynamic>))
              .toList(),
          teams:
              teams.map((t) => FplTeam.fromJson(t as Map<String, dynamic>)).toList(),
          events: events
              .map((e) => GameweekEvent.fromJson(e as Map<String, dynamic>))
              .toList(),
        );
      } else {
        Map<String, dynamic>? error;
        try {
          error = jsonDecode(response.body) as Map<String, dynamic>;
        } catch (_) {
          // Body wasn't JSON; fall through with statusCode only.
        }
        throw BootstrapException(
          error?['detail'] ?? 'Failed to load player data',
          response.statusCode,
        );
      }
    } catch (e) {
      if (e is BootstrapException) rethrow;
      throw BootstrapException('Network error: $e');
    }
  }
}
