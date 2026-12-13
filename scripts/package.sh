#!/bin/sh
# SPDX-License-Identifier: MIT · Copyright (c) 2026 Jonah Duckles · openstick-network-wizard
# Build the release archives in dist/: only what install.sh needs, no git
# history or docs. Reproducible: fixed timestamps, owner and file order.
#   scripts/package.sh [VERSION]
set -e
cd "$(dirname "$0")/.."
N=openstick-network-wizard
V=${1:-$(git describe --tags --always 2>/dev/null || echo dev)}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/$N/sbin" "$T/$N/www/cgi-bin" "$T/$N/examples" dist
cp install.sh LICENSE "$T/$N/"
cp sbin/onw-* "$T/$N/sbin/"
cp examples/onw-scene "$T/$N/examples/"
cp www/index.html www/diag.html www/qr.js www/preview.js "$T/$N/www/"
cp www/cgi-bin/api www/cgi-bin/diag "$T/$N/www/cgi-bin/"
printf '%s\n' "$V" > "$T/$N/VERSION"
cat > "$T/$N/README" <<TXT
OpenStick Network Wizard $V: https://github.com/jduckles/openstick-network-wizard

  sudo sh install.sh            install or update (keeps your password)
  sudo sh install.sh tailscale  install Tailscale and log the stick in
  sudo sh install.sh doctor     diagnostics
  sudo sh install.sh uninstall

The installer copies everything it needs to /opt and /usr/local/sbin, so this
folder can be deleted afterwards. Full guide: TUTORIAL.md in the repository.
TXT
chmod 755 "$T/$N/install.sh" "$T/$N"/sbin/* "$T/$N"/www/cgi-bin/* "$T/$N/examples/onw-scene"
chmod 644 "$T/$N/LICENSE" "$T/$N/VERSION" "$T/$N/README" "$T/$N"/www/*.html "$T/$N"/www/*.js
find "$T/$N" -exec touch -h -d @315532800 {} +     # 1980-01-01, the zip epoch
rm -f "dist/$N.zip" "dist/$N.tar.gz"
( cd "$T" && find "$N" | LC_ALL=C sort | zip -q -X -9 -@ "$OLDPWD/dist/$N.zip" )
tar -C "$T" --sort=name --owner=0 --group=0 --numeric-owner --mtime=@315532800 -cf - "$N" | gzip -9n > "dist/$N.tar.gz"
( cd dist && sha256sum "$N.zip" "$N.tar.gz" > SHA256SUMS )
ls -l dist; cat dist/SHA256SUMS
