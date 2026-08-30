import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/player_models.dart';
import '../providers/auth_provider.dart';
import '../providers/bootstrap_provider.dart';
import '../providers/squad_provider.dart';
import '../router/app_router.dart';
import '../widgets/pitch_background.dart';
import '../widgets/player_slot_chip.dart';

/// Squad Selection screen: team name + favourite club, a pitch with 15
/// tappable player slots (2 GK / 5 DEF / 5 MID / 3 FWD), auto-select, and a
/// running budget ("bank") readout.
class SquadSelectionScreen extends ConsumerWidget {
  const SquadSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(bootstrapNotifierProvider);
    final squad = ref.watch(squadNotifierProvider);
    final authState = ref.watch(authNotifierProvider);

    // Editing an existing team: pull the current squad from the backend's
    // my-team proxy (no local caching) instead of starting from empty slots.
    final sessionId = authState.sessionId;
    if (authState.entryId != null && sessionId != null) {
      ref.listen(bootstrapNotifierProvider, (previous, next) {
        if (!next.isLoading && next.players.isNotEmpty) {
          ref
              .read(squadNotifierProvider.notifier)
              .resolvePendingPicks(next.players);
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(squadNotifierProvider.notifier).loadMyTeam(sessionId);
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Squad Selection'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () => _handleBack(context, ref),
        ),
        actions: [
          IconButton(
            icon: squad.isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_fix_high),
            tooltip: 'Auto-Select',
            onPressed: squad.isLoading ? null : () => _autoSelect(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          if (squad.error != null)
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.errorContainer,
              padding: const EdgeInsets.all(8),
              child: Text(
                squad.error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: squad.teamName,
                    decoration: const InputDecoration(
                      labelText: 'Team Name',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) =>
                        ref.read(squadNotifierProvider.notifier).setTeamName(value),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    initialValue: squad.favouriteTeam,
                    decoration: const InputDecoration(
                      labelText: 'Favourite club',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: bootstrap.teams
                        .map((t) => DropdownMenuItem<int?>(
                              value: t.id,
                              child: Text(t.name, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (value) => ref
                        .read(squadNotifierProvider.notifier)
                        .setFavouriteTeam(value),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                const Positioned.fill(child: PitchBackground()),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                  child: bootstrap.isLoading
                      ? const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        )
                      : bootstrap.error != null
                          ? Center(
                              child: Text(
                                'Failed to load players: ${bootstrap.error}',
                                style: const TextStyle(color: Colors.white),
                                textAlign: TextAlign.center,
                              ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _slotRow(context, ref, squad, Position.gkp),
                                _slotRow(context, ref, squad, Position.def),
                                _slotRow(context, ref, squad, Position.mid),
                                _slotRow(context, ref, squad, Position.fwd),
                              ],
                            ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            color: Colors.black87,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (squad.hasSelection)
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          squad.isLoading ? null : () => _resetSelection(context, ref),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white70),
                      ),
                      child: const Text('Reset'),
                    ),
                  ),
                if (squad.hasSelection) const SizedBox(width: 16),
                Column(
                  children: [
                    const Text(
                      'BANK',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    Text(
                      '£${squad.budgetRemaining.toStringAsFixed(1)}m',
                      style: TextStyle(
                        color:
                            squad.budgetRemaining < 0 ? Colors.red : Colors.green,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (squad.hasSelection) const SizedBox(width: 16),
                if (squad.hasSelection)
                  Expanded(
                    child: FilledButton(
                      onPressed:
                          squad.isLoading ? null : () => _confirmSquad(context, ref),
                      child: squad.isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Confirm'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _slotRow(
    BuildContext context,
    WidgetRef ref,
    SquadState squad,
    Position position,
  ) {
    final players = squad.slots[position] ?? const [];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: List.generate(players.length, (index) {
        return SizedBox(
          width: 68,
          child: PlayerSlotChip(
            player: players[index],
            onTap: () => _openPicker(context, ref, position, index, players[index]),
            onRemove: () =>
                ref.read(squadNotifierProvider.notifier).removePlayer(position, index),
          ),
        );
      }),
    );
  }

  Future<void> _openPicker(
    BuildContext context,
    WidgetRef ref,
    Position position,
    int slotIndex,
    Player? currentPlayer,
  ) async {
    final selected = await context.push<Player>(
      '/player-picker',
      extra: PlayerPickerArgs(position: position, currentPlayer: currentPlayer),
    );

    if (selected == null || !context.mounted) return;

    if (selected.position != position) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${selected.webName} plays as ${selected.position.name.toUpperCase()}, '
            'not ${position.name.toUpperCase()}.',
          ),
        ),
      );
      return;
    }

    final success = ref
        .read(squadNotifierProvider.notifier)
        .selectPlayer(position, slotIndex, selected);

    if (!success && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cannot add that player - check budget, position quota or club limit (max 3 per club).',
          ),
        ),
      );
    }
  }

  Future<void> _handleBack(BuildContext context, WidgetRef ref) async {
    // No team yet means this screen was reached straight from a fresh
    // login (onboarding); there's nothing meaningful to go "back" to
    // except logging out and returning to the login screen.
    if (ref.read(authNotifierProvider).entryId == null) {
      await ref.read(authNotifierProvider.notifier).logout();
      if (context.mounted) context.go('/login');
    } else if (context.canPop()) {
      context.pop();
    }
  }

  Future<void> _autoSelect(BuildContext context, WidgetRef ref) async {
    final sessionId = ref.read(authNotifierProvider).sessionId;
    if (sessionId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You must be logged in to auto-select.')),
      );
      return;
    }

    await ref.read(squadNotifierProvider.notifier).autoSelect(sessionId);
  }

  void _resetSelection(BuildContext context, WidgetRef ref) {
    ref.read(squadNotifierProvider.notifier).resetSelection();
  }

  Future<void> _confirmSquad(BuildContext context, WidgetRef ref) async {
    final sessionId = ref.read(authNotifierProvider).sessionId;
    if (sessionId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You must be logged in to confirm your squad.')),
      );
      return;
    }

    final squad = ref.read(squadNotifierProvider);

    if (!squad.isComplete) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fill all 15 slots before confirming.')),
      );
      return;
    }

    if (squad.favouriteTeam == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a favourite club before confirming.')),
      );
      return;
    }

    if (squad.budgetRemaining < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Squad value exceeds the £100.0m budget.')),
      );
      return;
    }

    final entryId =
        await ref.read(squadNotifierProvider.notifier).confirmSquad(sessionId);

    if (!context.mounted) return;
    if (entryId != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Team created!')),
      );
      context.go('/home');
    }
  }
}
