import 'dart:convert';

/// Request for token-paste login
class LoginRequest {
  final String accessToken;
  final String? refreshToken;

  LoginRequest({
    required this.accessToken,
    this.refreshToken,
  });

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        if (refreshToken != null) 'refresh_token': refreshToken,
      };

  String toJsonString() => jsonEncode(toJson());
}

/// Response from login (both token-paste and WebView flow)
class LoginResponse {
  final String sessionId;
  final int? entryId;
  final String playerFirstName;
  final String playerLastName;

  LoginResponse({
    required this.sessionId,
    this.entryId,
    required this.playerFirstName,
    required this.playerLastName,
  });

  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    return LoginResponse(
      sessionId: json['session_id'] as String,
      entryId: json['entry_id'] as int?,
      playerFirstName: json['player_first_name'] as String,
      playerLastName: json['player_last_name'] as String,
    );
  }

  String get fullName => '$playerFirstName $playerLastName';
}

/// Response from /auth/login/start - initiates WebView OIDC flow
class LoginStartResponse {
  final String authorizeUrl;
  final String state;

  LoginStartResponse({
    required this.authorizeUrl,
    required this.state,
  });

  factory LoginStartResponse.fromJson(Map<String, dynamic> json) {
    return LoginStartResponse(
      authorizeUrl: json['authorize_url'] as String,
      state: json['state'] as String,
    );
  }
}

/// Request for /auth/login/complete - completes WebView OIDC flow
class LoginCompleteRequest {
  final String code;
  final String state;

  LoginCompleteRequest({
    required this.code,
    required this.state,
  });

  Map<String, dynamic> toJson() => {
        'code': code,
        'state': state,
      };

  String toJsonString() => jsonEncode(toJson());
}

/// Response from /auth/me
class MeResponse {
  final int? entryId;
  final String playerFirstName;
  final String playerLastName;

  MeResponse({
    this.entryId,
    required this.playerFirstName,
    required this.playerLastName,
  });

  factory MeResponse.fromJson(Map<String, dynamic> json) {
    return MeResponse(
      entryId: json['entry_id'] as int?,
      playerFirstName: json['player_first_name'] as String,
      playerLastName: json['player_last_name'] as String,
    );
  }

  String get fullName => '$playerFirstName $playerLastName';
}
