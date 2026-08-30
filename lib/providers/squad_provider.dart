import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/player_models.dart';
import '../services/team_service.dart';
import 'auth_provider.dart';
import 'bootstrap_provider.dart';

/// Number of slots per position, per FPL's 2025/26 squad rules.
const Map<Position, int> squadQuota = {
  Position.gkp: 2,
  Position.def: 5,
  Position.mid: 5,
  Position.fwd: 3,
};

/// Squad budget cap, in tenths of £1m (£100.0m), matching `now_cost`.
const int squadBudget = 1000;

/// Max players allowed from a single club.
const int maxPerClub = 3;

Map<Position, List<Player?>> _emptySlots() => {
      for (final entry in squadQuota.entries)
        entry.key: List<Player?>.filled(entry.value, null),
    };

class SquadState {
  final String teamName;
  final int? favouriteTeam;
  final Map<Position, List<Player?>> slots;
  final bool isLoading;
  final String? error;

  const SquadState({
    this.teamName = '',
    this.favouriteTeam,
    this.slots = const {},
    this.isLoading = false,
    this.error,
  });

  static const _unset = Object();

  SquadState copyWith({
    String? teamName,
    Object? favouriteTeam = _unset,
    Map<Position, List<Player?>>? slots,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return SquadState(
      teamName: teamName ?? this.teamName,
      favouriteTeam:
          favouriteTeam == _unset ? this.favouriteTeam : favouriteTeam as int?,
      slots: slots ?? this.slots,
      isLoading: isLoading ?? this.isLoading,
      error: error == _unset ? this.error : error as String?,
    );
  }

  int get totalSpent => slots.values
      .expand((list) => list)
      .whereType<Player>()
      .fold(0, (sum, p) => sum + p.nowCost);

  double get budgetRemaining => (squadBudget - totalSpent) / 10;

  int clubCount(int teamId) => slots.values
      .expand((list) => list)
      .whereType<Player>()
      .where((p) => p.team == teamId)
      .length;

  bool get isComplete => slots.values
      .expand((list) => list)
      .every((p) => p != null);

  bool get hasSelection => slots.values
      .expand((list) => list)
      .any((p) => p != null);

  /// Whether [player] can be placed, optionally swapping out [replacing]
  /// (the player currently occupying the target slot, if any).
  bool canAdd(Player player, {Player? replacing}) {
    if (replacing?.id == player.id) return true;

    final alreadySelected = slots.values
        .expand((list) => list)
        .whereType<Player>()
        .any((p) => p.id == player.id);
    if (alreadySelected) return false;

    if (replacing == null) {
      final hasEmptySlot = slots[player.position]!.any((p) => p == null);
      if (!hasEmptySlot) return false;
    }

    final spentWithoutReplacing = totalSpent - (replacing?.nowCost ?? 0);
    if (spentWithoutReplacing + player.nowCost > squadBudget) return false;

    final clubCountWithoutReplacing = clubCount(player.team) -
        (replacing != null && replacing.team == player.team ? 1 : 0);
    if (clubCountWithoutReplacing + 1 > maxPerClub) return false;

    return true;
  }
}

final squadNotifierProvider =
    NotifierProvider<SquadNotifier, SquadState>(SquadNotifier.new);

class SquadNotifier extends Notifier<SquadState> {
  final TeamService _teamService = TeamService();

  /// Picked element IDs from [loadMyTeam], held here until bootstrap's
  /// player list is available to resolve them into [Player]s.
  List<int>? _pendingPickIds;
  bool _myTeamRequested = false;

  @override
  SquadState build() => SquadState(slots: _emptySlots());

  void setTeamName(String name) {
    state = state.copyWith(teamName: name);
  }

  void setFavouriteTeam(int? teamId) {
    state = state.copyWith(favouriteTeam: teamId);
  }

