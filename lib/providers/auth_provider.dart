import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  static const String _sessionIdKey = 'session_id';
  static const String _entryIdKey = 'entry_id';
  static const String _firstNameKey = 'player_first_name';
  static const String _lastNameKey = 'player_last_name';

  @override
  AuthState build() {
    _initialize();
    return const AuthState(isInitializing: true);
  }

  /// Initialize auth state from secure storage
  Future<void> _initialize() async {
    try {
      final sessionId = await _storage.read(key: _sessionIdKey);
      final entryIdStr = await _storage.read(key: _entryIdKey);
      final entryId = entryIdStr != null ? int.tryParse(entryIdStr) : null;
      final firstName = await _storage.read(key: _firstNameKey);
      final lastName = await _storage.read(key: _lastNameKey);

      state = state.copyWith(
        sessionId: sessionId,
        entryId: entryId,
        playerFirstName: firstName,
        playerLastName: lastName,
        isInitializing: false,
      );
    } catch (e) {
      state = state.copyWith(isInitializing: false, error: 'Failed to load session: $e');
    }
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

      await _saveSession(response);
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

      await _saveSession(response);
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
      await _clearSession();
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

  /// Save session to secure storage
  Future<void> _saveSession(LoginResponse response) async {
    await _storage.write(key: _sessionIdKey, value: response.sessionId);
    await _storage.write(
        key: _entryIdKey, value: response.entryId?.toString() ?? '');
    await _storage.write(key: _firstNameKey, value: response.playerFirstName);
    await _storage.write(key: _lastNameKey, value: response.playerLastName);

    state = state.copyWith(
      sessionId: response.sessionId,
      entryId: response.entryId,
      playerFirstName: response.playerFirstName,
      playerLastName: response.playerLastName,
      isLoading: false,
    );
  }

  /// Clear session from memory and storage
  Future<void> _clearSession() async {
    await _storage.delete(key: _sessionIdKey);
    await _storage.delete(key: _entryIdKey);
    await _storage.delete(key: _firstNameKey);
    await _storage.delete(key: _lastNameKey);

    state = state.clearSession();
  }

  /// Persist and apply a newly created entry ID (e.g. after team creation).
  Future<void> setEntryId(int entryId) async {
    await _storage.write(key: _entryIdKey, value: entryId.toString());
    state = state.copyWith(entryId: entryId);
  }

  /// Clear error message
  void clearError() {
    state = state.copyWith(error: null);
  }
}
