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

  /// Number of free transfers available this gameweek, from the
  /// `/team/my-team` payload's `transfers.limit`.
  final int freeTransfers;

  /// Squad total value in £m (sum of all picked players' current price).
  final double squadValue;

  /// Money in the bank in £m = 100 - squad total value (FPL rule).
  final double bank;

  final bool isLoading;
  final String? error;

  const MyTeamState({
    this.picks = const [],
    this.livePointsByElement = const {},
    this.hasPlayedCurrentGameweek = true,
    this.freeTransfers = 0,
    this.squadValue = 0,
    this.bank = 0,
    this.isLoading = false,
    this.error,
  });

  static const _unset = Object();

  MyTeamState copyWith({
    List<SquadPick>? picks,
    Map<int, int>? livePointsByElement,
    bool? hasPlayedCurrentGameweek,
    int? freeTransfers,
    double? squadValue,
    double? bank,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return MyTeamState(
      picks: picks ?? this.picks,
      livePointsByElement: livePointsByElement ?? this.livePointsByElement,
      hasPlayedCurrentGameweek:
          hasPlayedCurrentGameweek ?? this.hasPlayedCurrentGameweek,
      freeTransfers: freeTransfers ?? this.freeTransfers,
      squadValue: squadValue ?? this.squadValue,
      bank: bank ?? this.bank,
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

      // Free transfers available this gameweek come in the my-team payload's
      // `transfers` object. Our backend relays FPL's raw response, so the
      // `limit` key holds the number of free transfers remaining.
      final transfers = myTeam['transfers'] as Map<String, dynamic>? ?? const {};
      final freeTransfers = (transfers['limit'] as num?)?.toInt() ?? 0;

      final bootstrap = ref.read(bootstrapNotifierProvider);
      final currentEvent = bootstrap.currentEvent;
      final entryId = ref.read(authNotifierProvider).entryId;

      // Squad value = sum of every picked player's current price; bank =
      // £100m budget minus that squad value (FPL rule).
      final byId = {for (final p in bootstrap.players) p.id: p};
      final squadValue = picks.fold<double>(
        0,
        (sum, pick) => sum + (byId[pick.element]?.priceInPounds ?? 0),
      );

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
        freeTransfers: freeTransfers,
        squadValue: squadValue,
        bank: 100 - squadValue,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}
