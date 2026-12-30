# LinkVault — Technical Handoff & AI Context Reference

> **Purpose:** This document is a complete engineering reference for future AI assistants and contributors working on **LinkVault**. Read this before making architectural, sync, or platform-build changes.

---

## 1. Project Overview

**LinkVault** is an offline-first, cross-platform personal link manager built with **Flutter** targeting **macOS Desktop** and **Android Mobile** (with Windows icon assets prepared).

Core capabilities:
1. Save web URLs with automatic Open Graph & social media preview extraction (title, description, thumbnail).
2. Cache thumbnails locally on disk and store link metadata in a local SQLite database (`sqflite`).
3. Edit any field (title, description, category, tags, custom thumbnail via URL or local file) before and after saving.
4. Search, filter by category/tag, sort (newest, oldest, title A–Z), and switch between Masonry Grid and List layouts.
5. Sync directly online via **Google Drive API v3** (`LinkVault/link_vault_sync.json`) using user-supplied OAuth 2.0 Desktop credentials (no backend server).
6. Export/import portable JSON backups with embedded Base64 thumbnails.

---

## 2. Directory & File Map

```text
link_vault_flutter/
├── lib/
│   ├── main.dart                                  # Dependency wiring, BlocProvider, MaterialApp + theme toggle
│   ├── core/
│   │   └── theme/
│   │       └── app_theme.dart                     # Material 3 Light & Dark themes
│   ├── data/
│   │   ├── models/
│   │   │   └── link_item.dart                     # Immutable Equatable model + SQLite & JSON serializers
│   │   ├── datasources/
│   │   │   └── link_local_db.dart                 # SQLite DB (link_vault.db, table: links)
│   │   └── services/
│   │       ├── link_preview_service.dart          # Multi-UA OG/HTML scraper + Instagram embed fallback
│   │       ├── thumbnail_cache_service.dart       # Disk image downloader, MIME validator, cleanup
│   │       ├── backup_service.dart                # Manual JSON export/import with Base64 thumbnails
│   │       ├── json_sync_service.dart             # Two-way merge engine (updatedAt + deletedIds tombstones)
│   │       └── google_drive_sync_service.dart     # OAuth 2.0 loopback + Redirect URL fallback + Drive v3 API
│   ├── logic/
│   │   └── links_cubit.dart                       # LinksCubit, LinksState, LinkDraft, LinkSortOrder
│   └── presentation/
│       ├── screens/
│       │   └── home_screen.dart                   # Responsive shell (Drawer/Sidebar, Masonry grid, search/sort)
│       └── widgets/
│           ├── sidebar.dart                       # Brand header, categories/tags, Drive sync card & dialog
│           ├── link_card.dart                     # Adaptive Masonry card + compact mobile/desktop list card
│           ├── thumbnail_view.dart                # Local-file-first image widget with adaptive aspect ratio
│           └── add_edit_link_dialog.dart          # Preview fetcher, tag chips, local/URL thumbnail picker
├── assets/
│   └── icon/
│       ├── app_icon.png                           # Transparent squircle icon (macOS / foreground / in-app)
│       ├── app_icon_mobile.png                    # Full-bleed opaque icon (Android launcher)
│       └── app_icon.ico                           # Windows icon asset
├── macos/                                         # macOS Runner (deployment target 12.0, arm64 release config)
├── android/                                       # Android Runner (INTERNET, cleartext loopback, URL queries)
├── build_releases.sh                              # One-command macOS .app + Android .apk release builder
├── setup_macos.sh                                 # Initial macOS scaffolding helper
├── README.md                                      # Public repository README
└── AI_CONTEXT.md                                  # This technical reference
```

---

## 3. State Management & Data Architecture

### State (`lib/logic/links_cubit.dart`)
- Uses `flutter_bloc` (`LinksCubit` + `LinksState` extending `Equatable`).
- `LinksState` tracks:
  - `allLinks`, `isLoading`, `isBusy`, `isSyncing`
  - Google Drive status: `isGoogleDriveConnected`, `googleDriveEmail`, `googleDriveLastSyncedAt`, `savedClientId`, `savedClientSecret`
  - Local JSON sync status (optional legacy/companion target): `syncFilePath`, `lastSyncedAt`
  - UI filters & view: `searchQuery`, `selectedCategory`, `selectedTag`, `sortOrder`, `isGridView`, `isDarkMode`
  - One-shot snackbar notifications: `feedbackMessage`, `feedbackIsError`, `feedbackNonce`
