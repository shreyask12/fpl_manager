import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../config/api_config.dart';
import '../providers/auth_provider.dart';
import '../services/log_service.dart';
import '../services/team_service.dart';

void _log(String message) => Log.debug('[HeadlessLogin] $message');

// A generic mobile Chrome UA (no "; wv" WebView marker). Some SPAs — PingOne's
// login page included — serve a different bundle to embedded WebViews that
// triggers Chromium's Opaque Response Blocking (net::ERR_BLOCKED_BY_ORB) on a
// resource the page needs, leaving the login form never rendered. Presenting
// as a normal mobile browser avoids that code path.
const _webViewUserAgent =
    'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

// The WebView drives the FPL OAuth login invisibly in the background:
// keep it full-size (so Chromium/WKWebView render without crashing) but
// visually and interactively hidden.
const _debugShowWebView = false;

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController(
    text: 'd0772d60e220@westcast-systems.com',
  );
  final _passwordController = TextEditingController(text: '');

  WebViewController? _webViewController;
  Timer? _timeoutTimer;
  Timer? _injectRetryTimer;
  bool _isSubmitting = false;
  bool _hasInjectedCredentials = false;
  bool _isProcessingAuth = false;
  String? _errorText;
  bool _showPassword = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _timeoutTimer?.cancel();
    _injectRetryTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) {
      _log('Form validation failed, aborting login.');
      return;
    }

    _log('Login button pressed. Starting headless login flow.');

    setState(() {
      _isSubmitting = true;
      _errorText = null;
      _hasInjectedCredentials = false;
      _isProcessingAuth = false;
    });

    final authNotifier = ref.read(authNotifierProvider.notifier);
    _log('Calling /auth/login/start...');
    final loginStart = await authNotifier.startWebViewLogin();

    if (!mounted) return;

    if (loginStart == null) {
      final error = ref.read(authNotifierProvider).error;
      _log('loginStart failed: $error');
      setState(() {
        _isSubmitting = false;
        _errorText = error ?? 'Failed to start login';
      });
      return;
    }

    _log('loginStart succeeded. authorizeUrl=${loginStart.authorizeUrl}');
    _startHeadlessLogin(loginStart.authorizeUrl);
  }

  void _startHeadlessLogin(String authorizeUrl) {
    _log('Creating headless WebView and loading authorizeUrl.');
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_webViewUserAgent)
      ..addJavaScriptChannel(
        'Diag',
        onMessageReceived: (message) {
          _log('DIAG: ${message.message}');
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (request.url.startsWith(ApiConfig.redirectUri)) {
              _log('Intercepted redirect to app redirectUri: ${request.url}');
              _handleRedirect(request.url);
              return NavigationDecision.prevent;
            }
            _log('Navigation request: ${request.url}');
            return NavigationDecision.navigate;
          },
          onPageStarted: (url) {
            _log('WebView navigation started: $url');
            // iOS WKWebView has no popup handler and drops window.open /
            // target="_blank" to about:blank; install the redirect
            // override on every page load so the OAuth callback survives.
            _overrideWindowOpen();
            // onPageFinished can be delayed indefinitely by slow/hanging
            // third-party subresources (analytics, etc.) that don't affect
            // the login form itself. Start polling for the form right away
            // instead of waiting for the load event.
            _startInjectRetries();
          },
          onPageFinished: (url) {
            _log('WebView page finished loading: $url');
            _startInjectRetries();
          },
          onWebResourceError: (error) {
            _log(
              'WebView resource error: ${error.description} '
              '(code=${error.errorCode}, mainFrame=${error.isForMainFrame}, '
              'url=${error.url ?? "unknown"})',
            );
          },
          onHttpError: (error) {
            _log(
              'WebView HTTP error: status=${error.response?.statusCode} '
              'url=${error.request?.uri.toString() ?? "unknown"}',
            );
          },
        ),
      )
      ..loadRequest(Uri.parse(authorizeUrl));

    if (controller.platform is AndroidWebViewController) {
      (controller.platform as AndroidWebViewController).setOnConsoleMessage((
        message,
      ) {
        _log('Console[${message.level.name}]: ${message.message}');
      });
    }

    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(const Duration(seconds: 20), () {
      if (!_isProcessingAuth) {
        _log('Timed out after 20s waiting for login to complete.');
        _fail('Login failed. Please check your credentials and try again.');
      }
    });

    setState(() {
      _webViewController = controller;
    });
  }

  /// The PingOne login page is a client-rendered SPA: onPageFinished fires
  /// once the initial HTML/JS has loaded, but the actual form fields may not
  /// exist in the DOM yet. Poll for a short window instead of trying once.
  void _startInjectRetries() {
    _injectRetryTimer?.cancel();
    var attempt = 0;
    var observeAfterSubmitFor = 0;
    _injectRetryTimer = Timer.periodic(const Duration(milliseconds: 500), (
      timer,
    ) {
      if (_isProcessingAuth) {
        timer.cancel();
        return;
      }
      // After credentials are submitted we keep polling briefly so we can
      // see what the SPA did: navigated (success / MFA step), or rendered an
      // inline error ("invalid credentials") without navigating. PingOne's
      // login is XHR-driven, so a rejected submit often stays on the same URL.
      if (_hasInjectedCredentials) {
        observeAfterSubmitFor++;
        if (observeAfterSubmitFor > 6) {
          _log('Post-submit observation window elapsed; stopping.');
          timer.cancel();
          return;
        }
        _observePostSubmit();
        return;
      }
      attempt++;
      if (attempt > 20) {
        _log('Gave up looking for login form after $attempt attempts.');
        timer.cancel();
        return;
      }
      _dismissCookieBanner();
      _overrideWindowOpen();
      _injectCredentials();
    });
  }

  /// After the login form is submitted, dump the page state so we can tell
  /// apart a navigation (success / next step), an inline validation error,
  /// or a silent no-op. Logs the URL, any error/alert text in the DOM, and
  /// whether a form/button still exists.
  Future<void> _observePostSubmit() async {
    final controller = _webViewController;
    if (controller == null) return;
    final result = await controller.runJavaScriptReturningResult('''
      (function() {
        var err = document.querySelector(
          '.error, .error-message, [role="alert"], .alert, p.error, form p, ' +
          '[class*="error" i], [class*="invalid" i], [class*="message" i]'
        );
        var firstForm = document.querySelector('form');
        var hasBtn = !!document.querySelector('#btnSignIn, button[type="submit"]');
        return JSON.stringify({
          url: location.href,
          title: document.title,
          error: err ? (err.textContent || '').trim().slice(0, 200) : null,
          hasForm: !!firstForm,
          hasSubmitBtn: hasBtn
        });
      })();
    ''');
    _log('POST-SUBMIT OBSERVE: ${result.toString().trim()}');
  }

  /// iOS WKWebView has no popup/new-window handler, so when the site opens
  /// the OAuth redirect via `window.open(...)`, a `target="_blank"` link, or
  /// a form/submit button with `target="_blank"`, WKWebView silently drops it
  /// to `about:blank` and the authorization `code` never reaches the app —
  /// login times out. Android's WebViewClient navigates the current frame
  /// in-place instead, which is why this works there but not on iOS. Override
  /// redirects to navigate the current frame too, so they flow back through
  /// `onNavigationRequest`.
  Future<void> _overrideWindowOpen() async {
    final controller = _webViewController;
    if (controller == null) return;
    await controller.runJavaScriptReturningResult('''
      (function() {
        if (window.__fpRedirectPatched) return 'already';
        window.__fpRedirectPatched = true;

        window.open = function(url, name, features) {
          if (url && url !== 'about:blank') {
            try { window.location.href = url; } catch (_) {}
          }
          return null;
        };

        // Catch target="_blank" links that SPA apps may use for the redirect.
        document.addEventListener('click', function(e) {
          var a = e.target && e.target.closest ? e.target.closest('a[target="_blank"]') : null;
          if (a && a.href && a.href !== 'about:blank') {
            e.preventDefault();
            e.stopImmediatePropagation();
            window.location.href = a.href;
          }
        }, true);

        // The PingOne login form (or its #btnSignIn submit button) carries
        // target="_blank" / formtarget="_blank": the post-login redirect opens
        // a new window, which iOS collapses to about:blank. Force the
        // submission back into the current frame so the redirect is
        // observable via onNavigationRequest. Do this on the submit event so
        // it covers programmatic form.submit() as well as button clicks.
        function forceCurrentFrame(form) {
          if (form) {
            form.target = '_self';
            form.removeAttribute('target');
          }
        }
        document.addEventListener('click', function(e) {
          var btn = e.target && e.target.closest
              ? e.target.closest('button[formtarget="_blank"], input[type="submit"][formtarget="_blank"]')
              : null;
          if (btn) btn.removeAttribute('formtarget');
        }, true);
        document.addEventListener('submit', function(e) {
          forceCurrentFrame(e.target && e.target.tagName === 'FORM' ? e.target : null);
        }, true);

        return 'patched';
      })();
    ''');
  }

  /// The site shows a cookie-consent banner (OneTrust) on first load that can
  /// overlay the login form and intercept clicks/focus. Auto-accept it so it
  /// doesn't block form interaction.
  Future<void> _dismissCookieBanner() async {
    final controller = _webViewController;
    if (controller == null) return;

    final result = await controller.runJavaScriptReturningResult('''
      (function() {
        var btn = document.querySelector(
          '#onetrust-accept-btn-handler, button[id*="accept" i], button[class*="accept" i]'
        );
        if (btn) {
          btn.click();
          return 'accepted';
        }
        return 'not_found';
      })();
    ''');

    final outcome = _decodeJsResult(result);
    if (outcome == 'accepted') {
      _log('Dismissed cookie consent banner.');
    }
  }

  /// Fills and submits the PingOne login form. Handles both a single-page
  /// email+password form and a multi-step form (email first, then password
  /// on a separate screen) — PingOne may use either depending on flow.
  Future<void> _injectCredentials() async {
    if (_hasInjectedCredentials) return;
    final controller = _webViewController;
    if (controller == null) return;

    _log('Attempting to find and fill login form fields...');

    final email = _escapeJs(_emailController.text.trim());
    final password = _escapeJs(_passwordController.text);

    final result = await controller.runJavaScriptReturningResult('''
      (function() {
        // Report the actual DOM structure back to Flutter logs on every
        // poll, before taking any action, so behavior can be verified
        // against ground truth instead of assumptions about the markup.
        function describe(el) {
          return {
            tag: el.tagName,
            text: (el.textContent || '').trim().slice(0, 40),
            role: el.getAttribute('role'),
            ariaSelected: el.getAttribute('aria-selected'),
            id: el.id || null,
            className: (el.className || '').toString().slice(0, 60)
          };
        }
        var tabs = Array.prototype.slice.call(
          document.querySelectorAll('[role="tab"], a, button')
        );
        var tabsInfo = tabs
          .map(describe)
          .filter(function(d) { return d.text.length > 0; })
          .slice(0, 20);
        var emailElDiag = document.querySelector(
          'input[type="email"], input[name="loginId"], input[name="username"], input[name="email"], #loginId, #email'
        );
        var passElDiag = document.querySelector(
          'input[type="password"], input[name="password"], #password'
        );
        var confirmElDiag = document.querySelector(
          'input[name*="confirm" i], input[id*="confirm" i], ' +
          'input[name*="teamName" i], input[name*="firstName" i], ' +
          'input[name*="lastName" i]'
        );
        if (window.Diag) {
          window.Diag.postMessage(JSON.stringify({
            url: location.href,
            title: document.title,
            tabs: tabsInfo,
            emailField: emailElDiag ? describe(emailElDiag) : null,
            passField: passElDiag ? describe(passElDiag) : null,
            confirmField: confirmElDiag ? describe(confirmElDiag) : null
          }));
        }

        // The page shows two tabs ("Sign In" / "Join FPL"); make sure the
        // sign-in tab is active before looking for email/password fields,
        // otherwise they may not exist in the DOM yet (or belong to the
        // sign-up form instead).
        var signInTab = tabs.find(function(el) {
          var text = (el.textContent || '').trim().toLowerCase();
          return text.indexOf('sign in') !== -1 ||
            text.indexOf('log in') !== -1 ||
            text === 'login';
        });

        // The default tab is "Join FPL" (registration). Its email/password
        // fields match the same selectors as the sign-in form, so detect
        // registration-only fields (confirm password, team name, etc.) and
        // treat that as a signal we're on the wrong tab rather than filling
        // and submitting the sign-up form.
        var isSignupForm = !!confirmElDiag;

        if (isSignupForm) {
          if (signInTab) {
            signInTab.click();
            return 'signup_form_detected';
          }
          return 'signup_form_detected_no_tab';
        }

        if (signInTab && signInTab.getAttribute('aria-selected') !== 'true') {
          signInTab.click();
        }

        function setValue(el, value) {
          if (!el) return;
          el.focus();
          // Directly assigning el.value bypasses React's tracked state on
          // controlled inputs, leaving the framework thinking the field is
          // still empty (submit button may stay disabled/inert as a
          // result). Go through the native setter so React's change
          // detection picks it up, same trick React DevTools/testing
          // libraries use.
          var proto = Object.getPrototypeOf(el);
          var nativeSetter = Object.getOwnPropertyDescriptor(
            window.HTMLInputElement.prototype, 'value'
          ).set;
          var currentSetter = Object.getOwnPropertyDescriptor(proto, 'value');
          if (currentSetter && currentSetter.set && currentSetter.set !== nativeSetter) {
            nativeSetter.call(el, value);
          } else {
            el.value = value;
          }
          el.dispatchEvent(new Event('input', { bubbles: true }));
          el.dispatchEvent(new Event('change', { bubbles: true }));
          el.blur();
          // If the value did not stick on WKWebView, retry via execCommand.
          if ((el.value || '') !== value) {
            el.focus();
            try {
              document.execCommand('selectAll', false, null);
              document.execCommand('insertText', false, value);
            } catch (_) {}
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new Event('change', { bubbles: true }));
            el.blur();
          }
        }
        function submitFrom(el) {
          // #btnSignIn is the real sign-in submit button (confirmed from
          // page markup); it's separate from the "Sign In" tab button,
          // which happens to share the same visible text.
          var submitBtn = document.querySelector('#btnSignIn') ||
            (el.form ? el.form.querySelector('button[type="submit"]') : null);
          if (submitBtn) {
            submitBtn.click();
          } else if (el.form) {
            el.form.submit();
          } else {
            return false;
          }
          return true;
        }
        var emailEl = document.querySelector(
          'input[type="email"], input[name="loginId"], input[name="username"], input[name="email"], #loginId, #email'
        );
        var passEl = document.querySelector(
          'input[type="password"], input[name="password"], #password'
        );

        if (emailEl && passEl) {
          setValue(emailEl, "$email");
          setValue(passEl, "$password");
          // Gate submission on both values actually landing: iOS WKWebView can
          // fail to register the email value (emailValueLen was 0 while
          // password landed), making PingOne reject with "Invalid username
          // and/or password". Never submit an empty field.
          var emailOk = (emailEl.value || '').length > 0;
          var passOk = (passEl.value || '').length > 0;
          if (window.Diag) {
            window.Diag.postMessage(JSON.stringify({
              phase: 'filled',
              emailValueLen: (emailEl.value || '').length,
              passValueLen: (passEl.value || '').length,
              btnDisabled: !!(document.querySelector('#btnSignIn, button[type="submit"]') || {}).disabled
            }));
          }
          if (!emailOk || !passOk) {
            return 'retry_values_empty';
          }
          return submitFrom(passEl) ? 'submitted_full' : 'not_found';
        }
        if (emailEl && !passEl) {
          setValue(emailEl, "$email");
          return submitFrom(emailEl) ? 'submitted_email_step' : 'not_found';
        }
        if (passEl && !emailEl) {
          setValue(passEl, "$password");
          return submitFrom(passEl) ? 'submitted_password_step' : 'not_found';
        }
        return 'not_found';
      })();
    ''');

    final outcome = _decodeJsResult(result);
    switch (outcome) {
      case 'submitted_full':
        _log('Single-step login form found, filled, and submitted.');
        _hasInjectedCredentials = true;
        break;
      case 'submitted_email_step':
        _log('Email-step form submitted; waiting for password step.');
        break;
      case 'submitted_password_step':
        _log('Password-step form submitted.');
        _hasInjectedCredentials = true;
        break;
      case 'retry_values_empty':
        _log('Values did not land (iOS WKWebView); will re-fill and retry.');
        break;
      case 'signup_form_detected':
        _log(
          'Landed on the Join FPL (sign-up) tab instead of Sign In; '
          'clicked sign-in tab and will retry.',
        );
        break;
      default:
        _log(
          'Login form not found on this page yet (result=$result). Will retry shortly.',
        );
    }
  }

  void _handleRedirect(String url) {
    if (_isProcessingAuth) return;
    _isProcessingAuth = true;
    _timeoutTimer?.cancel();
    _injectRetryTimer?.cancel();

    final uri = Uri.parse(url);
    final oauthError = uri.queryParameters['error'];
    if (oauthError != null) {
      final description =
          uri.queryParameters['error_description'] ?? oauthError;
      _log(
        'WebView redirected to app redirectUri with OAuth error: $description',
      );
      _fail('Login failed: $description');
      return;
    }

    final code = uri.queryParameters['code'];
    final oauthState = uri.queryParameters['state'];
    if (code == null || oauthState == null) {
      _log('Redirect missing code/state. url=$url');
      _fail('Login failed: missing authorization code.');
      return;
    }

    _completeLoginWithCode(code, oauthState);
  }

  String? _decodeJsResult(Object? result) {
    if (result == null) return null;
    final str = result.toString();
    if (str == 'null') return null;
    if (str.startsWith('"') && str.endsWith('"')) {
      try {
        return jsonDecode(str) as String;
      } catch (_) {
        return str.substring(1, str.length - 1);
      }
    }
    return str;
  }

  String _escapeJs(String value) {
    return value
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"')
        .replaceAll("'", "\\'")
        .replaceAll('\n', '\\n');
  }

  Future<void> _completeLoginWithCode(String code, String oauthState) async {
    _log('Calling /auth/login/complete with code+state...');
    final authNotifier = ref.read(authNotifierProvider.notifier);
    final success = await authNotifier.completeWebViewLogin(
      code: code,
      oauthState: oauthState,
    );

    if (!mounted) return;

    if (!success) {
      final error = ref.read(authNotifierProvider).error;
      _log('/auth/login/complete failed: $error');
      _fail(error ?? 'Login failed. Please try again.');
      return;
    }

    _log('Login complete. Session established.');
    setState(() {
      _isSubmitting = false;
      _webViewController = null;
    });

    // Explicit navigation (rather than the router's auto-redirect) so
    // squad-selection lands on top of a real back stack entry when the
    // user hasn't created a team yet.
    if (mounted) {
      final entryId = ref.read(authNotifierProvider).entryId;
      if (entryId == null) {
        context.push('/squad-selection');
      } else {
        context.go('/home');
      }
    }

    // TEMP: sanity-check that the extracted token actually works against
    // authenticated APIs, not just that our own session lookup does.
    // /auth/me only reads back locally-stored session fields; /team/my-team
    // forces the backend to call FPL's real API with the stored token.
    unawaited(_verifyAuthenticatedApis());
  }

  Future<void> _verifyAuthenticatedApis() async {
    final authNotifier = ref.read(authNotifierProvider.notifier);
    final me = await authNotifier.getMe();
    if (me == null) {
      _log(
        'VERIFY /auth/me failed: '
        '${ref.read(authNotifierProvider).error}',
      );
    } else {
      _log(
        'VERIFY /auth/me OK: entryId=${me.entryId}, '
        'name=${me.playerFirstName} ${me.playerLastName}',
      );
    }

    final sessionId = ref.read(authNotifierProvider).sessionId;
    if (sessionId == null) {
      _log('VERIFY /team/my-team skipped: no session id.');
      return;
    }
    try {
      final team = await TeamService().getMyTeam(sessionId);
      _log('VERIFY /team/my-team OK: keys=${team.keys.toList()}');
    } catch (e) {
      _log('VERIFY /team/my-team failed: $e');
    }
  }

  void _fail(String message) {
    _log('Login failed: $message');
    _timeoutTimer?.cancel();
    _injectRetryTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _isProcessingAuth = false;
      _errorText = message;
      _webViewController = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.sports_soccer,
                        size: 80,
                        color: Colors.purple,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Fantasy Football Manager',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Manage your FPL team',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                      const SizedBox(height: 48),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Email is required';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _showPassword,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () {
                              setState(() {
                                _showPassword = !_showPassword;
                              });
                            },
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Password is required';
                          }
                          return null;
                        },
                      ),
                      if (_errorText != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _errorText!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ],
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: _isSubmitting ? null : _handleLogin,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.purple,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('Login'),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Headless WebView that drives the FPL OAuth login in the background.
            // While _debugShowWebView is true, it's shown full-size for debugging.
            if (_webViewController != null)
              if (_debugShowWebView)
                Positioned.fill(
                  child: WebViewWidget(controller: _webViewController!),
                )
              else
                // Collapsing the WebView into a near-zero-size surface (as a
                // 1x1 Positioned previously did) shrinks Chromium's
                // compositor surface to a degenerate size while it renders a
                // full SPA, which is a known trigger for Android WebView
                // renderer-process crashes. Keep it full-sized but visually
                // and interactively hidden instead.
                Positioned.fill(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: 0,
                      child: WebViewWidget(controller: _webViewController!),
                    ),
                  ),
                ),

            if (_isSubmitting &&
                !(_debugShowWebView && _webViewController != null))
              Container(
                color: Colors.black.withValues(alpha: 0.3),
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}
