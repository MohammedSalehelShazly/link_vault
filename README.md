<p align="center">
  <img src="assets/icon/app_icon.png" width="110" alt="Link vault Logo" />
</p>

<h1 align="center">Link vault</h1>

<p align="center">
  <strong>A fast, offline-first personal link manager for Web, macOS, Windows, Linux, and Android with rich social previews, bilingual Arabic/English support, custom drag-and-drop ordering, local thumbnail caching, and direct Google Drive sync.</strong>
</p>

<p align="center">
  <code>Flutter 3.32+</code> &bull;
  <code>Dart 3.8+</code> &bull;
  <code>Web</code> &bull;
  <code>macOS</code> &bull;
  <code>Windows</code> &bull;
  <code>Linux</code> &bull;
  <code>Android</code> &bull;
  <code>Google Drive API v3</code>
</p>

---

## Features

- **Automatic Rich Link Previews (Open Graph & Social Media)**
  - Fetches titles, descriptions, and thumbnails automatically when pasting any URL.
  - Native platforms use a multi-User-Agent crawler strategy with Instagram embed fallback and generic-logo filtering.
  - **Flutter Web** routes preview and thumbnail requests through a hardened **Cloudflare Worker** (`/preview` and `/image`) for CORS-safe previews, with a local debug fallback.
- **Offline-First Storage & Local Auto-Save**
  - Stores all bookmarks in local SQLite (`sqflite` / `sqflite_common_ffi` on native, `SharedPreferences` on Web) with instant search, sorting, categories, and tags.
  - Downloads and caches thumbnails locally on disk with automatic cleanup on delete.
  - Native devices automatically maintain a visible local JSON sync file so your vault stays backed up offline without manual exports.
- **Bilingual Arabic & English UI + Persistent Preferences**
  - Instant one-tap switching between **Arabic (RTL)** and **English (LTR)** with **IBM Plex Sans Arabic** typography (`google_fonts`) and automatic per-card text direction detection.
  - Persists Light/Dark theme, language, and sort order across sessions.
- **Link Detail Sheet & Smart Taxonomy Management**
  - Tap any card to open a responsive **Link Detail Sheet** with an animated in-place **Edit** mode.
  - Smart category selector (scrollable chips + live autocomplete) and inline tag chips inside the tag input field.
  - Rename or delete categories (safely moves affected links to *Uncategorized*) and tags directly from the sidebar.
- **Custom Drag-and-Drop Reordering**
  - Sort by *Newest*, *Oldest*, *Title (A–Z)*, or **Custom Order** — long-press any card to enter reorder mode, drag items into place, and sync the order across devices.
- **Direct Two-Way Google Drive Sync**
  - Syncs `LinkVault/link_vault_sync.json` directly to your own Google Drive using Google Drive API v3 (`drive.file` scope — no third-party database server).
  - Timestamp-based two-way merge (`updatedAt`) with deletion tombstones (`deletedIds`) and Base64 thumbnail sync.
  - One-tap Google Sign-In on **Android** and **Web**, and OAuth 2.0 loopback flow on **Desktop**.
- **Polished Web Experience**
  - Zero-dependency pure HTML/CSS **UI Blocks Assembly** pre-loader in `web/index.html` with synchronous pre-paint Light/Dark theme synchronization (zero flash) and reduced-motion support.
- **Portable JSON Backup & Restore**
  - Export and import your entire vault (including cached thumbnails) as a single JSON file on both native platforms and Web.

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
| Framework & State | Flutter (`flutter_bloc` / `Cubit` + `equatable`) |
| Local Storage | `sqflite`, `sqflite_common_ffi`, `sqlite3_flutter_libs`, `shared_preferences`, `path_provider` |
| Networking & Parsing | `dio`, `html`, `web` |
| Typography & L10n | `flutter_localizations`, `google_fonts` (`IBM Plex Sans Arabic`) |
| Cloud Sync & Auth | `google_sign_in`, Google Drive API v3 (`drive.file` scope) |
| Web Preview Proxy | Cloudflare Workers (`cloudflare_worker/worker.js` + Workers Rate Limiting) |
| Utilities & Icons | `file_picker`, `url_launcher`, `uuid`, `flutter_launcher_icons` |