- On startup (`loadLinks()`):
  1. Loads all rows from SQLite.
  2. Loads `SyncConfig` (`link_vault_sync_config.json`) and `GoogleDriveAuthState` (`link_vault_gdrive_auth.json`).
  3. Automatically runs `syncWithGoogleDrive(silentIfNoChanges: true)` if connected.
- Every CRUD mutation (`addLink`, `updateLink`, `deleteLink`, `importBackup`) updates SQLite first, emits updated state, then pushes to connected sync targets via `_pushToAllSyncTargets(links)`.

### Local SQLite Schema (`lib/data/datasources/link_local_db.dart`)
- Database file: `<ApplicationSupportDirectory>/link_vault.db` (version `1`).
- Table: `links`
  - `id TEXT PRIMARY KEY` (UUID v4)
  - `url TEXT NOT NULL`
  - `title TEXT NOT NULL`
  - `description TEXT NOT NULL`
  - `category TEXT NOT NULL`
  - `tags TEXT NOT NULL` (JSON-encoded `List<String>`)
  - `thumbnail_url TEXT`
  - `thumbnail_local_path TEXT`
  - `created_at INTEGER NOT NULL` (epoch ms)
  - `updated_at INTEGER NOT NULL` (epoch ms)
- Indexes: `idx_links_category(category)`, `idx_links_created(created_at DESC)`.

---

## 4. Key Subsystems & Design Decisions

### A. Link Preview Engine (`link_preview_service.dart`)
- Social platforms (Instagram, Facebook, X/Twitter) often block standard browser user-agents or return generic login/logo pages.
- **Strategy implemented:**
  - Rotates crawler User-Agents (`WhatsApp/2.23.20.0`, `facebookexternalhit/1.1`, `Twitterbot/1.0`, desktop Chrome).
  - Parses Open Graph (`og:title`, `og:description`, `og:image`), Twitter Card (`twitter:*`), and standard HTML `<title>` / `<meta name="description">` tags.
  - Filters out generic placeholder/logo URLs (e.g., Instagram/Facebook static brand icons).
  - Includes an **Instagram `/embed/captioned/` fallback** for Reels/Posts when the main page omits caption or media tags.
- `ThumbnailCacheService` validates HTTP `Content-Type` (`image/*`) before writing bytes to disk so HTML error pages are never cached as corrupt thumbnails.

### B. Google Drive Sync & Two-Way Merge (`google_drive_sync_service.dart` + `json_sync_service.dart`)
- **Cloud Storage Layout:** Creates a folder named `LinkVault` in Google Drive and stores a single file `link_vault_sync.json` inside it (multipart create on first upload, `uploadType=media` PATCH on updates).
- **Scopes:** `drive.file` + `userinfo.email` (constructed via `Uri.https`).
- **Two-Way Merge Rules (`JsonSyncService`):**
  - Compares local links, remote links, and deletion tombstones (`deletedIds: Map<String, DateTime>`).
  - Newer `updatedAt` wins per link `id`.
  - If a link ID exists in `deletedIds` with a timestamp newer than the item's `updatedAt`, it is deleted locally (along with its cached thumbnail file).
  - Thumbnails are embedded as Base64 in the sync JSON and restored into local disk cache on the receiving device.
- **OAuth 2.0 Flow & Android MIUI/HyperOS Workaround:**
  - Uses a single Google Cloud **Desktop App** OAuth Client ID + Secret across both macOS and Android.
  - Binds a local `HttpServer` on `InternetAddress.anyIPv4` (random port, `shared: true`), opens `accounts.google.com` via `LaunchMode.externalApplication` on macOS and `LaunchMode.inAppBrowserView` (Chrome Custom Tabs) on Android, and ignores non-OAuth requests like `/favicon.ico`.
  - **Known Android Issue:** On Xiaomi (MIUI/HyperOS) and some strict Android ROMs, Chrome Custom Tabs runs in Chrome's process and blocks loopback connections to `127.0.0.1:<port>`, causing `ERR_CONNECTION_REFUSED` even after Google approves and redirects with a valid `code`.
  - **Implemented Solution:**
    - Credentials (`clientId`, `clientSecret`) are persisted immediately before launching the browser.
    - `completeSignInFromRedirectUrl(...)` parses the copied browser redirect URL, extracts both the exact `redirect_uri` (scheme + host + port) and `code`, closes any pending `_activeServer`, and exchanges the code directly at `oauth2.googleapis.com/token`.
    - Exposed in `sidebar.dart` (`_showConnectGoogleDriveDialog`) with a 1-tap clipboard paste button and **Complete with URL** action.
    - Once completed, the `refresh_token` is saved in `link_vault_gdrive_auth.json` and `_ensureAccessToken()` refreshes access tokens automatically forever.