  /// Attempt to place [player] into the given slot. Returns false (no state
  /// change) if [player]'s own position doesn't match [position], or squad
  /// rules (quota/budget/club limit/duplicate) forbid it.
  bool selectPlayer(Position position, int slotIndex, Player player) {
    if (player.position != position) return false;

    final current = state.slots[position]![slotIndex];
    if (current?.id == player.id) return true;
    if (!state.canAdd(player, replacing: current)) return false;

    final slots = {
      for (final entry in state.slots.entries)
        entry.key: List<Player?>.from(entry.value),
    };
    slots[position]![slotIndex] = player;
    state = state.copyWith(slots: slots);
    return true;
  }

  void removePlayer(Position position, int slotIndex) {
    final slots = {
      for (final entry in state.slots.entries)
        entry.key: List<Player?>.from(entry.value),
    };
    slots[position]![slotIndex] = null;
    state = state.copyWith(slots: slots);
  }

  /// Clear all selected players, leaving team name and favourite club as-is.
  void resetSelection() {
    state = state.copyWith(slots: _emptySlots());
  }

  /// Register the current squad (team name, favourite club, 15 picks) with
  /// FPL via the backend's `/team/create`. Returns the new entry ID on
  /// success, or null (with [SquadState.error] set) on failure.
  Future<int?> confirmSquad(String sessionId) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final picks = state.slots.values
          .expand((list) => list)
          .whereType<Player>()
          .map((p) => {'element': p.id, 'purchase_price': p.nowCost})
          .toList();

      final entryId = await _teamService.createTeam(
        teamName: state.teamName.isEmpty ? 'My Team' : state.teamName,
        favouriteTeam: state.favouriteTeam,
        picks: picks,
        sessionId: sessionId,
      );

      await ref.read(authNotifierProvider.notifier).setEntryId(entryId);
      state = state.copyWith(isLoading: false);
      return entryId;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Fetch the user's existing FPL squad (for entrants who already have a
  /// team) via the backend's my-team proxy. Only runs once per app session;
  /// resolved into [slots] as soon as bootstrap's player list is ready (see
  /// [resolvePendingPicks]).
  Future<void> loadMyTeam(String sessionId) async {
    if (_myTeamRequested) return;
    _myTeamRequested = true;

    state = state.copyWith(isLoading: true, error: null);
    try {
      final myTeam = await _teamService.getMyTeam(sessionId);
      final picks = (myTeam['picks'] as List<dynamic>? ?? const [])
          .map((p) => (p as Map<String, dynamic>)['element'] as int)
          .toList();

      _pendingPickIds = picks;
      state = state.copyWith(isLoading: false);
      resolvePendingPicks(ref.read(bootstrapNotifierProvider).players);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Resolves IDs fetched by [loadMyTeam] into [slots] once the bootstrap
  /// player list is available. No-op if there's nothing pending yet.
  void resolvePendingPicks(List<Player> allPlayers) {
    final ids = _pendingPickIds;
    if (ids == null || allPlayers.isEmpty) return;

    state = state.copyWith(slots: _slotsFromIds(ids, allPlayers));
    _pendingPickIds = null;
  }

  /// Fill the squad via FPL's official auto-picker, proxied through the
  /// backend. Overwrites any current selections.
  Future<void> autoSelect(String sessionId) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final ids = await _teamService.autopick(
        teamName: state.teamName.isEmpty ? 'My Team' : state.teamName,
        favouriteTeam: state.favouriteTeam,
        sessionId: sessionId,
      );

      final allPlayers = ref.read(bootstrapNotifierProvider).players;
      state = state.copyWith(
        slots: _slotsFromIds(ids, allPlayers),
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Map<Position, List<Player?>> _slotsFromIds(
    List<int> ids,
    List<Player> allPlayers,
  ) {
    final byId = {for (final p in allPlayers) p.id: p};
    final slots = _emptySlots();
    for (final id in ids) {
      final player = byId[id];
      if (player == null) continue;
      final list = slots[player.position]!;
      final emptyIndex = list.indexWhere((p) => p == null);
      if (emptyIndex != -1) list[emptyIndex] = player;
    }
    return slots;
  }

  void clearError() {
    state = state.copyWith(error: null);
  }
}
