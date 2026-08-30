import 'package:flutter/material.dart';
import '../../services/log_service.dart';

class LogsScreen extends StatelessWidget {
  const LogsScreen({super.key});

  static Color _colorFor(LogLevel level) {
    switch (level) {
      case LogLevel.debug:
        return Colors.grey;
      case LogLevel.info:
        return Colors.blue;
      case LogLevel.warning:
        return Colors.orange;
      case LogLevel.error:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Logs'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => Log.entries.value = [],
          ),
        ],
      ),
      body: ValueListenableBuilder<List<LogEntry>>(
        valueListenable: Log.entries,
        builder: (context, entries, _) {
          if (entries.isEmpty) {
            return const Center(child: Text('No logs yet'));
          }
          final reversed = entries.reversed.toList();
          return ListView.separated(
            itemCount: reversed.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final entry = reversed[index];
              return ListTile(
                dense: true,
                leading: Icon(Icons.circle, size: 10, color: _colorFor(entry.level)),
                title: Text(entry.message),
                subtitle: Text(
                  '${entry.level.name.toUpperCase()} · ${entry.timestamp.toIso8601String()}',
                ),
              );
            },
          );
        },
      ),
    );
  }
}
