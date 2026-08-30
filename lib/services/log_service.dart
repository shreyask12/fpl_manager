import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

@immutable
class LogEntry {
  final LogLevel level;
  final String message;
  final DateTime timestamp;

  LogEntry(this.level, this.message) : timestamp = DateTime.now();
}

/// App-wide logger backed by an in-memory buffer, so the debug page's Logs
/// screen can list everything logged during the current session.
class Log {
  Log._();

  static const _maxEntries = 500;
  static final ValueNotifier<List<LogEntry>> entries = ValueNotifier([]);

  static void debug(String message) => _add(LogLevel.debug, message);
  static void info(String message) => _add(LogLevel.info, message);
  static void warning(String message) => _add(LogLevel.warning, message);
  static void error(String message) => _add(LogLevel.error, message);

  static void _add(LogLevel level, String message) {
    final entry = LogEntry(level, message);
    debugPrint('[${level.name.toUpperCase()}] $message');
    final updated = [...entries.value, entry];
    if (updated.length > _maxEntries) {
      updated.removeAt(0);
    }
    entries.value = updated;
  }
}
