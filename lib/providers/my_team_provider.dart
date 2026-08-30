import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/squad_pick_models.dart';
import '../services/fpl_data_service.dart';
import '../services/team_service.dart';
import 'auth_provider.dart';
import 'bootstrap_provider.dart';

class MyTeamState {
  final List<SquadPick> picks;
  final Map<int, int> livePointsByElement;

  /// False if the entry was created after the current gameweek's deadline
  /// (i.e. `started_event` from FPL's entry summary is later than the
  /// current gameweek), meaning it hasn't earned any points yet.
  final bool hasPlayedCurrentGameweek;

  final bool isLoading;
  final String? error;

  const MyTeamState({
    this.picks = const [],
    this.livePointsByElement = const {},
    this.hasPlayedCurrentGameweek = true,
    this.isLoading = false,
    this.error,
  });

  static const _unset = Object();

  MyTeamState copyWith({
    List<SquadPick>? picks,
    Map<int, int>? livePointsByElement,
    bool? hasPlayedCurrentGameweek,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return MyTeamState(
      picks: picks ?? this.picks,
      livePointsByElement: livePointsByElement ?? this.livePointsByElement,
      hasPlayedCurrentGameweek:
          hasPlayedCurrentGameweek ?? this.hasPlayedCurrentGameweek,
      isLoading: isLoading ?? this.isLoading,
      error: error == _unset ? this.error : error as String?,
    );
  }

  /// Points for [pick], applying its multiplier (captain/triple-captain
  /// doubling; 0 for benched players).
  int pointsFor(SquadPick pick) =>
      (livePointsByElement[pick.element] ?? 0) * pick.multiplier;

  /// Total live points across the starting XI.
  int get totalPoints =>
      picks.where((p) => p.isStarter).fold(0, (sum, p) => sum + pointsFor(p));
}

final myTeamNotifierProvider =
    NotifierProvider<MyTeamNotifier, MyTeamState>(MyTeamNotifier.new);

class MyTeamNotifier extends Notifier<MyTeamState> {
  final TeamService _teamService = TeamService();
  final FplDataService _fplDataService = FplDataService();

  bool _requested = false;

  @override
  MyTeamState build() => const MyTeamState();

  /// Load the current squad and this gameweek's live points. Only runs
  /// once per app session.
  Future<void> load(String sessionId) async {
    if (_requested) return;
    _requested = true;

    state = state.copyWith(isLoading: true, error: null);
    try {
      final myTeam = await _teamService.getMyTeam(sessionId);
      final picks = (myTeam['picks'] as List<dynamic>? ?? const [])
          .map((p) => SquadPick.fromJson(p as Map<String, dynamic>))
          .toList();

      final currentEvent = ref.read(bootstrapNotifierProvider).currentEvent;
      final entryId = ref.read(authNotifierProvider).entryId;

      var hasPlayedCurrentGameweek = true;
      if (currentEvent != null && entryId != null) {
        final startedEvent = await _fplDataService.getEntryStartedEvent(entryId);
        hasPlayedCurrentGameweek = startedEvent <= currentEvent.id;
      }

      final livePoints = currentEvent != null && hasPlayedCurrentGameweek
          ? await _fplDataService.getGameweekLivePoints(currentEvent.id)
          : <int, int>{};

      state = state.copyWith(
        picks: picks,
        livePointsByElement: livePoints,
        hasPlayedCurrentGameweek: hasPlayedCurrentGameweek,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}