---

## Getting Started

### Prerequisites

- Flutter SDK (`>=3.3.0`, tested with Flutter 3.32.7 / Dart 3.8.1)
- **macOS:** Xcode + CocoaPods (`macOS 12.0+`)
- **Android:** Android SDK & Java 17+
- **Web Preview Proxy (optional for production Web):** Cloudflare account + `wrangler`

### Run Locally

```bash
git clone <your-repo-url>
cd link_vault_flutter
flutter pub get
```

Run on your target platform:
```bash
flutter run -d chrome    # Web
flutter run -d macos     # macOS
flutter run -d windows   # Windows
flutter run -d android   # Android
```

---

## Setting Up Google Drive Sync & Web Proxy

Link vault has **no hardcoded secrets**. Credentials are injected at build time via `--dart-define` or entered inside the app on desktop:

### 1. Google Cloud Console Setup
1. Create a project in **Google Cloud Console** (`console.cloud.google.com`).
2. Enable both **Google Drive API** and **Google People API** (People API is required by `google_sign_in` on Web to read the signed-in user's profile/email).
3. Configure the **OAuth consent screen** (`drive.file` and `userinfo.email` scopes).
4. Create OAuth Client IDs:
   - **Web application** (for Flutter Web): add your production origin under **Authorized JavaScript origins** and pass `GDRIVE_WEB_CLIENT_ID` via `--dart-define` (or GitHub Actions Secrets). Never pass a Client Secret to Flutter Web.
   - **Desktop app** (for macOS/Windows/Linux): store in a local gitignored `.env.gdrive` file or enter in the sidebar dialog.

### 2. Cloudflare Worker (Flutter Web Previews)
Deploy the hardened preview & thumbnail proxy from `cloudflare_worker/`:
```bash
cd cloudflare_worker
npx wrangler deploy
```
Configure `ALLOWED_ORIGINS` in `wrangler.toml` (or Cloudflare Dashboard) to match your production web origin. The worker enforces SSRF-safe manual redirect validation, private-IP blocking, raster-only MIME filtering, size caps, and separate rate limits for `/preview` (60/min) and `/image` (300/min).

---

## Building & CI/CD

- **GitHub Actions (`.github/workflows/`):**
  - `deploy-web.yml` — builds and deploys Flutter Web to GitHub Pages with `GDRIVE_WEB_CLIENT_ID` and `PREVIEW_WORKER_URL`.
  - `build-windows.yml` — builds Windows desktop release artifacts.
  - `build-linux.yml` — builds Linux desktop release artifacts.
- **Local macOS + Android release script:**
  ```bash
  chmod +x build_releases.sh
  ./build_releases.sh
  ```

---

## Privacy & Security

- **Zero hardcoded secrets:** `.env.gdrive`, keystores, and local auth files are excluded via `.gitignore`.
- **In-memory Web tokens:** On Flutter Web, Google Drive access tokens stay strictly in memory (never written to `localStorage`) and automatically handle `401` session expiration.
- **Strict input & file hardening:** URL scheme validation (`http`/`https` only) across link launching, previews, imports, and sync; path-traversal protection and 10 MB / 15 MB caps on cached thumbnails and JSON imports; SVG/non-image blocking in both the app and Cloudflare Worker.
- **Minimal Google Drive scope:** Uses `drive.file`, limiting access exclusively to `LinkVault/link_vault_sync.json`.

---

## AI & Contributor Reference

For a complete technical breakdown of the architecture, database schema, security controls, sync engine, and platform gotchas, see [`AI_CONTEXT.md`](AI_CONTEXT.md).
