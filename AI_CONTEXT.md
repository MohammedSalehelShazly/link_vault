# Link vault — Technical Handoff & AI Context Reference

> **Purpose:** Complete engineering reference for AI assistants and contributors working on **Link vault** (`link_vault`, v1.1.0+2). Read this before making architectural, sync, web, security, or platform-build changes.

---

## 1. Project Overview

**Link vault** is an offline-first, cross-platform personal link manager built with **Flutter** targeting **Flutter Web**, **macOS Desktop**, **Windows Desktop**, **Linux Desktop**, and **Android Mobile**.

Core capabilities:
1. Save web URLs with automatic Open Graph & social media preview extraction (title, description, thumbnail), backed by a hardened **Cloudflare Worker** on Web and a multi-UA scraper on native platforms.
2. Offline-first persistence (`sqflite` / `sqflite_common_ffi` on native; `SharedPreferences` on Web) with disk thumbnail caching and an automatic visible local JSON sync file on native devices.
3. Full **Arabic (RTL) & English (LTR)** localization with persistent locale, Light/Dark theme, and sort-order preferences, using `IBM Plex Sans Arabic` (`google_fonts`).
4. Responsive **Link Detail Sheet** with animated in-place editing, **Smart Taxonomy Fields** (scrollable category chips + autocomplete, inline tag chips), and full category/tag rename & delete management.
5. **Custom drag-and-drop reordering** (`sortOrder` persisted in SQLite v2 and synced via JSON).
6. Direct two-way **Google Drive API v3** sync (`LinkVault/link_vault_sync.json`) using one-tap `google_sign_in` on Android & Web and OAuth 2.0 loopback on Desktop.
7. Portable JSON backup/restore (with Base64 thumbnails) and security hardening across URL handling, caching, imports, Web tokens, and the Cloudflare Worker.

---

## 2. Directory & File Map

```text
link_vault_flutter/
├── lib/
│   ├── main.dart                                  # DI wiring, BlocProvider, MaterialApp (locale & theme)
│   ├── core/
│   │   ├── l10n/
│   │   │   └── app_strings.dart                   # Bilingual Arabic/English strings & category display helper
│   │   ├── platform/
│   │   │   ├── platform_io.dart                   # Conditional export (web vs native)
│   │   │   ├── platform_io_native.dart            # Native FS, SQLite FFI init, desktop loopback OAuth
│   │   │   └── platform_io_web.dart               # Web Blob JSON download via package:web
│   │   ├── security/
│   │   │   └── url_security.dart                  # SecurityUtils: http/https scheme validation & file token sanitization
│   │   └── theme/
│   │       └── app_theme.dart                     # Material 3 Light/Dark themes + IBM Plex Sans Arabic typography
│   ├── data/
│   │   ├── models/
│   │   │   └── link_item.dart                     # Immutable Equatable model (incl. sortOrder) + SQLite/JSON serializers
│   │   ├── datasources/
│   │   │   └── link_local_db.dart                 # SQLite DB v2 on native / SharedPreferences fallback on Web
│   │   └── services/
│   │       ├── link_preview_service.dart          # Multi-UA OG scraper (native) + Cloudflare Worker / Microlink (Web)
│   │       ├── thumbnail_cache_service.dart       # Path-traversal-safe disk cache, MIME allowlist, 10 MB cap
│   │       ├── backup_service.dart                # JSON export/import with Base64 thumbnails & URL validation
│   │       ├── json_sync_service.dart             # Two-way merge engine (updatedAt + deletedIds tombstones)
│   │       └── google_drive_sync_service.dart     # One-tap Android/Web + Desktop OAuth, 401 retry, Drive v3 API
│   ├── logic/
│   │   └── links_cubit.dart                       # LinksCubit, LinksState, LinkDraft, LinkSortOrder, 15 MB import cap
│   └── presentation/
│       ├── screens/
│       │   └── home_screen.dart                   # Responsive shell, Masonry/List views, Drag-and-Drop Reorder Mode
│       └── widgets/
│           ├── sidebar.dart                       # Brand header, locale/theme toggles, Drive sync, categories/tags CRUD
│           ├── link_card.dart                     # Adaptive Masonry card + compact mobile/desktop list card
│           ├── link_detail_sheet.dart             # View/Edit animated detail sheet (bottom sheet / centered dialog)
│           ├── smart_taxonomy_fields.dart         # Scrollable category row + autocomplete & inline tag chips
│           ├── text_prompt_dialog.dart            # Self-contained stateful prompt dialog (prevents disposed controller errors)
│           ├── thumbnail_view.dart                # Local-file / data-URI / Worker-proxied Web image widget
│           └── add_edit_link_dialog.dart          # Add/Edit dialog with preview fetch, smart taxonomy & thumbnail picker
├── web/
│   ├── index.html                                 # Pure HTML/CSS "UI Blocks Assembly" pre-loader + pre-paint theme sync + meta tags
│   ├── manifest.json                              # PWA manifest
│   └── favicon.png / icons/                       # Web & PWA icons
├── cloudflare_worker/
│   ├── worker.js                                  # Hardened /preview & /image proxy (SSRF-safe, MIME/size caps, CORS, rate limits)
│   └── wrangler.toml                              # Worker config (ALLOWED_ORIGINS + PREVIEW_RATE_LIMITER & IMAGE_RATE_LIMITER)
├── .github/workflows/
│   ├── deploy-web.yml                             # Automated GitHub Pages Flutter Web deployment
│   ├── build-windows.yml                          # Windows desktop release workflow
│   └── build-linux.yml                            # Linux desktop release workflow
├── assets/icon/                                   # app_icon.png, app_icon_mobile.png, app_icon.ico
├── macos/ / windows/ / android/                   # Platform runners
├── build_releases.sh                              # Local macOS .app + Android .apk release builder
├── README.md                                      # Public repository README
└── AI_CONTEXT.md                                  # This technical reference
```

