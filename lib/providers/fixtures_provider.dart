import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/fixture_models.dart';
import '../services/fpl_data_service.dart';
import 'bootstrap_provider.dart';

class FixturesState {
  /// Next gameweek's fixtures (used by the My Team pitch for each team's
  /// next match).
  final List<Fixture> fixtures;

  /// Current gameweek's fixtures (used by the Fixtures bottom-nav tab).
  final List<Fixture> currentFixtures;

  final bool isLoading;
  final String? error;

  const FixturesState({
    this.fixtures = const [],
    this.currentFixtures = const [],
    this.isLoading = false,
    this.error,
  });

  static const _unset = Object();

  FixturesState copyWith({
    List<Fixture>? fixtures,
    List<Fixture>? currentFixtures,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return FixturesState(
      fixtures: fixtures ?? this.fixtures,
      currentFixtures: currentFixtures ?? this.currentFixtures,
      isLoading: isLoading ?? this.isLoading,
      error: error == _unset ? this.error : error as String?,
    );
  }

  /// Each team's next fixture, keyed by team id (from the next-event list).
  Map<int, Fixture> get nextFixtureByTeam {
    final map = <int, Fixture>{};
    for (final fixture in fixtures) {
      map.putIfAbsent(fixture.teamH, () => fixture);
      map.putIfAbsent(fixture.teamA, () => fixture);
    }
    return map;
  }
}

final fixturesNotifierProvider =
    NotifierProvider<FixturesNotifier, FixturesState>(FixturesNotifier.new);

class FixturesNotifier extends Notifier<FixturesState> {
  final FplDataService _fplDataService = FplDataService();

  bool _requested = false;
  int? _lastCurrentEventId;

  @override
  FixturesState build() => const FixturesState();

  /// Load the next gameweek's fixtures. Only runs once per app session -
  /// safe to call repeatedly before bootstrap's next event is known, since
  /// it doesn't lock in until that's available.
  Future<void> load() async {
    if (_requested) return;

    final nextEvent = ref.read(bootstrapNotifierProvider).nextEvent;
    if (nextEvent == null) return;
    _requested = true;

    state = state.copyWith(isLoading: true, error: null);
    try {
      final fixtures = await _fplDataService.getFixtures(event: nextEvent.id);
      state = state.copyWith(fixtures: fixtures, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Load the current gameweek's fixtures into [FixturesState.currentFixtures]
  /// (used by the Fixtures bottom-nav tab). Re-runs when the current event
  /// changes (e.g. a new gameweek starts mid-session).
  Future<void> loadCurrent() async {
    final currentEvent = ref.read(bootstrapNotifierProvider).currentEvent;
    if (currentEvent == null) return;
    if (_lastCurrentEventId == currentEvent.id) return;

    _lastCurrentEventId = currentEvent.id;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final fixtures = await _fplDataService.getFixtures(event: currentEvent.id);
      state = state.copyWith(currentFixtures: fixtures, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}