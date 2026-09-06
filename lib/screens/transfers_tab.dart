import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/player_models.dart';
import '../providers/auth_provider.dart';
import '../providers/bootstrap_provider.dart';
import '../providers/my_team_provider.dart';
import '../providers/transfers_provider.dart';
import '../widgets/transfers_pitch_view.dart';

/// The "Transfers" panel: shows the full 15-man squad in FPL position groups
/// (2-5-5-3) with purchase values. Tap a player to replace them via a
/// filtered player picker; the running transfer cost (-4 per swap beyond the
/// free allowance) and bank (£100m − squad value) update live. Pending swaps
/// are undone, reset, or submitted from the host screen's app bar.
class TransfersTab extends ConsumerStatefulWidget {
  const TransfersTab({super.key});

  @override
  ConsumerState<TransfersTab> createState() => _TransfersTabState();
}

class _TransfersTabState extends ConsumerState<TransfersTab> {
  Player? _selectedOut;
  Timer? _selectionTimer;

  @override
  void dispose() {
    _selectionTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transfers = ref.watch(transfersNotifierProvider);
    final sessionId = ref.watch(authNotifierProvider).sessionId;

    if (sessionId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Ensure my-team (free transfers + picks) and bootstrap are ready
        // before seeding the working squad.
        ref.read(myTeamNotifierProvider.notifier).load(sessionId);
        ref.read(transfersNotifierProvider.notifier).load(sessionId);
      });
    }

    if (transfers.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (transfers.error != null) {
      return Center(
        child: Text(
          'Failed to load transfers: ${transfers.error}',
          textAlign: TextAlign.center,
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: TransfersPitchView(
            slots: transfers.slots,
            selected: _selectedOut,
            onPlayerTap: _selectOut,
            priceByElement: transfers.purchasePriceByElement.map(
              (id, tenths) => MapEntry(id, tenths / 10),
            ),
          ),
        ),
        _budgetBar(context, transfers),
      ],
    );
  }

  void _selectOut(Player player) {
    _selectionTimer?.cancel();
    setState(() => _selectedOut = player);
    _openPicker(player);
  }

  Future<void> _openPicker(Player outgoing) async {
    final bootstrap = ref.read(bootstrapNotifierProvider);
    final transfersState = ref.read(transfersNotifierProvider);
    final teamsById = {for (final t in bootstrap.teams) t.id: t};

    // Filter eligible replacements: same position, not already owned, within
    // budget and club limit. Show all from that position (cheapest first).
    final candidates = bootstrap.players
        .where((p) => p.position == outgoing.position)
        .where((p) => transfersState.canSwap(outgoing, p))
        .toList()
      ..sort((a, b) => a.nowCost.compareTo(b.nowCost));

    if (candidates.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No eligible replacement found (budget/club limit).'),
          ),
        );
      }
      return;
    }

    final selected = await showModalBottomSheet<Player>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _ReplacementPicker(
        outgoing: outgoing,
        candidates: candidates,
        teamsById: teamsById,
      ),
    );

    if (selected == null || !mounted) {
      return;
    }

    final ok = ref
        .read(transfersNotifierProvider.notifier)
        .applyTransfer(outgoing, selected);
    setState(() => _selectedOut = null);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? '${outgoing.webName} → ${selected.webName}'
              : 'Transfer not allowed.',
        ),
      ),
    );
  }

  Widget _budgetBar(BuildContext context, TransfersState transfers) {
    final deadline = ref.read(bootstrapNotifierProvider).nextEvent?.deadline;
    final nextGw = ref.read(bootstrapNotifierProvider).nextEvent?.id;

    return Container(
      width: double.infinity,
      color: Colors.black87,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _statLine(
                    context,
                    'Free Transfers:',
                    '${transfers.freeTransfersRemaining}',
                  ),
                  const SizedBox(height: 4),
                  _statLine(
                    context,
                    'Cost:',
                    '${transfers.costPoints}pts',
                    valueColor: transfers.costPoints < 0 ? Colors.red : Colors.green,
                  ),
                  const SizedBox(height: 4),
                  _statLine(
                    context,
                    'Bank:',
                    '£${transfers.bank.toStringAsFixed(1)}m',
                    valueColor: transfers.bank < 0 ? Colors.red : Colors.green,
                  ),
                ],
              ),
            ),
            if (deadline != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'GW ${nextGw ?? ''} Deadline',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatDeadlineDate(deadline),
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatDeadlineTime(deadline),
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _statLine(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          TextSpan(
            text: value,
            style: TextStyle(
              color: valueColor ?? Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDeadlineDate(DateTime deadline) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final local = deadline.toLocal();
    return '${weekdays[local.weekday - 1]} ${local.day} ${months[local.month - 1]}';
  }

  String _formatDeadlineTime(DateTime deadline) {
    final local = deadline.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final offset = local.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final ah = offset.inHours.abs().toString().padLeft(2, '0');
    final am = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return '$hh:$mm GMT$sign$ah:$am';
  }
}

/// Bottom-sheet list of eligible replacement players for an outgoing player.
class _ReplacementPicker extends StatefulWidget {
  final Player outgoing;
  final List<Player> candidates;
  final Map<int, FplTeam> teamsById;

  const _ReplacementPicker({
    required this.outgoing,
    required this.candidates,
    required this.teamsById,
  });

  @override
  State<_ReplacementPicker> createState() => _ReplacementPickerState();
}

class _ReplacementPickerState extends State<_ReplacementPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final list = widget.candidates
        .where((p) => query.isEmpty || p.webName.toLowerCase().contains(query))
        .toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.9,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    'Replace ${widget.outgoing.webName}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    autofocus: false,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search player',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${widget.outgoing.webName} '
                      'is ${widget.outgoing.position.name.toUpperCase()} · '
                      '£${widget.outgoing.priceInPounds.toStringAsFixed(1)}m',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final player = list[index];
                  final team = widget.teamsById[player.team];
                  return ListTile(
                    title: Text(player.webName),
                    subtitle: Text(
                      '${team?.shortName ?? ''} · ${player.totalPoints} pts',
                    ),
                    trailing: Text(
                      '£${player.priceInPounds.toStringAsFixed(1)}m',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onTap: () => Navigator.of(context).pop(player),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}