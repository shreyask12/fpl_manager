import 'package:flutter/material.dart';

/// Initial route: shown while the stored session loads from secure storage.
/// The router's redirect logic (see app_router.dart) sends the user on to
/// HomeScreen or LoginScreen once that finishes.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
