import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/player_models.dart';
import '../providers/auth_provider.dart';
import '../screens/debug/debug_screen.dart';
import '../screens/home_screen.dart';
import '../screens/login_screen.dart';
import '../screens/player_picker_screen.dart';
import '../screens/splash_screen.dart';
import '../screens/squad_selection_screen.dart';
import '../services/network_client.dart';

/// Arguments for [PlayerPickerScreen], passed via [GoRouterState.extra].
class PlayerPickerArgs {
  final Position position;
  final Player? currentPlayer;

  const PlayerPickerArgs({required this.position, this.currentPlayer});
}

/// Notifies [GoRouter] to re-run [_redirect] whenever auth state changes,
/// so login/logout drive navigation without screens calling it explicitly.
class _AuthRefreshListenable extends ChangeNotifier {
  _AuthRefreshListenable(Ref ref) {
    ref.listen(authNotifierProvider, (previous, next) {
      if (previous?.isAuthenticated != next.isAuthenticated ||
          previous?.isInitializing != next.isInitializing) {
        notifyListeners();
      }
    });
  }
}

String? _redirect(Ref ref, String matchedLocation) {
  final authState = ref.read(authNotifierProvider);

  if (authState.isInitializing) {
    return matchedLocation == '/' ? null : '/';
  }
  if (!authState.isAuthenticated) {
    return matchedLocation == '/login' ? null : '/login';
  }
  // Only decide where an authenticated session lands on app launch (matched
  // at '/'). Once past that, navigation between login/squad-selection/home
  // is explicit (see LoginScreen), so a real back stack exists.
  if (matchedLocation == '/') {
    return authState.entryId == null ? '/login' : '/home';
  }
  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _AuthRefreshListenable(ref);
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    navigatorKey: aliceNavigatorKey,
    initialLocation: '/',
    refreshListenable: refreshListenable,
    redirect: (context, state) => _redirect(ref, state.matchedLocation),
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
      GoRoute(
        path: '/squad-selection',
        builder: (context, state) => const SquadSelectionScreen(),
      ),
      GoRoute(
        path: '/debug',
        builder: (context, state) => const DebugScreen(),
      ),
      GoRoute(
        path: '/player-picker',
        builder: (context, state) {
          final args = state.extra as PlayerPickerArgs;
          return PlayerPickerScreen(
            position: args.position,
            currentPlayer: args.currentPlayer,
          );
        },
      ),
    ],
  );
});
