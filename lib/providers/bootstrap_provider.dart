import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/player_models.dart';
import '../services/bootstrap_service.dart';

class BootstrapState {
  final List<Player> players;
  final List<FplTeam> teams;
  final List<GameweekEvent> events;
  final bool isLoading;
  final String? error;

  const BootstrapState({
    this.players = const [],
    this.teams = const [],
    this.events = const [],
    this.isLoading = false,
    this.error,
  });

  static const _unset = Object();

  BootstrapState copyWith({
    List<Player>? players,
    List<FplTeam>? teams,
    List<GameweekEvent>? events,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return BootstrapState(
      players: players ?? this.players,
      teams: teams ?? this.teams,
      events: events ?? this.events,
      isLoading: isLoading ?? this.isLoading,
      error: error == _unset ? this.error : error as String?,
    );
  }

  GameweekEvent? get currentEvent {
    for (final event in events) {
      if (event.isCurrent) return event;
    }
    return null;
  }

  GameweekEvent? get nextEvent {
    for (final event in events) {
      if (event.isNext) return event;
    }
    return null;
  }
}

final bootstrapNotifierProvider =
    NotifierProvider<BootstrapNotifier, BootstrapState>(BootstrapNotifier.new);

class BootstrapNotifier extends Notifier<BootstrapState> {
  final BootstrapService _bootstrapService = BootstrapService();

  @override
  BootstrapState build() {
    // Defer to a microtask: build() hasn't returned the initial state yet,
    // so writing to `state` synchronously here (as _load did) throws "Tried
    // to read the state of an uninitialized provider".
    Future.microtask(_load);
    return const BootstrapState(isLoading: true);
  }

  Future<void> _load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final data = await _bootstrapService.fetch();
      state = state.copyWith(
        players: data.players,
        teams: data.teams,
        events: data.events,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> refresh() => _load();
}
