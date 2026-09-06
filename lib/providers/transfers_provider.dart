import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/player_models.dart';
import '../services/team_service.dart';
import 'bootstrap_provider.dart';
import 'my_team_provider.dart';

/// Number of slots per position, per FPL's 2025/26 squad rules.
const Map<Position, int> transferSquadQuota = {
  Position.gkp: 2,
  Position.def: 5,
  Position.mid: 5,
  Position.fwd: 3,
};

/// Squad budget cap, in tenths of £1m (£100.0m), matching `now_cost`.
const int transferSquadBudget = 1000;

/// Max players allowed from a single club.
const int transferMaxPerClub = 3;

/// Points deducted per transfer beyond the free-transfers allowance.
const int transferCostPerExtra = 4;

/// One pending player-out / player-in swap in the working squad.
class PendingTransfer {
  final Player out;
  final Player incoming;

  const PendingTransfer({required this.out, required this.incoming});

  double get priceChange => incoming.priceInPounds - out.priceInPounds;
}

Map<Position, List<Player?>> _transferEmptySlots() => {
      for (final entry in transferSquadQuota.entries)
        entry.key: List<Player?>.filled(entry.value, null),
    };

class TransfersState {
  final Map<Position, List<Player?>> slots;
  final List<PendingTransfer> pending;

  /// Free transfers available when the tab was loaded (from my-team payload).
  final int originalFreeTransfers;

  /// Selling price (in tenths of £1m) FPL reports for each owned pick, keyed
  /// by element id. Used to price an outgoing player correctly — FPL already
  /// applies its profit-halving rule to this value, so it must not be derived
  /// from the current market price.
  final Map<int, int> sellingPriceByElement;

  /// Price (in tenths of £1m) the squad paid to acquire each player, keyed by
  /// element id. Seeded from the my-team picks' `purchase_price`, and set to
  /// the incoming player's price at swap time. Used for player-card values and
  /// the squad-value / bank math, so a price rise on an already-owned player
  /// doesn't inflate our bank.
  final Map<int, int> purchasePriceByElement;

  final bool isLoading;
  final String? error;

  const TransfersState({
    this.slots = const {},
    this.pending = const [],
    this.originalFreeTransfers = 0,
    this.sellingPriceByElement = const {},
    this.purchasePriceByElement = const {},
    this.isLoading = false,
    this.error,
  });

  static const _unset = Object();

  TransfersState copyWith({
    Map<Position, List<Player?>>? slots,
    List<PendingTransfer>? pending,
    int? originalFreeTransfers,
    Map<int, int>? sellingPriceByElement,
    Map<int, int>? purchasePriceByElement,
    bool? isLoading,
    Object? error = _unset,
  }) {
    return TransfersState(
      slots: slots ?? this.slots,
      pending: pending ?? this.pending,
      originalFreeTransfers:
          originalFreeTransfers ?? this.originalFreeTransfers,
      sellingPriceByElement:
          sellingPriceByElement ?? this.sellingPriceByElement,
      purchasePriceByElement:
          purchasePriceByElement ?? this.purchasePriceByElement,
      isLoading: isLoading ?? this.isLoading,
      error: error == _unset ? this.error : error as String?,
    );
  }

  /// Selling price to use for [element] (tenths of £1m). Falls back to 0 so
  /// callers decide how to handle an unknown/un-seeded player.
  int sellingPriceFor(int element) => sellingPriceByElement[element] ?? 0;

  /// What the squad paid to acquire [element] (tenths of £1m). Falls back to
  /// 0 when unknown.
  int purchasePriceFor(int element) => purchasePriceByElement[element] ?? 0;

  /// Price used for a player's card and budget math: what we paid (purchase
  /// price), falling back to current market value when unknown.
  double pricePaidInPounds(Player p) =>
      (purchasePriceByElement[p.id] ?? p.nowCost) / 10;

  /// Build the backend [TransferItem] for one pending swap. Buying a player
  /// costs the current market price; selling FPL's profit-halved selling
  /// price for the outgoing player, falling back to current cost only if we
  /// never seeded one (e.g. unknown element).
  TransferItem transferItemFor(PendingTransfer t) => TransferItem(
        elementIn: t.incoming.id,
        elementOut: t.out.id,
        purchasePrice: t.incoming.nowCost,
        sellingPrice: sellingPriceFor(t.out.id) != 0
            ? sellingPriceFor(t.out.id)
            : t.out.nowCost,
      );

