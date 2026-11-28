#!/usr/bin/env bash
set -euo pipefail

# Cold boot avoids restoring a broken network from an emulator snapshot.
# Applications and their data are preserved.
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
avd="${1:-Medium_Phone_API_35}"
if [[ ! -x "$sdk/emulator/emulator" ]]; then
  echo "SDK Android introuvable : définir ANDROID_HOME." >&2
  exit 1
fi
exec "$sdk/emulator/emulator" -avd "$avd" \
  -dns-server 8.8.8.8,8.8.4.4 -no-snapshot-load
