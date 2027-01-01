# AniStream (Native Android App)

**AniStream** is a native Flutter Android anime streaming application powered directly by the live **`AniStream-hindi` Supabase backend** — not a website WebView wrapper. It delivers an ad-free, fast, and privacy-focused streaming experience in a clean mobile interface.

- **Latest Release:** [`v4.0.0`](https://github.com/m9059248-debug/AniStream-App/releases/tag/v4.0.0)
- **Package ID:** `com.anistream.app`
- **Support:** `anistrem0975@gmail.com`

---

## Key Features (`v4.0.0`)

### 1. Streaming & Discovery
- **Zero Website Ads**: Direct Supabase API integration (`anime`, `episodes`, `episode_links`, `language_episodes`, `fan_dub_anime`, `fan_dub_episodes`, `anime_likes`, `anime_comments`, `watch_history`, `profiles`) — no ad SDKs or website popup ads.
- **Instant Auto-Load & Smart Cache**: Opens immediately with cached data and refreshes silently in the background (no manual pull-to-refresh required). Independent section loading prevents a slow endpoint from blocking the entire screen, backed by TTL caching and retry/backoff.
- **Startup Check Screen**: Quick 5–8 second animated startup countdown with a Security Check indicator before entering the app.
- **Home**: Auto-swiping hero carousel, Continue Watching strip, Trending Now, genre filter chips, 3-column poster grid, and pull-to-refresh.
- **Catalog & Fan Dub**: Browse full anime catalog and dedicated Hindi Fan Dub library with episodes.
- **Instant Search**: Live search across titles, genres, and languages.
- **Anime Details**: Website-style overview page with backdrop & poster, multi-language pills (Hindi, English, Japanese, etc.), primary **Watch Episode** CTA, synced Like button, and horizontal recommended anime strip (up to 12 genre-ranked titles).

### 2. Video Player & Episode Navigation
- **12-Per-Page Vertical Episode List**: Clean vertical episode rows below the player featuring a 16:9 thumbnail (`EP N`, `S# E#`, or `PLAYING` badge), `Episode 1`, `Episode 2`, `Episode 3`... labels, and play/equalizer indicators. Automatically paginates into pages of **12 episodes** with horizontal page tabs (`1–12`, `13–24`, ...), `Page X / Y` indicator, and `Prev Page` / `Next Page` buttons.
- **Media3 ExoPlayer (Native Android)**: Tuned `DefaultLoadControl` buffers (~1s start, 2s fast resume, 15s–50s buffer, 10s back buffer), hardware decoder fallback, `C.WAKE_MODE_NETWORK`, `keepScreenOn`, and automatic reconnect (preserving playback timestamp).
- **Multi-Audio & Subtitle Switcher**: Supports multiple audio tracks and subtitles inside the player when provided by the stream.
- **AbyssPlayer WebView Optimizations**: DNS/TLS preconnect, hardware layer acceleration, renderer crash auto-recovery, and aggressive ad/popup domain blocking (`AD_HOST_KEYWORDS`).
- **Seamless Fullscreen**: Persistent player slot prevents reloading from `0:00` when toggling fullscreen landscape mode.
- **Quick Controls**: Previous/Next episode navigation, server/mirror & language switcher, **Reload**, **Switch Mirror**, and live loading/error overlays.
- **Duplicate Episode Fix**: Merges duplicate season/mirror entries automatically.

### 3. Private In-App Offline Downloads
- **App-Only Storage**: Episodes download into private internal storage (`filesDir/private_downloads/`) protected by `.nomedia` — hidden from Gallery and File Manager.
- **Full Download Management**: Live download progress, cancel support, and dedicated `Profile → Downloads` library with built-in **Offline Player**.

### 4. Notifications (100% Free, Native Android)
- **Zero-Crash Background Checks**: Powered by built-in Android `JobScheduler` (`NotificationCheckJobService`) — no paid push services and no WorkManager startup crashes.
- **Notification Center**: Top-bar bell icon with unread badge opening `NotificationsScreen`.
- **Alerts & Controls**: New anime additions, new episodes, app updates, and comment replies, with per-category toggles, **Check Now**, and **Send Test Alert** in `Profile`.

### 5. Accounts, Profiles & Comments
- **Email/Password Authentication**: Clean Porcelain-styled Login, Sign Up, and Forgot Password flow (light and dark mode) with Google login removed for native reliability.
- **Custom User Profiles**: Profile photo, background banner, bio, nickname, username, Liked Anime, Watch History, and theme switcher (Dark/Light mode).
- **Threaded Comments & Replies**: Any logged-in user can post comments, reply to comments, and delete their own comments. Admin replies display a dedicated `Admin Reply` badge.

### 6. Owner App Report Dashboard
- **Strict Owner Access**: Visible exclusively to the configured owner account with a verified `OWNER` badge.
- **Live Analytics**: Tracks catalog & engagement counts, paginated GitHub Releases download counts (with rate-limit `CACHED` fallback snapshot and timestamp), recent comments report, **Logged-in Users** list (via owner-JWT RLS), and one-tap **Copy Owner RLS SQL**.

### 7. In-App Auto-Updates & Signing
- **Automatic Update Alerts**: Checks GitHub Releases for newer versions and presents an in-app update dialog with a direct APK download link.
- **Seamless In-Place Updates**: All builds from `v3.1.1+` share the same permanent release signing certificate so updates install directly over older versions without uninstalling.

### 8. Security & Privacy
- **Hardened WebView**: `allowFileAccessFromFileURLs = false`, `allowUniversalAccessFromFileURLs = false`, `setGeolocationEnabled(false)`, and safe URL/avatar scheme validation.
- **Data Privacy**: No Supabase Service Role Keys in the client, HTTPS-only transport, strict owner checks, and Row Level Security (RLS) enforcement.
- **Proper Mobile Layout**: Full `SafeArea` support with floating glass-style bottom navigation dock matching the website experience.
- **Full English UI**: All screens, dialogs, snackbars, and native player error messages are in English.

---

## Tech Stack
- **Frontend**: Flutter (Dart), `Plus Jakarta Sans` typography, custom glass widgets
- **Backend**: Supabase (REST API, Auth, Postgres with RLS)
- **Native Android**: Kotlin (`MainActivity`, `AniPlayerView`, `AniNotificationHelper`, `NotificationCheckJobService`), Media3 ExoPlayer, Android `JobScheduler`
- **CI/CD & Distribution**: GitHub Actions + GitHub Releases (signed APK)

---

## Project Structure
```text
lib/
├── config.dart                 # App version & configuration
├── models.dart                 # Data models (Anime, Episode, Comment, OwnerReport, etc.)
├── supabase_service.dart       # Supabase API, caching, retry/backoff & auth
├── download_service.dart       # Private internal episode downloads
├── notification_service.dart   # Notification polling & settings
├── update_service.dart         # GitHub Releases update checker
├── native_bridge.dart          # Flutter <-> Kotlin platform channel
├── screens/
│   ├── home_screen.dart
│   ├── catalog_screen.dart
│   ├── fan_dub_screen.dart
│   ├── search_screen.dart
│   ├── anime_details_screen.dart
│   ├── watch_screen.dart       # Player + 12-per-page vertical episode list
│   ├── downloads_screen.dart
│   ├── offline_player_screen.dart
│   ├── notifications_screen.dart
│   └── profile_screen.dart
└── widgets/
    ├── anime_card.dart
    ├── glass_widgets.dart
    ├── owner_dashboard.dart
    ├── player_view.dart
    ├── porcelain_auth_card.dart
    ├── recommended_section.dart
    ├── startup_splash.dart
    └── update_dialog.dart

android/app/src/main/kotlin/com/anistream/app/
├── MainActivity.kt
├── AniPlayerView.kt
├── AniNotificationHelper.kt
└── NotificationCheckJobService.kt
```

---

## Build Locally
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
Output APK: `build/app/outputs/flutter-apk/app-release.apk`

> **Security Note:** Never commit `android/key.properties`, keystores (`*.jks`), passwords, or private tokens. See [`SECURITY.md`](SECURITY.md) for vulnerability reporting guidelines.