---

## 3. State Management, Persistence & Database Schema

### State (`lib/logic/links_cubit.dart`)
- Uses `flutter_bloc` (`LinksCubit` + `LinksState` extending `Equatable`).
- Persisted `SharedPreferences` keys:
  - `link_vault_dark_mode_v1` (bool — also read synchronously by `web/index.html` as `flutter.link_vault_dark_mode_v1` before first paint)
  - `link_vault_locale_v1` (`'ar'` or `'en'`)
  - `link_vault_sort_order_v1` (`newest`, `oldest`, `titleAsc`, `custom`)
- Startup sequence (`loadLinks()`):
  1. Immediately loads saved preferences, local links, and local sync config so the UI renders local data with zero network delay (even when signed out on Web).
  2. On native platforms, ensures a default visible auto-save JSON file path (`getDefaultLocalSyncFilePath()`) if none is configured.
  3. Restores Google Drive auth non-blockingly (`_driveSyncService.loadAuth()`) and runs silent background sync only when connected.
- Every CRUD, taxonomy rename/delete, or custom-order save updates local storage first, emits state, and pushes to connected sync targets via `_pushToAllSyncTargets(links)`.

### Local Storage (`lib/data/datasources/link_local_db.dart`)
- **Native (macOS/Windows/Linux/Android):** SQLite database `<ApplicationSupportDirectory>/link_vault.db` (version `2`; uses `sqflite_common_ffi` on desktop).
  - Table `links`: `id` (TEXT PK), `url`, `title`, `description`, `category`, `tags` (JSON array), `thumbnail_url`, `thumbnail_local_path`, `sort_order` (INTEGER nullable, added in v2), `created_at` (epoch ms), `updated_at` (epoch ms).
  - All queries use parameterized `whereArgs` (no raw string interpolation).
- **Web:** Stores serialized JSON items in `SharedPreferences` and supports Base64 `data:image/...` custom thumbnails.

---

## 4. Key Subsystems & Architectural Decisions

