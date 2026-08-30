# AGENTS.md — FPL Manager Coding Practices

This file is the source of truth for how this Flutter project should be written and modified.
Read it before making changes. It is read by both human developers and coding agents.

**Project:** FPL Manager — Fantasy Premier League companion app (Flutter, Material 3).
**State management:** Riverpod (`flutter_riverpod`).
**HTTP:** `http` package. **Token storage:** `flutter_secure_storage`. **Backend:** local FastAPI.

---

## 1. Architecture & Folder Layout

Keep the layer separation below. Each layer lives flat in `lib/` and imports only from layers beneath it:

```
lib/
  main.dart                  # app entry, ProviderScope, AuthGate
  config/
    api_config.dart          # base URL + endpoint getters, platform-aware
  models/
    *_models.dart            # plain data classes, fromJson/toJson (+ JsonSerializable)
  services/
    *_service.dart           # HTTP/IO layer only — no widgets, no Riverpod
  providers/
    *_provider.dart          # Riverpod state — Notifier classes, NotifierProvider
  screens/
    *_screen.dart            # UI widgets, ref.watch/ref.read only, no HTTP directly
```

- **Import direction:** screen → provider → service → model/config. Never reverse it.
- **Services must not know about state.** They return data or throw; the notifier decides what to do.
- **Widgets must not call HTTP or touch storage directly.** Everything goes through a provider.
- **One file per class** (or per closely-related set, as in `auth_models.dart`). Mirror `lib/` structure when adding a feature.

## 2. State Management (Riverpod)

Follow the existing `auth_provider.dart` pattern when adding state:

- Use **`Notifier` + `NotifierProvider`** (the modern API) — not `ChangeNotifierProvider`.
- Define an immutable **state class** with `const` constructor, `copyWith()`, and read-only derived getters (e.g. `bool get isAuthenticated => sessionId != null;`).
- `copyWith` uses a sentinel `static const _unset = Object();` pattern so nullable fields can be cleared.
- Expose async actions as **methods on the Notifier** (e.g. `Future<bool> loginWithToken(...)`).
- Set `state = state.copyWith(isLoading: true, ...)` at the start, in a try/catch, and always clear `isLoading`/set `error` before returning — see `loginWithToken`/`logout`.
- **Widgets** read via `ref.watch(provider)` (rebuild on change) and call actions via `ref.read(provider.notifier).action()`.

## 3. Services & Error Handling

Match `auth_service.dart`:

- Wrap each call in `try/catch`. **Rethrow your own typed exception (`if (e is AuthException) rethrow;`)** and wrap anything else as `AuthException('Network error: $e')`.
- Define a lightweight typed exception per service (`class AuthException implements Exception` with a `message` and optional `statusCode`).
- Parse the JSON body defensively: `jsonDecode(response.body) as Map<String, dynamic>`, and surface a sane fallback like `error['detail'] ?? 'Login failed'`.
- Apply a shared request timeout — the file uses `const _requestTimeout = Duration(seconds: 10);`. Reuse this convention for new services.
- Treat non-2xx status codes as errors; throw rather than returning partial results.

## 4. Models & Serialization

- Plain immutable Dart classes with `fromJson(Map<String, dynamic>)` and `toJsonString()`/`toJson()` matching the backend contract.
- Project uses `json_annotation` + `json_serializable` (dev dep on `build_runner`). After adding/changing annotated models, run:

  ```bash
  dart run build_runner build --delete-conflicting-outputs
  ```

- Never commit `.dart_tool/` or `*.g.dart` build noise regressions — output is generated, review the hand-written model only.

## 5. Config & Platform Awareness

- All endpoint/base URL logic lives in `config/api_config.dart`.
- **Android emulators can't reach host via `localhost`** — use the `10.0.2.2` alias:

  ```dart
  if (!kIsWeb && Platform.isAndroid) return 'http://10.0.2.2:8000';
  return 'http://localhost:8000';
  ```

- Follow the existing pattern of `static String get xEndpoint => '$baseUrl/...'` getters.

## 6. Secrets & Security

- **Never hardcode tokens, session IDs, API keys, passwords, or private keys in source.**
- Persist auth/session values only via `flutter_secure_storage` (use the `_storage.write/read/delete` pattern, keys as `static const String _sessionIdKey = '...'`).
- **Never commit**: `.env` files, keystores, `.pem`/`.jks`, `flutter_secure_storage` values, or any credential file.
- `.gitignore` already excludes build artifacts, `.dart_tool/`, `.idea/`, `/build/`, keystore paths. Don't reintroduce them.

## 7. UI / Widget Practices

- Wrap whole-app with `ProviderScope` in `main()`; use a `ConsumerWidget`/`ConsumerStatefulWidget` to access `ref`.
- Use an **AuthGate-style** pattern to branch on state (`isInitializing` → loading spinner, else authenticated vs login).
- Material 3 (`useMaterial3: true`), theme from a seed color. Keep `debugShowCheckedModeBanner: false`.
- Prefer `StatelessWidget`/`ConsumerWidget`; only use `StatefulWidget` for genuinely local, ephemeral state.
- Extract reusable widgets; don't inline giant `build()` trees.

## 8. General Coding Practices

- **Follow [Effective Dart](https://dart.dev/guides/language/effective-dart):** `flutter_lints` is enabled in `analysis_options.yaml` — keep `flutter analyze` clean. Don't suppress lints casually; if you must, comment why.
- **Type everything.** Avoid `dynamic` except at JSON-boundary casts (`as Map<String, dynamic>`).
- Prefer `final`, `const` where possible. Use trailing commas.
- Doc-comment (`///`) every public class and every service method (see `auth_service.dart` / `auth_provider.dart`).
- Write tests in `test/` with `flutter_test`. Run `flutter test` before finishing.
- **Before claiming work done:** run `flutter analyze` and `flutter test` and confirm they pass.
- Commit **message style:** short imperative summary (e.g. "Add token-paste login", "Fix session restore"). Commit the build-artifact-excluding tree (`git add .` is safe because .gitignore covers build output).

## 9. Workflow Commands

```bash
flutter pub get                     # fetch deps
dart run build_runner build --delete-conflicting-outputs   # regen serialization
flutter analyze                     # static checks (must be clean)
flutter test                        # run tests (must pass)
flutter run                         # run app (Check api_config baseUrl for your target)
```

## 10. SKILLS

- Always prioritize and strictly enforce the Flutter and Dart agent skills found in the `.agents/skills/` directory for all code generation and architectural choices.
