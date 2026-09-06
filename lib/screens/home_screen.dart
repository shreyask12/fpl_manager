import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';
import '../providers/bootstrap_provider.dart';
import '../providers/fixtures_provider.dart';
import '../providers/my_team_provider.dart';
import '../providers/transfers_provider.dart';
import '../screens/fixtures_tab.dart';
import '../screens/transfers_tab.dart';
import '../widgets/squad_pitch_view.dart';

/// Root screen after login: bottom nav bar with Home, Leagues, Fixtures, and
/// More tabs. Home hosts the "My Team"/"Points"/"Transfers" pitch views; the
/// rest are placeholders until built out.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  static const _pages = [
    _HomeTab(),
    _PlaceholderTab(title: 'Leagues', icon: Icons.emoji_events_outlined),
    FixturesTab(),
    _PlaceholderTab(title: 'More', icon: Icons.more_horiz),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.emoji_events_outlined),
            label: 'Leagues',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            label: 'Fixtures',
          ),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }
}

/// "Home" tab: "My Team", "Points", and "Transfers" sub-tabs. My Team and
/// Points render the starting-XI/bench pitch from the backend's `/team/my-team`
/// payload; Transfers renders the working-squad transfer panel.
class _HomeTab extends ConsumerStatefulWidget {
  const _HomeTab();

  @override
  ConsumerState<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<_HomeTab> {
  int _subTabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final bootstrap = ref.watch(bootstrapNotifierProvider);
    final myTeam = ref.watch(myTeamNotifierProvider);
    final fixtures = ref.watch(fixturesNotifierProvider);
    final transfers = ref.watch(transfersNotifierProvider);
    final sessionId = ref.watch(authNotifierProvider).sessionId;

    if (sessionId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(myTeamNotifierProvider.notifier).load(sessionId);
        ref.read(fixturesNotifierProvider.notifier).load();
      });
    }

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('FPL Manager'),
          actions: [
            if (_subTabIndex == 2) ...[
              // Transfer-panel actions (only when the Transfers sub-tab is
              // active).
              if (transfers.pending.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.undo),
                  tooltip: 'Undo last transfer',
                  onPressed: () =>
                      ref.read(transfersNotifierProvider.notifier).undo(),
                ),
              if (transfers.pending.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Reset all',
                  onPressed: () =>
                      ref.read(transfersNotifierProvider.notifier).reset(),
                ),
              if (transfers.pending.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.check),
                  tooltip: 'Confirm transfers',
                  onPressed: () => _confirmTransfers(sessionId),
                ),
            ],
            IconButton(
              icon: const Icon(Icons.sports_soccer),
              tooltip: 'Edit Squad',
              onPressed: () => context.push('/squad-selection'),
            ),
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: () => _handleLogout(context, ref),
              tooltip: 'Logout',
            ),
          ],
          bottom: TabBar(
            onTap: (index) => setState(() => _subTabIndex = index),
            tabs: const [
              Tab(text: 'My Team'),
              Tab(text: 'Points'),
              Tab(text: 'Transfers'),
            ],
          ),
        ),
        body: myTeam.isLoading
            ? const Center(child: CircularProgressIndicator())
            : myTeam.error != null
                ? Center(
                    child: Text(
                      'Failed to load team: ${myTeam.error}',
                      textAlign: TextAlign.center,
                    ),
                  )
                : TabBarView(
                    children: [
                      SquadPitchView(
                        picks: myTeam.picks,
                        allPlayers: bootstrap.players,
                        mode: PitchDisplayMode.squad,
                        chipStat: ChipStat.fixture,
                        teams: bootstrap.teams,
                        nextFixtureByTeam: fixtures.nextFixtureByTeam,
                      ),
                      SquadPitchView(
                        picks: myTeam.picks,
                        allPlayers: bootstrap.players,
                        mode: PitchDisplayMode.points,
                        livePointsByElement: myTeam.livePointsByElement,
                        totalPoints: myTeam.totalPoints,
                        hasPlayedCurrentGameweek: myTeam.hasPlayedCurrentGameweek,
                      ),
                      const TransfersTab(),
                    ],
                  ),
      ),
    );
  }

  Future<void> _confirmTransfers(String? sessionId) async {
    if (sessionId == null) return;
    final ok = await ref
        .read(transfersNotifierProvider.notifier)
        .confirm(sessionId);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transfers submitted successfully.')),
      );
      // Refresh the my-team squad to reflect the new picks.
      ref.invalidate(myTeamNotifierProvider);
    } else {
      final err = ref.read(transfersNotifierProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Transfer failed: $err')),
      );
    }
  }

  Future<void> _handleLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await ref.read(authNotifierProvider.notifier).logout();
    }
  }
}

/// Placeholder for tabs not yet implemented.
class _PlaceholderTab extends StatelessWidget {
  final String title;
  final IconData icon;

  const _PlaceholderTab({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: Theme.of(context).disabledColor),
            const SizedBox(height: 12),
            Text(
              'Coming soon',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}