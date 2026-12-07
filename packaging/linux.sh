#!/usr/bin/env bash
set -euo pipefail

asset=$1
version=$2
if dpkg-query -W -f='${Status}' nat-toolbox 2>/dev/null | grep -q 'install ok installed'; then
  echo 'The installation test requires a runner without NAT Toolbox installed.' >&2
  exit 1
fi
fixture=$(mktemp -d)
root="$fixture/package"

cleanup() {
  if dpkg-query -W -f='${Status}' nat-toolbox 2>/dev/null | grep -q 'install ok installed'; then
    sudo apt-get purge -y nat-toolbox
  fi
  rm -rf "$fixture"
}
trap cleanup EXIT

install -d "$root/DEBIAN" "$root/usr/bin" "$root/usr/lib/nat-toolbox" \
  "$root/usr/share/applications" "$root/usr/share/icons/hicolor/256x256/apps"
cp -a build/linux/x64/release/bundle/. "$root/usr/lib/nat-toolbox/"
ln -s ../lib/nat-toolbox/nat_tester "$root/usr/bin/nat-toolbox"
install -m 644 macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png \
  "$root/usr/share/icons/hicolor/256x256/apps/com.halifox.nat_toolbox.png"
install -m 644 packaging/com.halifox.nat_toolbox.desktop \
  "$root/usr/share/applications/com.halifox.nat_toolbox.desktop"
cat >"$root/DEBIAN/control" <<CONTROL
Package: nat-toolbox
Version: $version
Section: net
Priority: optional
Architecture: amd64
Maintainer: NAT Toolbox contributors <106858061+halifox@users.noreply.github.com>
Depends: libc6 (>= 2.38), libstdc++6, libgtk-3-0t64 | libgtk-3-0, libasound2t64 | libasound2, libgl1, libgbm1, libdrm2, libxdamage1, libxfixes3, libxrandr2, libwayland-egl1, libssl3t64 | libssl3
Description: NAT and network diagnostics
 Test STUN and TURN, inspect NAT behavior, and generate diagnostic reports.
CONTROL
desktop-file-validate "$root/usr/share/applications/com.halifox.nat_toolbox.desktop"
dpkg-deb --root-owner-group --build "$root" "$asset"
[[ "$(dpkg-deb --field "$asset" Architecture)" == amd64 ]]
sudo apt-get install -y "./$asset"
[[ "$(dpkg-query --showformat='${Version}' --show nat-toolbox)" == "$version" ]]
test -f /usr/share/applications/com.halifox.nat_toolbox.desktop
if ! xvfb-run -a bash -c '
  nat-toolbox &
  pid=$!
  trap '\''kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true'\'' EXIT
  sleep 6
  kill -0 "$pid" 2>/dev/null
' >"$fixture/launch.log" 2>&1; then
  cat "$fixture/launch.log" >&2
  exit 1
fi
sudo apt-get purge -y nat-toolbox
[[ ! -e /usr/bin/nat-toolbox && ! -e /usr/lib/nat-toolbox/nat_tester &&
   ! -e /usr/share/applications/com.halifox.nat_toolbox.desktop ]]
echo 'DEB installation, launch and removal passed.'
