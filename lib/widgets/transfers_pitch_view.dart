import 'package:flutter/material.dart';
import '../models/player_models.dart';
import 'pitch_background.dart';
import 'player_slot_chip.dart';

/// Transfers pitch: the working 15-man squad laid out in FPL position groups
/// (2 GKs, 5 DEFs, 5 MIDs, 3 FWDs) from top to bottom. Each chip shows the
/// player's current market value. Tapping a player invokes [onPlayerTap],
/// letting the caller move into a replacement-picker flow.
class TransfersPitchView extends StatelessWidget {
  final Map<Position, List<Player?>> slots;

  /// Called when a slot containing a player is tapped.
  final void Function(Player player) onPlayerTap;

  /// The player currently selected for a potential swap-out (highlighted).
  final Player? selected;

  /// Price in £m to show on each player card, keyed by element id. When
  /// provided, used instead of the player's current market value — so a price
  /// rise on an owned player isn't reflected as a card value.
  final Map<int, double>? priceByElement;

  const TransfersPitchView({
    super.key,
    required this.slots,
    required this.onPlayerTap,
    this.selected,
    this.priceByElement,
  });

  @override
  Widget build(BuildContext context) {
    final hasAny = slots.values.expand((l) => l).any((p) => p != null);
    if (!hasAny) {
      return const Center(
        child: Text('No team yet.', style: TextStyle(color: Colors.white)),
      );
    }

    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Colors.green.shade900,
      child: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              children: [
                AspectRatio(
                  aspectRatio: 0.70,
                  child: Stack(
                    children: [
                      const Positioned.fill(child: PitchBackground()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final rowHeight = constraints.maxHeight / 4;
                            final chipWidth = ((rowHeight - 40) * 0.85).clamp(
                              40.0,
                              68.0,
                            );
                            return Column(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceEvenly,
                              children: [
                                for (final position in Position.values)
                                  Flexible(
                                    flex: 1,
                                    child: _positionRow(
                                      position,
                                      chipWidth,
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
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _positionRow(Position position, double chipWidth) {
    final rowPicks = slots[position] ?? const [];
    bool isSelected(Player? p) => p != null && selected?.id == p.id;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final player in rowPicks)
          GestureDetector(
            onTap: player != null ? () => onPlayerTap(player) : null,
            child: SizedBox(
              width: chipWidth,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                decoration: BoxDecoration(
                  border: isSelected(player)
                      ? Border.all(color: Colors.amber, width: 2)
                      : null,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  children: [
                    PlayerSlotChip(
                      player: player,
                      onTap: () {},
                      bottomLabelOverride: switch (player) {
                        final p? when priceByElement?.containsKey(p.id) == true =>
                          '£${priceByElement![p.id]!.toStringAsFixed(1)}m',
                        _ => null,
                      },
                    ),
                    SizedBox(
                      height: 6,
                      child: isSelected(player)
                          ? const Text(
                              'OUT',
                              style: TextStyle(
                                color: Colors.amber,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}