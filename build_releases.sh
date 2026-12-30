#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

echo "==> Checking Flutter..."
if ! command -v flutter >/dev/null 2>&1; then
  if [ -x "$HOME/flutter/bin/flutter" ]; then
    export PATH="$HOME/flutter/bin:$PATH"
  else
    echo "Error: flutter not found in PATH."
    exit 1
  fi
fi

# 1. Create Android scaffolding if missing
if [ ! -d "android" ]; then
  echo "==> Creating Android platform files..."
  flutter create --platforms=android --project-name link_vault .
fi

# 2. Ensure AndroidManifest.xml has INTERNET permission & HTTPS browser queries
MANIFEST="android/app/src/main/AndroidManifest.xml"
if [ -f "$MANIFEST" ]; then
  echo "==> Patching AndroidManifest.xml (INTERNET permission & URL queries)..."
  python3 - "$MANIFEST" << 'PYEOF'
import sys
from pathlib import Path

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")

if "android.permission.INTERNET" not in text:
    text = text.replace(
        "<application",
        '    <uses-permission android:name="android.permission.INTERNET"/>\n    <application',
        1,
    )

if 'android:scheme="https"' not in text:
    https_query = """        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="https" />
        </intent>
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="http" />
        </intent>"""
    if "<queries>" in text:
        text = text.replace("<queries>", "<queries>\n" + https_query, 1)
    else:
        text = text.replace(
            "</manifest>",
            f"    <queries>\n{https_query}\n    </queries>\n</manifest>",
            1,
        )

path.write_text(text, encoding="utf-8")
PYEOF
fi

# 3. Ensure macOS deployment target is >= 12.0
if [ -f "macos/Runner.xcodeproj/project.pbxproj" ]; then
  python3 - << 'PYEOF'
import re
from pathlib import Path

pbx = Path("macos/Runner.xcodeproj/project.pbxproj")
pbx.write_text(
    re.sub(r"MACOSX_DEPLOYMENT_TARGET = 10\.\d+;", "MACOSX_DEPLOYMENT_TARGET = 12.0;", pbx.read_text())
)

podfile = Path("macos/Podfile")
if podfile.exists():
    text = re.sub(r"platform :osx,\s*'10\.\d+'", "platform :osx, '12.0'", podfile.read_text())
    hook = """    flutter_additional_macos_build_settings(target)
    target.build_configurations.each do |config|
      config.build_settings['MACOSX_DEPLOYMENT_TARGET'] = '12.0'
    end"""
    if "config.build_settings['MACOSX_DEPLOYMENT_TARGET']" not in text:
        text = text.replace("    flutter_additional_macos_build_settings(target)", hook)
    podfile.write_text(text)
PYEOF
fi

# 4. Install packages & generate Android + macOS launcher icons
echo "==> Running flutter pub get..."
flutter pub get

echo "==> Generating app icons for Android & macOS..."
dart run flutter_launcher_icons

# 5. Prepare release output folder
mkdir -p release

# 6. Build macOS Release .app (optionally reads .env.gdrive for one-tap desktop OAuth)
echo "==> Building macOS Release app..."
DART_DEFINES=()
if [ -f ".env.gdrive" ]; then
  # shellcheck disable=SC1091
  source ".env.gdrive"
  if [ -n "${GDRIVE_CLIENT_ID:-}" ] && [ -n "${GDRIVE_CLIENT_SECRET:-}" ]; then
    echo "    Loaded desktop OAuth credentials from .env.gdrive"
    DART_DEFINES+=("--dart-define=GDRIVE_CLIENT_ID=${GDRIVE_CLIENT_ID}")
    DART_DEFINES+=("--dart-define=GDRIVE_CLIENT_SECRET=${GDRIVE_CLIENT_SECRET}")
  fi
fi
(cd macos && pod install)
flutter build macos --release "${DART_DEFINES[@]}"

rm -rf "release/LinkVault.app" "release/Link vault.app"
cp -R "build/macos/Build/Products/Release/link_vault.app" "release/Link vault.app"
echo "    Saved: release/Link vault.app"

# 7. Build Android Release APK
echo "==> Building Android Release APK..."
flutter build apk --release

cp "build/app/outputs/flutter-apk/app-release.apk" "release/LinkVault-android.apk"
echo "    Saved: release/LinkVault-android.apk"

echo ""
echo "=========================================="
echo "Build complete! Output files in release/:"
ls -lh release/
echo "=========================================="
open release || true
