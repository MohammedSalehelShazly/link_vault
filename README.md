<p align="center">
  <img src="assets/icon/app_icon.png" width="110" alt="LinkVault Logo" />
</p>

<h1 align="center">LinkVault</h1>

<p align="center">
  <strong>A fast, offline-first personal link manager for macOS and Android with rich social previews, local thumbnail caching, SQLite storage, and direct Google Drive sync.</strong>
</p>

<p align="center">
  <code>Flutter 3.32+</code> &bull;
  <code>Dart 3.8+</code> &bull;
  <code>macOS Desktop</code> &bull;
  <code>Android Mobile</code> &bull;
  <code>Offline-First SQLite</code> &bull;
  <code>Google Drive API v3</code>
</p>

---

## Features

- **Automatic Rich Link Previews (Open Graph & Social Media)**
  - Fetches titles, descriptions, and thumbnails automatically when pasting any URL.
  - Multi-User-Agent crawler strategy with Instagram embed fallback and generic-logo filtering so Instagram Reels, Facebook posts, articles, and YouTube links render real previews.
- **Offline-First Storage & Local Thumbnail Cache**
  - Stores all bookmarks in a local SQLite database (`sqflite`) with instant search, sorting, categories, and tags.
  - Downloads and caches thumbnails locally on disk so your vault loads instantly even without an internet connection, and automatically cleans up cached files on delete.
- **Adaptive Masonry Cards & RTL/LTR Support**
  - WhatsApp-style adaptive cards that preserve each thumbnail's natural aspect ratio.
  - Automatic text direction detection for Arabic (RTL) and English (LTR) titles and descriptions.
- **Full Editing Control**
  - Edit title, description, category, tags, or replace/remove the thumbnail (via URL or local image picker) both before and after saving.
- **Direct Two-Way Google Drive Sync (Bring Your Own OAuth)**
  - Syncs `LinkVault/link_vault_sync.json` directly to your own Google Drive using Google Drive API v3 (no third-party backend server required).
  - Timestamp-based two-way merge (`updatedAt`) with deletion tombstones (`deletedIds`) and embedded Base64 thumbnail restoration across devices.
  - Includes a built-in **Redirect URL fallback** on Android for devices (such as Xiaomi MIUI/HyperOS) where loopback redirects to `127.0.0.1` are blocked by the system browser.
- **Responsive Across Devices & Themes**
  - Tailored layouts for **Phones** (`<600px`: drawer, floating action button, compact list/1-column grid), **Tablets** (`600–839px`: 2-column grid), and **Desktop** (`>=840px`: persistent sidebar, 2–5 column Masonry grid).
  - Full Light Mode and Dark Mode support.
- **Portable JSON Backup & Restore**
  - Export and import your entire vault (including cached thumbnails) as a single JSON file at any time.

---

## Screenshots

> Add your own sanitized screenshots into `docs/screenshots/` before publishing (avoid capturing personal/private links).

| Desktop Home | Add / Edit Link |
| :---: | :---: |
| ![Desktop Home](docs/screenshots/desktop-1.png) | ![Add Link](docs/screenshots/desktop-2.png) |

| Mobile Home | Add / Edit Link |
| :---: | :---: |
| ![Mobile Home](docs/screenshots/mobile-1.jpg) | ![Add Link](docs/screenshots/mobile-2.jpg) |

---

## Tech Stack

| Layer | Package / Tool |
| :--- | :--- |
| Framework | Flutter (`flutter_bloc` / `Cubit` + `equatable`) |
| Local Database | `sqflite`, `path_provider`, `path` |
| Networking & Parsing | `dio`, `html` |
| Cloud Sync | Google Drive API v3 (`drive.file` scope, OAuth 2.0 loopback flow) |
| File & URL Utilities | `file_picker`, `url_launcher`, `uuid` |
| App Icons | `flutter_launcher_icons` |

---

## Getting Started

### Prerequisites

- Flutter SDK (`>=3.3.0`, tested with Flutter 3.32.7 / Dart 3.8.1)
- **For macOS builds:** Xcode + CocoaPods (`macOS 12.0+` deployment target)
- **For Android builds:** Android SDK & Java 17+

### Run Locally

```bash
git clone <your-repo-url>
cd link_vault_flutter
flutter pub get
```

Run on macOS:
```bash
flutter run -d macos
```

Run on Android:
```bash
flutter run -d android
```

---

## Setting Up Google Drive Sync (Optional)

LinkVault has **no hardcoded API keys or backend servers**. Each user connects their own Google Cloud OAuth 2.0 Desktop credentials inside the app:

1. Open **Google Cloud Console** (`console.cloud.google.com`) and create a project.
2. Enable the **Google Drive API**.
3. Configure the **OAuth consent screen** (External -> Testing -> add your own Gmail under **Test users**).
4. Create an **OAuth Client ID** of type **Desktop app** and copy the **Client ID** and **Client Secret**.
5. In LinkVault, open **Connect Google Drive** in the sidebar, paste your Client ID & Client Secret, and tap **Sign in**.
   - **Android Note (Xiaomi / MIUI / HyperOS):** If the browser displays `127.0.0.1 refused to connect` after you tap **Continue**, copy the full URL from the browser address bar, close the browser tab, reopen **Connect Google Drive**, paste the URL into **Redirect URL**, and tap **Complete with URL**. This is only needed once; a persistent refresh token is saved locally afterward.

---

## Building Release Binaries

A helper script (`build_releases.sh`) builds both `LinkVault.app` (macOS) and `LinkVault-android.apk` (Android) into `release/`:

```bash
chmod +x build_releases.sh
./build_releases.sh
```

Or build Android APK only:
```bash
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk release/LinkVault-android.apk
```

---

## Privacy & Security

- All bookmarks, thumbnails, and OAuth tokens are stored strictly locally in your device's application support directory (`link_vault.db`, `link_vault_gdrive_auth.json`, `link_vault_sync_config.json`).
- Google Drive sync uses the restricted `drive.file` scope, meaning LinkVault can only access the `LinkVault/link_vault_sync.json` file it creates.
- No analytics, telemetry, or third-party servers are used.

---

## AI & Contributor Reference

For a complete technical breakdown of the architecture, database schema, sync algorithm, and platform-specific fixes, see [`AI_CONTEXT.md`](AI_CONTEXT.md).
