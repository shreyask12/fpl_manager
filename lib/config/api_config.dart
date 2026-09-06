import 'dart:io';

import 'package:flutter/foundation.dart';

class ApiConfig {
  // Update this with your backend URL.
  // Android emulator can't reach the host machine via localhost, so it needs
  // the special 10.0.2.2 alias instead.
  static String get baseUrl {
    if (!kIsWeb && Platform.isAndroid) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }

  // Auth endpoints
  static String get loginEndpoint => '$baseUrl/auth/login';
  static String get loginStartEndpoint => '$baseUrl/auth/login/start';
  static String get loginCompleteEndpoint => '$baseUrl/auth/login/complete';
  static String get logoutEndpoint => '$baseUrl/auth/logout';
  static String get meEndpoint => '$baseUrl/auth/me';

  // Team endpoints
  static String get myTeamEndpoint => '$baseUrl/team/my-team';
  static String get autopickEndpoint => '$baseUrl/team/autopick';
  static String get createTeamEndpoint => '$baseUrl/team/create';
  static String get transfersEndpoint => '$baseUrl/team/transfers';

  // Public FPL data endpoints (proxied, no auth required)
  static String fixturesEndpoint({int? event}) =>
      event != null ? '$baseUrl/fpl/fixtures?event=$event' : '$baseUrl/fpl/fixtures';
  static String gameweekLiveEndpoint(int gameweek) =>
      '$baseUrl/fpl/gameweeks/$gameweek/live';
  static String entrySummaryEndpoint(int entryId) =>
      '$baseUrl/fpl/entries/$entryId';

  // OAuth redirect URI - must match backend config
  static const String redirectUri = 'https://fantasy.premierleague.com/';
}
