#!/bin/bash
# Removes everything install.sh added, downloaded models included.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "error: run this with sudo" >&2; exit 1; }

for name in caddy ollama; do
  label=family.bruner.local-models.$name
  launchctl bootout "system/$label" 2>/dev/null || true
  rm -f "/Library/LaunchDaemons/$label.plist"
done
/usr/libexec/ApplicationFirewall/socketfilterfw --remove /opt/local-models/bin/caddy >/dev/null 2>&1 || true
rm -rf /opt/local-models

echo "Removed. See README.md for what is left outside this Mac."
