import 'package:alice/alice.dart';
import 'package:alice/model/alice_configuration.dart';
import 'package:alice_http/alice_http_adapter.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

/// Navigator key shared with [GoRouter] so Alice's inspector can push its
/// UI onto the app's navigator stack.
final GlobalKey<NavigatorState> aliceNavigatorKey = GlobalKey<NavigatorState>();

final AliceHttpAdapter aliceHttpAdapter = AliceHttpAdapter();

final Alice alice = Alice(
  configuration: AliceConfiguration(
    navigatorKey: aliceNavigatorKey,
    showNotification: false,
    showInspectorOnShake: false,
  ),
)..addAdapter(aliceHttpAdapter);

/// Wraps every request in [aliceHttpAdapter] so it shows up in Alice's
/// network inspector, without every call site having to do it manually.
class _AliceHttpClient extends http.BaseClient {
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final streamedResponse = await _inner.send(request);
    final response = await http.Response.fromStream(streamedResponse);
    // Alice is debug-only tooling; a logging failure here (e.g. its core
    // not being wired up) must never take down a real network call.
    try {
      aliceHttpAdapter.onResponse(response);
    } catch (_) {
      // Ignore - inspector logging is best-effort.
    }
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }
}

/// Shared HTTP client all services should use instead of the top-level
/// `http.get`/`http.post` functions, so requests are visible in the debug
/// network inspector.
///
/// Referencing [alice] here forces its top-level initializer (which wires
/// `aliceHttpAdapter`'s core via `addAdapter`) to run before any request is
/// made - otherwise, since nothing else touches `alice`, that wiring never
/// happens and every response would try to log into an uninitialized core.
final http.Client apiClient = () {
  alice;
  return _AliceHttpClient();
}();
