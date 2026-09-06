import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/fixture_models.dart';
import '../models/player_models.dart';
import '../providers/auth_provider.dart';
import '../providers/bootstrap_provider.dart';
import '../providers/fixtures_provider.dart';

/// The "Fixtures" bottom-nav tab: the current gameweek's fixtures with each
/// kickoff time converted to the device's local timezone (e.g. IST).
class FixturesTab extends ConsumerWidget {
  const FixturesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fixtures = ref.watch(fixturesNotifierProvider);
    final bootstrap = ref.watch(bootstrapNotifierProvider);
    final sessionId = ref.watch(authNotifierProvider).sessionId;

    if (sessionId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(fixturesNotifierProvider.notifier).loadCurrent();
      });
    }

    final teamsById = {for (final t in bootstrap.teams) t.id: t};
    final currentEvent = bootstrap.currentEvent;

    return Scaffold(
      appBar: AppBar(
        title: Text(currentEvent != null ? 'GW ${currentEvent.id} Fixtures' : 'Fixtures'),
      ),
      body: fixtures.isLoading
          ? const Center(child: CircularProgressIndicator())
          : fixtures.error != null && fixtures.currentFixtures.isEmpty
              ? Center(child: Text('Failed to load fixtures: ${fixtures.error}'))
              : fixtures.currentFixtures.isEmpty
                  ? const Center(child: Text('No fixtures yet.'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: fixtures.currentFixtures.length,
                      itemBuilder: (context, index) {
                        final fixture = fixtures.currentFixtures[index];
                        return _FixtureTile(
                          fixture: fixture,
                          home: teamsById[fixture.teamH],
                          away: teamsById[fixture.teamA],
                        );
                      },
                    ),
    );
  }
}

class _FixtureTile extends StatelessWidget {
  final Fixture fixture;
  final FplTeam? home;
  final FplTeam? away;

  const _FixtureTile({required this.fixture, this.home, this.away});

  @override
  Widget build(BuildContext context) {
    final kickoff = fixture.kickoffTime?.toLocal();
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kickoff != null ? _formatDate(kickoff) : 'Date TBC',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    kickoff != null ? _formatTime(kickoff) : '',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(home?.shortName ?? 'H', textAlign: TextAlign.end),
                  const Text(' vs '),
                  Text(away?.shortName ?? 'A'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime local) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${weekdays[local.weekday - 1]} ${local.day} ${months[local.month - 1]}';
  }

  String _formatTime(DateTime local) {
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final offset = local.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final ah = offset.inHours.abs().toString().padLeft(2, '0');
    final am = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return '$hh:$mm GMT$sign$ah:$am';
  }
}