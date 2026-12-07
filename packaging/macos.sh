#!/usr/bin/env bash
set -euo pipefail

asset=$1
bundle='build/macos/Build/Products/Release/NAT Toolbox.app'
architectures="$(lipo -archs "$bundle/Contents/MacOS/NAT Toolbox" | tr ' ' '\n' | LC_ALL=C sort)"
if [[ "$architectures" != $'arm64\nx86_64' ]]; then
  echo "Expected a universal executable. Found: $architectures" >&2
  exit 1
fi
codesign --verify --deep --strict "$bundle"

fixture=$(mktemp -d)
mount="$fixture/mount"
app="$fixture/Applications/NAT Toolbox.app"
mounted=false
app_pid=
cleanup() {
  if [[ -n "$app_pid" ]]; then
    kill "$app_pid" 2>/dev/null || true
    wait "$app_pid" 2>/dev/null || true
  fi
  if [[ "$mounted" == true ]]; then hdiutil detach "$mount" -quiet; fi
  rm -rf "$fixture"
}
trap cleanup EXIT

mkdir -p "$fixture/image" "$fixture/Applications" "$mount"
ditto "$bundle" "$fixture/image/NAT Toolbox.app"
ln -s /Applications "$fixture/image/Applications"
hdiutil create -quiet -format UDZO -volname 'NAT Toolbox' -srcfolder "$fixture/image" "$asset"

hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mount" "$asset"
mounted=true
[[ "$(readlink "$mount/Applications")" == /Applications ]]
ditto "$mount/NAT Toolbox.app" "$app"
hdiutil detach "$mount" -quiet
mounted=false
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/NAT Toolbox" >"$fixture/launch.log" 2>&1 &
app_pid=$!
sleep 6
if ! kill -0 "$app_pid" 2>/dev/null; then
  cat "$fixture/launch.log" >&2
  exit 1
fi
kill "$app_pid"
wait "$app_pid" 2>/dev/null || true
app_pid=
rm -rf "$app"
[[ ! -e "$app" ]]
echo 'DMG mount, application installation, launch and removal passed.'