### C. Responsive UI Breakpoints (`home_screen.dart`, `sidebar.dart`, `link_card.dart`, `add_edit_link_dialog.dart`)
- **Phone (`width < 600px`):**
  - Sidebar moves into a `Drawer` (`Sidebar(isDrawer: true)`).
  - Two-row compact header + `FloatingActionButton` for adding links.
  - 1-column Masonry grid or compact horizontal list card.
  - Stacked form fields in `AddEditLinkDialog`.
- **Tablet (`600px <= width < 840px`):**
  - Drawer navigation + 2-column Masonry grid.
- **Desktop (`width >= 840px`):**
  - Persistent 260px left `Sidebar` + dynamic 2–5 column Masonry grid.

---

## 5. Platform Configuration & Known Build Gotchas

### macOS (`macos/`)
1. **Deployment Target:** Set to `12.0` in `macos/Runner.xcodeproj/project.pbxproj` and `macos/Podfile` (including `post_install` hook) to satisfy modern plugin requirements.
2. **Apple Silicon Release Build Fix:** `macos/Runner/Configs/Release.xcconfig` includes `ARCHS = arm64` and `EXCLUDED_ARCHS = x86_64` to prevent Flutter 3.32's `release_unpack_macos` universal binary build failure on M-series Macs.
3. **App Sandbox Disabled:** Both `macos/Runner/DebugProfile.entitlements` and `macos/Runner/Release.entitlements` set `com.apple.security.app-sandbox` to `false` so local HTTP loopback OAuth, arbitrary JSON file linking via `file_picker`, and outbound network requests work smoothly for personal desktop usage. (If targeting the Mac App Store in the future, re-enable sandbox and add `com.apple.security.network.client`, `com.apple.security.network.server`, and user-selected file entitlements.)

### Android (`android/`)
1. **`AndroidManifest.xml`:**
   - Includes `android.permission.INTERNET`.
   - Includes `android:usesCleartextTraffic="true"` (for loopback `127.0.0.1` OAuth redirect).
   - Includes `<queries>` intents for `https` and `http` schemes (required by `url_launcher` on Android 11+).
   - App label set to `LinkVault`.
2. **Launcher Icons:** Configured in `pubspec.yaml` under `flutter_launcher_icons` (`android: true`, `macos: generate: true`, `ios: false`, `windows: generate: false`). Regenerate with `dart run flutter_launcher_icons`.

---

## 6. Public Repo & Security Checklist

- **No hardcoded secrets:** OAuth Client IDs, Client Secrets, emails, and tokens are never committed to the repository.
- **`.gitignore` protections:** Ignores `/build/`, `/release/`, `*.jks`, `*.keystore`, `key.properties`, `link_vault_gdrive_auth.json`, and `link_vault_sync_config.json`.
- **Release binaries:** Keep `LinkVault.app` and `LinkVault-android.apk` out of git history; attach them to GitHub Releases if distributing publicly.

---

## 7. Suggested Next Improvements (Roadmap)

- **Android Share Sheet Integration:** Register an `ACTION_SEND` intent filter (e.g., via `receive_sharing_intent`) so users can share links directly from Instagram, YouTube, or Chrome into LinkVault.
- **Native Android Google Sign-In / Custom URL Scheme (`app_links`):** Optional alternative to loopback OAuth for zero-copy Android sign-in if registering an Android OAuth client with SHA-1 fingerprint.
- **Automated Tests:** Add unit tests for `JsonSyncService` merge/tombstone logic, `LinkPreviewService` HTML parsing, and widget tests for responsive breakpoints.
- **Windows / Linux Desktop Support:** Run `flutter create --platforms=windows .`, enable `windows.generate: true` in `pubspec.yaml`, and add `sqflite_common_ffi` initialization for Windows/Linux.
- **Encrypted Sync Payload:** Optional client-side passphrase encryption before uploading `link_vault_sync.json` to Google Drive.
