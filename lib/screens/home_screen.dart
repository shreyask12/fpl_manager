import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';
import '../providers/bootstrap_provider.dart';
import '../providers/my_team_provider.dart';
import '../widgets/squad_pitch_view.dart';

/// Home screen: "My Team" and "Points" tabs, both rendering the same
/// starting-XI/bench pitch from the backend's `/team/my-team` payload.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(bootstrapNotifierProvider);
    final myTeam = ref.watch(myTeamNotifierProvider);
    final sessionId = ref.watch(authNotifierProvider).sessionId;

    if (sessionId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(myTeamNotifierProvider.notifier).load(sessionId);
      });
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('FPL Manager'),
          actions: [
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
          bottom: const TabBar(
            tabs: [
              Tab(text: 'My Team'),
              Tab(text: 'Points'),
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
                      ),
                      SquadPitchView(
                        picks: myTeam.picks,
                        allPlayers: bootstrap.players,
                        mode: PitchDisplayMode.points,
                        livePointsByElement: myTeam.livePointsByElement,
                        totalPoints: myTeam.totalPoints,
                        hasPlayedCurrentGameweek: myTeam.hasPlayedCurrentGameweek,
                      ),
                    ],
                  ),
      ),
    );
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
      // No explicit navigation here: the router's redirect logic (see
      // app_router.dart) reacts to authNotifierProvider becoming
      // unauthenticated and sends the user to LoginScreen on its own.
      await ref.read(authNotifierProvider.notifier).logout();
    }
  }
}
