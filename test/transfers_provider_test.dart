import 'package:flutter_test/flutter_test.dart';

import 'package:fpl_manager/models/player_models.dart';
import 'package:fpl_manager/providers/transfers_provider.dart';

Player _player({
  required int id,
  required String webName,
  int elementType = 1,
  int team = 1,
  int nowCost = 50,
}) {
  return Player(
    id: id,
    webName: webName,
    firstName: '',
    secondName: webName,
    elementType: elementType,
    team: team,
    nowCost: nowCost,
    totalPoints: 0,
    pointsPerGame: 0,
    form: 0,
    selectedByPercent: 0,
  );
}

/// A fully-seeded working squad matching FPL's 2-5-5-3 shape, every player
/// from a distinct club so club-limit tests can be controlled independently.
Map<Position, List<Player?>> _fullSquad() {
  return {
    Position.gkp: [_player(id: 1, webName: 'GK1', elementType: 1, team: 1, nowCost: 50)],
    Position.def: [
      for (var i = 0; i < 5; i++)
        _player(id: 10 + i, webName: 'DF$i', elementType: 2, team: 10 + i, nowCost: 50),
    ],
    Position.mid: [
      for (var i = 0; i < 5; i++)
        _player(id: 20 + i, webName: 'MD$i', elementType: 3, team: 20 + i, nowCost: 50),
    ],
    Position.fwd: [
      _player(id: 30, webName: 'FW0', elementType: 4, team: 30, nowCost: 50),
      _player(id: 31, webName: 'FW1', elementType: 4, team: 31, nowCost: 50),
      _player(id: 32, webName: 'FW2', elementType: 4, team: 32, nowCost: 50),
    ],
  };
}

