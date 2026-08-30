import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Small "DEBUG" label pinned to the top-right of the app. Long-press opens
/// the debug page (network inspector + logs).
class DebugBanner extends StatelessWidget {
  const DebugBanner({super.key, required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      right: 0,
      child: SafeArea(
        child: GestureDetector(
          onLongPress: () => router.push('/debug'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: const BoxDecoration(
              color: Colors.red,
              borderRadius: BorderRadius.only(bottomLeft: Radius.circular(4)),
            ),
            child: const Text(
              'DEBUG',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
