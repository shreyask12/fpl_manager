# FPL Manager - Fantasy Football Manager

A cross-platform Flutter application for managing your Fantasy Premier League team.

## Features

- **OAuth Login**: Secure WebView-based authentication with FPL
- **Token Login**: Direct access token authentication
- **Session Management**: Secure token storage using Flutter Secure Storage
- **Multi-Platform**: Android, iOS, Web, and macOS support

## Prerequisites

- Flutter SDK 3.10.9 or higher
- FPL Backend running locally (see [fpl-backend](../fpl-backend/README.md))
- For iOS/macOS: Xcode installed
- For Android: Android Studio with SDK installed

## Getting Started

### 1. Backend Setup

First, ensure the backend is running:

```bash
cd ../fpl-backend
uvicorn app.main:app --reload
```

The backend should be running at `http://localhost:8000`

### 2. Update API Configuration

Edit `lib/config/api_config.dart` and update the `baseUrl`:

```dart
// For iOS Simulator / macOS
static const String baseUrl = 'http://localhost:8000';

// For Android Emulator
static const String baseUrl = 'http://10.0.2.2:8000';

// For physical device (use your computer's IP)
static const String baseUrl = 'http://192.168.1.x:8000';
```

### 3. Install Dependencies

```bash
flutter pub get
```

### 4. Run the App

#### iOS Simulator
```bash
flutter run -d "iPhone 15 Pro"
```

#### Android Emulator
```bash
flutter run -d emulator-5554
```

#### macOS
```bash
flutter run -d macos
```

#### Web
```bash
flutter run -d chrome
```

## Authentication Flows

### WebView OAuth Flow (Recommended)

1. Tap "Login with FPL Account"
2. WebView opens with FPL login page
3. Enter your FPL credentials
4. App intercepts the OAuth callback and extracts tokens
5. Session is created and stored securely

This flow tests the critical requirement: **token extraction from WebView**.

### Token Paste Flow (Alternative)

1. Tap "Login with Access Token"
2. Paste your FPL access token
3. Optionally paste refresh token
4. Tap "Login"

## Project Structure

```
lib/
├── config/
│   └── api_config.dart          # API endpoints configuration
├── models/
│   └── auth_models.dart         # Data models for auth
├── services/
│   └── auth_service.dart        # HTTP client for auth APIs
├── providers/
│   └── auth_provider.dart       # State management
├── screens/
│   ├── login_screen.dart        # Main login screen
│   ├── webview_login_screen.dart # WebView OAuth flow
│   └── home_screen.dart         # Post-login screen
└── main.dart                    # App entry point
```

## Testing Token Extraction

To verify that tokens can be extracted from WebView:

1. Run the app
2. Use the "Login with FPL Account" button
3. Complete the OAuth flow in the WebView
4. Check the Home Screen for session details
5. The displayed Session ID confirms successful token extraction

## Platform-Specific Notes

### Android
- Minimum SDK: 21 (Android 5.0)
- Internet permission is automatically added by webview_flutter

### iOS
- Minimum iOS: 12.0
- NSAppTransportSecurity configured for localhost development

### Web
- CORS must be enabled on the backend
- Currently configured with `allow_origins=["*"]` in development

### macOS
- Outgoing network connections enabled
- WebView rendering uses WKWebView

## Dependencies

- `http: ^1.2.0` - HTTP client
- `webview_flutter: ^4.10.0` - WebView support
- `provider: ^6.1.2` - State management
- `flutter_secure_storage: ^9.2.2` - Secure token storage
- `json_annotation: ^4.9.0` - JSON serialization

## Backend Integration

This app integrates with the FPL Backend endpoints:

- `POST /auth/login` - Token-paste login
- `POST /auth/login/start` - Start OAuth flow
- `POST /auth/login/complete` - Complete OAuth flow
- `POST /auth/logout` - Logout
- `GET /auth/me` - Get current user

See [API_DOCUMENTATION.md](../fpl-backend/API_DOCUMENTATION.md) for backend details.

## Troubleshooting

### WebView not loading
- Check that backend is running
- Verify API URL in `api_config.dart`
- Check device/emulator internet connection

### Token extraction failing
- Check browser console for redirect URL
- Verify state parameter matches
- Check backend logs for errors

### Session not persisting
- flutter_secure_storage may not work on web
- Try running on mobile platform for full functionality

## Next Steps

- [ ] Implement team management screens
- [ ] Add player search and transfer functionality
- [ ] Implement live score tracking
- [ ] Add push notifications for gameweek deadlines
- [ ] Implement dark mode

## License

Private project - not for distribution