void main() {
  group('TransfersState core math', () {
    test('costPoints is 0 within the free-transfer allowance', () {
      const state = TransfersState(originalFreeTransfers: 2);
      expect(state.freeTransfersRemaining, 2);
      expect(state.costPoints, 0);
    });

    test('costPoints is -4 for each transfer beyond the free allowance', () {
      final a = _player(id: 1, webName: 'A', elementType: 3, team: 1);
      final b = _player(id: 2, webName: 'B', elementType: 3, team: 2);
      final c = _player(id: 3, webName: 'C', elementType: 3, team: 3);
      final d = _player(id: 4, webName: 'D', elementType: 3, team: 4);
      final state = TransfersState(
        originalFreeTransfers: 2,
        pending: [
          PendingTransfer(out: a, incoming: b),
          PendingTransfer(out: b, incoming: c),
          PendingTransfer(out: c, incoming: d),
          PendingTransfer(out: d, incoming: a),
        ],
      );
      expect(state.transfersMade, 4);
      expect(state.costPoints, -8); // (4 - 2) * 4
      expect(state.freeTransfersRemaining, 0);
    });

    test('bank = £100m minus squad value', () {
      final q = _fullSquad();
      final all = q.values.expand((x) => x).whereType<Player>().toList();
      final total50p = all.length; // 15 players @ £5.0m each
      final state = TransfersState(
        slots: q,
        originalFreeTransfers: 1,
      );
      expect(state.squadValue, total50p * 5.0);
      expect(state.bank, 100.0 - total50p * 5.0);
    });

    test('squad value + bank use purchase price, not current market value', () {
      final q = _fullSquad();
      // The market has risen on every player, so their nowCost (current
      // value) is now higher than the £5.0m we originally paid.
      q.updateAll((pos, list) => [
            for (final p in list)
              if (p != null) _player(
                    id: p.id,
                    webName: p.webName,
                    elementType: p.elementType,
                    team: p.team,
                    nowCost: 80, // current market value £8.0m
                  )
              else null,
          ]);
      final count = q.values.expand((x) => x).whereType<Player>().length;
      // We paid £5.0m (50 tenths) for all of them when we bought them.
      final purchasePriceByElement = {
        for (final p in q.values.expand((x) => x).whereType<Player>())
          p.id: 50,
      };
      final state = TransfersState(
        slots: q,
        originalFreeTransfers: 1,
        purchasePriceByElement: purchasePriceByElement,
      );
      // Market value is £8.0m × count, but bank is computed from purchase
      // value: £5.0m × count (so a price rise doesn't inflate our bank).
      expect(state.squadValue, count * 5.0);
      expect(state.bank, 100.0 - count * 5.0);
    });

    test('canSwap rejects position mismatch, self, duplicate, budget & club limit', () {
      final q = _fullSquad();
      final state = TransfersState(slots: q, originalFreeTransfers: 2);
      final outMid = q[Position.mid]![0]!;
      final aGk = q[Position.gkp]![0]!;

      // Position mismatch (GK for a MID).
      expect(state.canSwap(outMid, aGk), isFalse);
      // Self-swap.
      expect(state.canSwap(outMid, outMid), isFalse);
      // Duplicate: a different object already in the squad (id 21 = mid[1]).
      final dup = _player(id: 21, webName: 'Dup', elementType: 3, team: 99);
      expect(state.canSwap(outMid, dup), isFalse);
      // Same club as outgoing is allowed (still one club limit slot used).
      final sameClubNew = _player(id: 200, webName: 'SameClub', elementType: 3, team: outMid.team, nowCost: 50);
      expect(state.canSwap(outMid, sameClubNew), isTrue);
    });

    test('canSwap enforces the £100m budget', () {
      final q = _fullSquad();
      final state = TransfersState(slots: q, originalFreeTransfers: 2);
      final outMid = q[Position.mid]![0]!; // £5.0m, squad already at £75.0m
      // Swapping in an £80m MID is impossible.
      final tooDear = _player(id: 300, webName: 'HaalandLike', elementType: 3, team: 100, nowCost: 800);
      expect(state.canSwap(outMid, tooDear), isFalse);
      // A modestly-priced MID is fine.
      final cheap = _player(id: 300, webName: 'Cheap', elementType: 3, team: 100, nowCost: 45);
      expect(state.canSwap(outMid, cheap), isTrue);
    });

    test('canSwap enforces the 3-per-club limit', () {
      final q = _fullSquad();
      // Put three players from team 50 across the squad.
      final q2 = {
        Position.gkp: q[Position.gkp]!,
        Position.def: q[Position.def]!,
        Position.mid: [
          _player(id: 100, webName: 'T50a', elementType: 3, team: 50, nowCost: 50),
          _player(id: 101, webName: 'T50b', elementType: 3, team: 50, nowCost: 50),
          _player(id: 102, webName: 'T50c', elementType: 3, team: 50, nowCost: 50),
          _player(id: 103, webName: 'M', elementType: 3, team: 61, nowCost: 50),
          _player(id: 104, webName: 'M2', elementType: 3, team: 62, nowCost: 50),
        ],
        Position.fwd: q[Position.fwd]!,
      };
      final state2 = TransfersState(slots: q2, originalFreeTransfers: 2);
      final outMw = q2[Position.mid]![3]!; // team 61
      final fourthFrom50 =
          _player(id: 300, webName: 'T50d', elementType: 3, team: 50, nowCost: 50);
      expect(state2.canSwap(outMw, fourthFrom50), isFalse);
    });
  });

  group('sellingPriceByElement / transferItemFor', () {
    test('transferItemFor uses the FPL selling price for the outgoing player', () {
      final out = _player(id: 1, webName: 'Out', elementType: 4, team: 1, nowCost: 100);
      final incoming = _player(id: 2, webName: 'In', elementType: 4, team: 2, nowCost: 80);
      final state = TransfersState(sellingPriceByElement: {1: 95}); // FPL profit-halved
      final item = state.transferItemFor(PendingTransfer(out: out, incoming: incoming));

      expect(item.elementOut, 1);
      expect(item.elementIn, 2);
      // Purchase at market value.
      expect(item.purchasePrice, 80);
      // Sell at FPL's profit-halved price, NOT nowCost (100).
      expect(item.sellingPrice, 95);
    });

    test('transferItemFor falls back to nowCost when selling price unknown', () {
      final out = _player(id: 1, webName: 'Out', elementType: 3, team: 1, nowCost: 100);
      final incoming = _player(id: 2, webName: 'In', elementType: 3, team: 2, nowCost: 80);
      final state = const TransfersState(); // no selling price seeded
      final item = state.transferItemFor(PendingTransfer(out: out, incoming: incoming));
      expect(item.sellingPrice, 100);
    });
  });
}