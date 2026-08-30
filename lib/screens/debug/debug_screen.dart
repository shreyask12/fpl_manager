import 'package:flutter/material.dart';
import '../../services/log_service.dart';
import '../../services/network_client.dart';
import 'logs_screen.dart';

class DebugScreen extends StatelessWidget {
  const DebugScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Debug')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.wifi),
            title: const Text('Network'),
            subtitle: const Text('Inspect requests made by the app'),
            trailing: const Icon(Icons.chevron_right),
            onTap: alice.showInspector,
          ),
          ListTile(
            leading: const Icon(Icons.article_outlined),
            title: const Text('Logs'),
            subtitle: ValueListenableBuilder<List<LogEntry>>(
              valueListenable: Log.entries,
              builder: (context, entries, _) =>
                  Text('${entries.length} entries'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const LogsScreen()),
            ),
          ),
        ],
      ),
    );
  }
}
