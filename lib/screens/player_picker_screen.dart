import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/player_models.dart';
import '../providers/bootstrap_provider.dart';
import '../providers/squad_provider.dart';

/// Full player list filtered to [position], with search + club filter.
/// Ineligible players (would break quota/budget/club-limit) are disabled.
/// Pops with the selected [Player] on tap.
class PlayerPickerScreen extends ConsumerStatefulWidget {
  final Position position;
  final Player? currentPlayer;

  const PlayerPickerScreen({
    super.key,
    required this.position,
    this.currentPlayer,
  });

  @override
  ConsumerState<PlayerPickerScreen> createState() => _PlayerPickerScreenState();
}

class _PlayerPickerScreenState extends ConsumerState<PlayerPickerScreen> {
  final _searchController = TextEditingController();
  int? _clubFilter;
  late Position _positionFilter;

  @override
  void initState() {
    super.initState();
    _positionFilter = widget.position;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bootstrap = ref.watch(bootstrapNotifierProvider);
    final squad = ref.watch(squadNotifierProvider);
    final teamsById = {for (final t in bootstrap.teams) t.id: t};

    final query = _searchController.text.trim().toLowerCase();
    final players = bootstrap.players.where((p) {
      if (p.position != _positionFilter) return false;
      if (_clubFilter != null && p.team != _clubFilter) return false;
      if (query.isNotEmpty && !p.webName.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.totalPoints.compareTo(a.totalPoints));

    return Scaffold(
      appBar: AppBar(
        title: Text('Select ${widget.position.name.toUpperCase()}'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search player',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const Divider(height: 16),
          Expanded(
            child: bootstrap.isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: players.length,
                    itemBuilder: (context, index) {
                      final player = players[index];
                      final eligible = squad.canAdd(
                        player,
                        replacing: widget.currentPlayer,
                      );
                      return ListTile(
                        enabled: eligible,
                        title: Text(player.webName),
                        subtitle: Text(
                          '${teamsById[player.team]?.shortName ?? ''} · '
                          '${player.totalPoints} pts',
                        ),
                        trailing: Text(
                          '£${player.priceInPounds.toStringAsFixed(1)}m',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        onTap: eligible ? () => context.pop(player) : null,
                      );
                    },
                  ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<Position>(
                      initialValue: _positionFilter,
                      decoration: const InputDecoration(
                        labelText: 'Filter by position',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: Position.values
                          .map((pos) => DropdownMenuItem<Position>(
                                value: pos,
                                child: Text(pos.name.toUpperCase()),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _positionFilter = value);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int?>(
                      initialValue: _clubFilter,
                      decoration: const InputDecoration(
                        labelText: 'Filter by club',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('All clubs')),
                        ...bootstrap.teams.map(
                          (t) => DropdownMenuItem<int?>(value: t.id, child: Text(t.name)),
                        ),
                      ],
                      onChanged: (value) => setState(() => _clubFilter = value),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