### A. Link Previews & Hardened Cloudflare Worker (`link_preview_service.dart`, `cloudflare_worker/`)
- **Native:** Rotates crawler User-Agents (`WhatsApp`, `facebookexternalhit`, `Twitterbot`, desktop Chrome) + Instagram `/embed/captioned/` fallback + generic-logo filtering.
- **Web:** Calls `PREVIEW_WORKER_URL` (`/preview?url=...` and `/image?url=...`) injected via `--dart-define`. Falls back to Microlink if `PREVIEW_WORKER_URL` is unset (e.g., local `flutter run -d chrome`).
- **Cloudflare Worker Hardening (`cloudflare_worker/worker.js` & `wrangler.toml`):**
  - `safeFetch()` uses `redirect: 'manual'` (max 5 hops) and re-validates every hop with `isSafeExternalUrl()` + `isPrivateHost()` (blocks IPv4 loopback/private/link-local/CGNAT `100.64.0.0/10`, IPv6 `::1`/`fc`/`fd`/`fe80`/`::ffff:`, `metadata.google.internal`, `.local`, `.internal`).
  - Strict raster MIME allowlist (`ALLOWED_IMAGE_MIME_TYPES` blocks `image/svg+xml`, HTML, JS), response size caps (`MAX_HTML_BYTES = 2 MB`, `MAX_IMAGE_BYTES = 5 MB`), `GET`-only enforcement, and security headers (`X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, `Content-Security-Policy: default-src 'none'; sandbox` on `/image`).
  - `ALLOWED_ORIGINS` restricts cross-origin access (normalizes trailing slashes, checks both `Origin` and `Referer` for `<img>` requests).
  - Separate Cloudflare Workers Rate Limiting bindings: `PREVIEW_RATE_LIMITER` (`namespace_id = "1001"`, 60 req/60s) and `IMAGE_RATE_LIMITER` (`namespace_id = "1002"`, 300 req/60s) so loading 60+ card thumbnails never hits `429`.

### B. Google Drive Sync & Web OAuth Gotchas (`google_drive_sync_service.dart` + `json_sync_service.dart`)
- **Cloud Layout:** `LinkVault/link_vault_sync.json` via Drive API v3 (`drive.file` + `userinfo.email` scopes).
- **Two-Way Merge (`JsonSyncService`):** Per-ID `updatedAt` wins; `deletedIds` tombstones propagate deletions across devices; Base64 thumbnails restore locally.
- **Web Sign-In & Session Lifecycle:**
  - Uses `google_sign_in` (`^6.2.2`) with `--dart-define=GDRIVE_WEB_CLIENT_ID=...`.
  - **Google Cloud requirement:** Both **Google Drive API** and **Google People API** (`people.googleapis.com`) must be enabled in the Google Cloud project (`google_sign_in_web` calls People API during `signIn()`).
  - **Single-popup rule on Web:** `_googleSignIn` already includes `_driveScope` in its initial `scopes`. Do **not** call `requestScopes()` unconditionally after `await _googleSignIn.signIn()` or during background refresh on Web, otherwise browsers block the second popup ("Pop-ups blocked").
  - **In-memory Web tokens:** `_saveAuth()` intentionally writes `null` for `accessToken`/`refreshToken`/`tokenExpiry` on Web so OAuth tokens are never stored in `localStorage`. On page load, `loadAuth()` tries `signInSilently().timeout(4s)` and clears the session cleanly if unavailable.
  - **401 Recovery:** `_runWithAuthRetry()` wraps `downloadSyncJson()` and `uploadSyncJson()`, retries once with `forceRefresh: true` on `401`, and otherwise clears the expired session and throws `GoogleDriveSessionExpiredException` (handled in `LinksCubit` with a localized prompt to sign in again).

### C. Flutter Web Pre-Loader (`web/index.html`)
- Zero-dependency pure HTML/CSS **"UI Blocks Assembly"** animation mirroring `HomeScreen` (sidebar, toolbar, 3-column masonry grid; collapses sidebar on mobile `<= 560px`).
- Synchronous pre-paint `<script>` reads `localStorage.getItem('flutter.link_vault_dark_mode_v1')` with `prefers-color-scheme` fallback and sets `data-theme` + root `backgroundColor` before first paint to eliminate any light/dark flash.
- Respects `@media (prefers-reduced-motion: reduce)` and removes `#lv-splash` smoothly on `flutter-first-frame`.

### D. UI, Typography & Lifecycle Rules
- **Typography (`app_theme.dart`):** `IBM Plex Sans Arabic` via `google_fonts` with `TextLeadingDistribution.even` to prevent vertical clipping/drift in Arabic & English controls.
- **Dialog Controllers (`text_prompt_dialog.dart`):** Never dispose a `TextEditingController` right after `showDialog` resolves while the route exit animation is still running; use `showTextPromptDialog(...)` or own controllers inside a `StatefulWidget` dialog.

---

## 5. Security Architecture & Pending Hardening Items

### Implemented Controls
- **No hardcoded secrets:** `deploy-web.yml` injects only public `GDRIVE_WEB_CLIENT_ID` and `PREVIEW_WORKER_URL`; `.env.gdrive` is gitignored.
- **URL Scheme Validation (`SecurityUtils`):** Enforces `http`/`https`-only URIs in `link_card.dart`, `link_detail_sheet.dart`, `link_preview_service.dart`, `backup_service.dart`, `json_sync_service.dart`, and `thumbnail_cache_service.dart`.
- **Cache & Import Bounds:** `ThumbnailCacheService` sanitizes `linkId` (`sanitizeFileToken`), enforces `p.isWithin(cacheDir, path)`, blocks `image/svg+xml`, and caps images at 10 MB; `LinksCubit.importBackup()` caps JSON files at 15 MB.
- **Web Headers:** `<meta name="referrer" content="strict-origin-when-cross-origin">` in `web/index.html`; `X-Content-Type-Options: nosniff` and sandboxed image CSP in `cloudflare_worker/worker.js`.

### Known Remaining Hardening Candidates (Require Explicit Approval Before Changing)
1. **Desktop Loopback OAuth (`platform_io_native.dart`):** Currently binds `InternetAddress.anyIPv4` without an OAuth `state` CSRF parameter and interpolates `authError` directly into HTML; tighten to `InternetAddress.loopbackIPv4` (`127.0.0.1`), add `state` verification, and HTML-escape error output.
2. **Android Cleartext Traffic (`AndroidManifest.xml`):** Currently `android:usesCleartextTraffic="true"` (trade-off if users save HTTP-only links on Android).
3. **HTTP Security Headers on Web Hosting:** GitHub Pages does not support custom HTTP response headers (`CSP`, `X-Frame-Options`, `HSTS`); migrating Web hosting to Cloudflare Pages (with a `_headers` file) enables full response-header hardening.

---

## 6. Platform Build Notes

- **macOS (`macos/`):** Deployment target `12.0`; `Release.xcconfig` pins `ARCHS = arm64` / `EXCLUDED_ARCHS = x86_64` for Apple Silicon release builds; App Sandbox disabled for personal desktop loopback OAuth and arbitrary local JSON file picking.
- **Windows / Linux:** Desktop builds run via GitHub Actions (`build-windows.yml`, `build-linux.yml`) using `sqflite_common_ffi`.
- **Android:** Requires `INTERNET` and `https`/`http` `<queries>` in `AndroidManifest.xml`. Regenerate launcher icons via `dart run flutter_launcher_icons`.
