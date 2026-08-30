import 'package:flutter/material.dart';
import '../models/player_models.dart';
import '../models/squad_pick_models.dart';
import 'pitch_background.dart';
import 'player_slot_chip.dart';

/// Whether the pitch view shows plain squad chips (My Team) or per-player
/// live points plus a total badge beside the GK (Points).
enum PitchDisplayMode { squad, points }

/// Read-only starting-XI + bench pitch, shared by the My Team and Points
/// tabs on the home screen. FPL's own `/my-team/` payload already decides
/// who's starting (pick `position` 1-11) and who's on the bench (12-15,
/// with 12 always the substitute keeper) - this just renders that.
class SquadPitchView extends StatelessWidget {
  final List<SquadPick> picks;
  final List<Player> allPlayers;
  final PitchDisplayMode mode;
  final Map<int, int> livePointsByElement;
  final int totalPoints;

  /// False if the entry was created after the current gameweek's deadline,
  /// so it hasn't earned any points yet - only meaningful in Points mode.
  final bool hasPlayedCurrentGameweek;

  const SquadPitchView({
    super.key,
    required this.picks,
    required this.allPlayers,
    required this.mode,
    this.livePointsByElement = const {},
    this.totalPoints = 0,
    this.hasPlayedCurrentGameweek = true,
  });

  @override
  Widget build(BuildContext context) {
    if (picks.isEmpty) {
      return const Center(
        child: Text('No team yet.', style: TextStyle(color: Colors.white)),
      );
    }

    if (mode == PitchDisplayMode.points && !hasPlayedCurrentGameweek) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'No Points earned yet.\nPoints will show up in the next gameweek.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 16),
          ),
        ),
      );
    }

    final byId = {for (final p in allPlayers) p.id: p};
    final starters = picks.where((p) => p.isStarter).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
    final bench = picks.where((p) => !p.isStarter).toList()
      ..sort((a, b) => a.position.compareTo(b.position));

    final startersByPosition = <Position, List<SquadPick>>{
      for (final position in Position.values) position: [],
    };
    for (final pick in starters) {
      final player = byId[pick.element];
      if (player == null) continue;
      startersByPosition[player.position]!.add(pick);
    }

    return SingleChildScrollView(
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 0.9,
            child: Stack(
              children: [
                const Positioned.fill(child: PitchBackground()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // Each chip is a jersey (width / 0.85 aspect ratio) plus
                      // a 4px gap and two 18px label bars; shrink the chip
                      // width so 4 rows always fit the available height,
                      // capped at the default 68 for larger screens.
                      final rowHeight = constraints.maxHeight / 4;
                      final chipWidth = ((rowHeight - 40) * 0.85).clamp(
                        40.0,
                        68.0,
                      );
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (final position in Position.values)
                            Flexible(
                              flex: 1,
                              child: _pickRow(
                                context,
                                startersByPosition[position]!,
                                byId,
                                showTotalBadge:
                                    mode == PitchDisplayMode.points &&
                                    position == Position.gkp,
                                chipWidth: chipWidth,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            color: Colors.green.shade900,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Substitutes',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 8),
                _pickRow(context, bench, byId, showTotalBadge: false),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pickRow(
    BuildContext context,
    List<SquadPick> rowPicks,
    Map<int, Player> byId, {
    required bool showTotalBadge,
    double chipWidth = 68,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final pick in rowPicks)
          SizedBox(
            width: chipWidth,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                PlayerSlotChip(
                  player: byId[pick.element],
                  onTap: () {},
                  captainBadge: pick.isCaptain
                      ? 'C'
                      : pick.isViceCaptain
                      ? 'V'
                      : null,
                  bottomLabelOverride: mode == PitchDisplayMode.points
                      ? '${_pointsFor(pick)} pts'
                      : null,
                ),
                if (showTotalBadge && pick == rowPicks.first)
                  Positioned(
                    top: 8,
                    right: -60,
                    child: _TotalPointsBadge(points: totalPoints),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  int _pointsFor(SquadPick pick) =>
      (livePointsByElement[pick.element] ?? 0) * pick.multiplier;
}

class _TotalPointsBadge extends StatelessWidget {
  final int points;

  const _TotalPointsBadge({required this.points});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.amber,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
      ),
      child: Text(
        '$points pts',
        style: const TextStyle(
          color: Colors.black,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }
}
