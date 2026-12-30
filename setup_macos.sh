#!/usr/bin/env bash
set -euo pipefail

echo "==> Checking Flutter installation..."
if ! command -v flutter >/dev/null 2>&1; then
  echo "Error: 'flutter' is not in PATH. Please install Flutter first."
  exit 1
fi

echo "==> Generating macOS desktop runner scaffolding..."
flutter create --platforms=macos --project-name link_vault .

patch_entitlements() {
  local plist_file="$1"
  if [ ! -f "$plist_file" ]; then
    echo "Warning: $plist_file not found, skipping."
    return
  fi

  echo "==> Patching entitlements in $plist_file..."
  python3 - "$plist_file" << 'PYEOF'
import plistlib
import sys
from pathlib import Path

path = Path(sys.argv[1])
with path.open("rb") as f:
    data = plistlib.load(f)

data["com.apple.security.network.client"] = True
data["com.apple.security.files.user-selected.read-write"] = True

with path.open("wb") as f:
    plistlib.dump(data, f)
PYEOF
}

patch_entitlements "macos/Runner/DebugProfile.entitlements"
patch_entitlements "macos/Runner/Release.entitlements"

echo "==> Installing Dart/Flutter dependencies..."
flutter pub get

echo ""
echo "Setup complete! Run the app on macOS with:"
echo "  flutter run -d macos"
