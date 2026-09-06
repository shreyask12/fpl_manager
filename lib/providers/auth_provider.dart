import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/auth_models.dart';
import '../services/auth_service.dart';

class AuthState {
  final String? sessionId;
  final int? entryId;
  final String? playerFirstName;
  final String? playerLastName;
  final bool isInitializing;
  final bool isLoading;
  final String? error;

  const AuthState({
    this.sessionId,
    this.entryId,
    this.playerFirstName,
    this.playerLastName,
    this.isInitializing = true,
    this.isLoading = false,
    this.error,
  });

  bool get isAuthenticated => sessionId != null;
  String? get playerFullName => playerFirstName != null && playerLastName != null
      ? '$playerFirstName $playerLastName'
      : null;

  static const _unset = Object();

  AuthState copyWith({
    String? sessionId,
    int? entryId,
    String? playerFirstName,
    String? playerLastName,
    bool? isInitializing,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return AuthState(
      sessionId: sessionId ?? this.sessionId,
      entryId: entryId ?? this.entryId,
      playerFirstName: playerFirstName ?? this.playerFirstName,
      playerLastName: playerLastName ?? this.playerLastName,
      isInitializing: isInitializing ?? this.isInitializing,
      isLoading: isLoading ?? this.isLoading,
      error: error == _unset ? this.error : error as String?,
    );
  }

  AuthState clearSession() {
    return const AuthState(isInitializing: false);
  }
}

final authNotifierProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

class AuthNotifier extends Notifier<AuthState> {
  final AuthService _authService = AuthService();

  @override
  AuthState build() {
    // The session ID is deliberately NOT persisted to the device. The
    // backend keeps sessions in memory only, so a stored session ID can go
    // stale the moment the backend restarts and would then be rejected as
    // unauthorized. By starting unauthenticated on every launch we always
    // force a fresh login, guaranteeing the session ID we hold in memory is
    // still valid for the server we talk to.
    return const AuthState(isInitializing: false);
  }

  /// Token-paste login
  Future<bool> loginWithToken({
    required String accessToken,
    String? refreshToken,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final response = await _authService.login(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );

      _applySession(response);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Start WebView OIDC flow
  Future<LoginStartResponse?> startWebViewLogin() async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final response = await _authService.loginStart();
      state = state.copyWith(isLoading: false);
      return response;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Complete WebView OIDC flow
  Future<bool> completeWebViewLogin({
    required String code,
    required String oauthState,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final response = await _authService.loginComplete(
        code: code,
        state: oauthState,
      );

      _applySession(response);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Logout
  Future<void> logout() async {
    if (state.sessionId == null) return;

    final sessionId = state.sessionId!;
    state = state.copyWith(isLoading: true);

    try {
      await _authService.logout(sessionId);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    } finally {
      _clearSession();
    }
  }

  /// Get current user info
  Future<MeResponse?> getMe() async {
    if (state.sessionId == null) return null;

    try {
      return await _authService.getMe(state.sessionId!);
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return null;
    }
  }

  /// Apply a freshly-issued session to in-memory state only. Nothing is
  /// written to disk, so a backend restart can never leave us holding a
  /// stale, unauthorized session across app launches.
  void _applySession(LoginResponse response) {
    state = AuthState(
      sessionId: response.sessionId,
      entryId: response.entryId,
      playerFirstName: response.playerFirstName,
      playerLastName: response.playerLastName,
      isInitializing: false,
      isLoading: false,
    );
  }

  /// Clear session from memory only.
  void _clearSession() {
    state = state.clearSession();
  }

  /// Persist and apply a newly created entry ID (e.g. after team creation).
  void setEntryId(int entryId) {
    state = state.copyWith(entryId: entryId);
  }

  /// Clear error message
  void clearError() {
    state = state.copyWith(error: null);
  }
}