  /// Number of player-swaps made so far.
  int get transfersMade => pending.length;

  /// Free transfers remaining = original allowance − transfers made.
  int get freeTransfersRemaining =>
      (originalFreeTransfers - transfersMade).clamp(0, originalFreeTransfers);

  /// Points cost: -4 for every transfer beyond the free allowance.
  int get costPoints {
    final over = transfersMade - originalFreeTransfers;
    return over > 0 ? -over * transferCostPerExtra : 0;
  }

  /// Current working squad total value in £m, using what we paid for each
  /// player (purchase price) rather than current market value.
  double get squadValue {
    double sum = 0;
    for (final list in slots.values) {
      for (final p in list) {
        if (p != null) sum += pricePaidInPounds(p);
      }
    }
    return sum;
  }

  /// Money in the bank = £100m budget − current squad value.
  double get bank => 100.0 - squadValue;

  int clubCount(int teamId) => slots.values
      .expand((list) => list)
      .whereType<Player>()
      .where((p) => p.team == teamId)
      .length;

  /// Whether [incoming] can replace [outgoing] without breaking squad rules
  /// (same position, no duplicate, budget, club limit).
  bool canSwap(Player? outgoing, Player incoming) {
    if (outgoing == null) return false;
    if (outgoing.id == incoming.id) return false;
    if (incoming.position != outgoing.position) return false;

    // No duplicate across the working squad.
    final alreadyOwned = slots.values
        .expand((list) => list)
        .whereType<Player>()
        .any((p) => p.id == incoming.id);
    if (alreadyOwned) return false;

    final spentWithoutOut = squadValue - pricePaidInPounds(outgoing);
    if (spentWithoutOut + incoming.priceInPounds > transferSquadBudget / 10) {
      return false;
    }

    final clubCountWithoutOut = clubCount(incoming.team) -
        (outgoing.team == incoming.team ? 1 : 0);
    if (clubCountWithoutOut + 1 > transferMaxPerClub) return false;

    return true;
  }
}

final transfersNotifierProvider =
    NotifierProvider<TransfersNotifier, TransfersState>(TransfersNotifier.new);

class TransfersNotifier extends Notifier<TransfersState> {
  final TeamService _teamService = TeamService();

  /// Guards re-seeding from a my-team state we've already consumed into the
  /// working squad (so applyTransfer/undo edits aren't clobbered).
  bool _seeded = false;

  @override
  TransfersState build() {
    // Re-actively seed the working squad the moment my-team finishes loading,
    // and re-seed after confirm invalidates my-team. This fixes the race where
    // both providers fire in the same post-frame callback.
    ref.listen<MyTeamState>(myTeamNotifierProvider, (prev, next) {
      _seedFromMyTeam(next);
    });
    // Bootstrap may resolve after my-team; retry once it does too.
    ref.listen<BootstrapState>(bootstrapNotifierProvider, (prev, next) {
      _seedFromMyTeam(ref.read(myTeamNotifierProvider));
    });

    // If my-team already resolved before this provider was first built, seed
    // on the next microtask (ref.listen only fires on *changes*).
    Future.microtask(() {
      _seedFromMyTeam(ref.read(myTeamNotifierProvider));
    });

    return TransfersState(slots: _transferEmptySlots(), isLoading: true);
  }

  /// Seed the working slots / free transfers / selling prices from [myTeam].
  /// Only runs when my-team is loaded (has picks) and bootstrap is ready,
  /// unless [force] is set (used by [reset] to restore the original squad).
  void _seedFromMyTeam(MyTeamState myTeam, {bool force = false}) {
    if (_seeded && !force) return;

    final byId = {
      for (final p in ref.read(bootstrapNotifierProvider).players) p.id: p,
    };
    if (byId.isEmpty || myTeam.picks.isEmpty) {
      // Not ready yet - don't mark as seeded.
      return;
    }
    _seeded = true;

    final pickIds = [for (final p in myTeam.picks) p.element];
    final sellingByElement = {
      for (final p in myTeam.picks) p.element: p.sellingPrice,
    };
    final purchaseByElement = {
      for (final p in myTeam.picks) p.element: p.purchasePrice,
    };

    state = state.copyWith(
      slots: _slotsFromIds(pickIds, byId),
      originalFreeTransfers: myTeam.freeTransfers,
      sellingPriceByElement: sellingByElement,
      purchasePriceByElement: purchaseByElement,
      isLoading: false,
      error: null,
    );
  }

  /// Public entry point kept for the tab: ensures my-team is loading. The
  /// actual seeding happens reactively via the listener above, so this only
  /// kicks off the fetch (and opportunistically seeds if already resolved).
  Future<void> load(String sessionId) async {
    await ref.read(myTeamNotifierProvider.notifier).load(sessionId);
    _seedFromMyTeam(ref.read(myTeamNotifierProvider));
  }

  /// Attempt to swap [outgoing] for [incoming] in the working squad.
  /// Returns false (no change) if swap rules forbids it.
  bool applyTransfer(Player outgoing, Player incoming) {
    if (!state.canSwap(outgoing, incoming)) return false;

    final slots = {
      for (final entry in state.slots.entries)
        entry.key: List<Player?>.from(entry.value),
    };
    // Replace the first slot holding `outgoing`.
    for (final entry in slots.entries) {
      final list = entry.value;
      final idx = list.indexWhere((p) => p?.id == outgoing.id);
      if (idx != -1) {
        list[idx] = incoming;
        break;
      }
    }

    state = state.copyWith(
      slots: slots,
      purchasePriceByElement: {
        ...state.purchasePriceByElement,
        incoming.id: incoming.nowCost,
      },
      pending: [
        ...state.pending,
        PendingTransfer(out: outgoing, incoming: incoming),
      ],
    );
    return true;
  }

  /// Undo the most recent pending transfer.
  void undo() {
    if (state.pending.isEmpty) return;
    final last = state.pending.last;
    final slots = {
      for (final entry in state.slots.entries)
        entry.key: List<Player?>.from(entry.value),
    };
    for (final entry in slots.entries) {
      final list = entry.value;
      final idx = list.indexWhere((p) => p?.id == last.incoming.id);
      if (idx != -1) {
        list[idx] = last.out;
        break;
      }
    }
    state = state.copyWith(
      slots: slots,
      purchasePriceByElement: _without(state.purchasePriceByElement, last.incoming.id),
      pending: state.pending.sublist(0, state.pending.length - 1),
    );
  }

  /// Revert all pending transfers.
  void reset() {
    // Re-seed from the original picks, bypassing the already-seeded guard.
    _seedFromMyTeam(ref.read(myTeamNotifierProvider), force: true);
  }

  /// Submit all pending transfers to FPL via the backend. Returns true on
  /// success.
  Future<bool> confirm(String sessionId) async {
    final pending = state.pending;
    if (pending.isEmpty) return true;

    state = state.copyWith(isLoading: true, error: null);
    try {
      final transfers = [for (final t in pending) state.transferItemFor(t)];
      await _teamService.makeTransfers(
        transfers: transfers,
        sessionId: sessionId,
      );
      // Transfers went through: reset so a fresh my-team load re-seeds with
      // the new squad (the tab invalidates my-team after a successful submit).
      _seeded = false;
      state = state.copyWith(
        pending: const [],
        slots: _transferEmptySlots(),
        sellingPriceByElement: const {},
        purchasePriceByElement: const {},
        originalFreeTransfers: 0,
        isLoading: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Map<Position, List<Player?>> _slotsFromIds(
    List<int> ids,
    Map<int, Player> byId,
  ) {
    final slots = _transferEmptySlots();
    for (final id in ids) {
      final player = byId[id];
      if (player == null) continue;
      final list = slots[player.position]!;
      final emptyIndex = list.indexWhere((p) => p == null);
      if (emptyIndex != -1) list[emptyIndex] = player;
    }
    return slots;
  }

  /// A copy of [map] with [key] removed.
  Map<int, int> _without(Map<int, int> map, int key) {
    if (!map.containsKey(key)) return map;
    final copy = {...map}..remove(key);
    return copy;
  }
}