#!/bin/bash
# Installs Ollama and Caddy on an Apple silicon Mac as two background services.
# Ollama listens on this Mac only. Caddy is the one network door: TLS, a key,
# an address allowlist, and two API paths. See README.md.
#
# The key is read from standard input, so it is not in the process list:
#   op read "op://lab/paperless/llm-api-key" | sudo ./install.sh --user NAME ...
set -euo pipefail

# To update: change the version and the checksum together. Ollama publishes
# sha256sum.txt and Caddy publishes checksums.txt (SHA-512) with each release.
OLLAMA_VERSION=0.40.26
OLLAMA_SHA256=9398294c675959cbe0e01aa87682dc01efd36a38d307eaa7ce1ba4bae040ab3c
CADDY_VERSION=2.11.9
CADDY_SHA512=166a8fdd183dc597ebe3a12d71e2e8eb313ab673ae8d3e286cb92bb0078d04233c23347543f7d7e8285b44136416e6718b0d106afe973de8ede4d81b6809c6bb

PREFIX=/opt/local-models # uninstall.sh deletes this folder
PORT=11443

run_user=""
address=""
allow=""
models="gemma4:26b-a4b-it-qat bge-m3"

usage() {
  cat >&2 <<USAGE
Usage: KEY on stdin | sudo $0 --user NAME --address IP --allow "IP IP" [--models "A B"]
  --user     an existing standard (not admin) account that runs both services
  --address  this Mac's fixed address, written into the certificate
  --allow    the addresses that may connect
  --models   models to download (default: "$models"; "" for none)
USAGE
  exit 2
}

fail() {
  echo "error: $*" >&2
  exit 1
}

while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || usage
  case "$1" in
    --user) run_user=$2 ;;
    --address) address=$2 ;;
    --allow) allow=$2 ;;
    --models) models=$2 ;;
    *) usage ;;
  esac
  shift 2
done

[ -n "$run_user" ] && [ -n "$address" ] && [ -n "$allow" ] || usage
[ "$(uname -s)/$(uname -m)" = Darwin/arm64 ] || fail "this needs an Apple silicon Mac"
[ "$(id -u)" -eq 0 ] || fail "run this with sudo"

run_uid=$(id -u "$run_user" 2>/dev/null) || fail "there is no account called $run_user"
[ "$run_uid" -ge 500 ] || fail "$run_user is a system account"
if dseditgroup -o checkmember -m "$run_user" admin >/dev/null 2>&1; then
  fail "$run_user is an admin; use a standard account"
fi

ipv4='^[0-9]{1,3}(\.[0-9]{1,3}){3}$'
for ip in $address $allow; do
  [[ $ip =~ $ipv4 ]] || fail "$ip is not an IPv4 address"
done

[ ! -t 0 ] || fail "pipe the key in, see README.md"
IFS= read -r key || [ -n "$key" ] || fail "no key on standard input"
[[ $key =~ ^[A-Za-z0-9]{32,}$ ]] || fail "the key must be at least 32 letters and digits"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
here=$(cd "$(dirname "$0")" && pwd)
cd / # the service account may not be able to read the current folder

echo "Downloading Ollama $OLLAMA_VERSION and Caddy $CADDY_VERSION"
curl -fsSL --retry 3 -o "$work/ollama.tgz" \
  "https://github.com/ollama/ollama/releases/download/v$OLLAMA_VERSION/ollama-darwin.tgz"
curl -fsSL --retry 3 -o "$work/caddy.tgz" \
  "https://github.com/caddyserver/caddy/releases/download/v$CADDY_VERSION/caddy_${CADDY_VERSION}_mac_arm64.tar.gz"
echo "$OLLAMA_SHA256  $work/ollama.tgz" | shasum -a 256 -c - >/dev/null || fail "Ollama's checksum does not match"
echo "$CADDY_SHA512  $work/caddy.tgz" | shasum -a 512 -c - >/dev/null || fail "Caddy's checksum does not match"

for name in ollama caddy; do
  launchctl bootout "system/family.bruner.local-models.$name" 2>/dev/null || true
done
for _ in $(seq 1 20); do
  lsof -nP -iTCP:11434 -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1 || break
  sleep 1
done
if lsof -nP -iTCP:11434 -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; then
  fail "something else uses port 11434 or $PORT; if it is the Ollama app, quit it first"
fi

# Programs and settings belong to root, so the services can't change them.
# Only the folders for models, state and logs belong to the service account.
umask 022
install -d -o root -g wheel -m 755 "$PREFIX" "$PREFIX/bin" "$PREFIX/etc"
install -d -o "$run_user" -m 700 "$PREFIX/models" "$PREFIX/home" "$PREFIX/log"
rm -rf /opt/local-models/ollama
install -d -o root -g wheel -m 755 "$PREFIX/ollama"
tar -xzf "$work/ollama.tgz" -C "$PREFIX/ollama" --no-same-owner
tar -xzf "$work/caddy.tgz" -C "$PREFIX/bin" --no-same-owner caddy
chown -R root:wheel "$PREFIX/ollama" "$PREFIX/bin"

# A self-signed certificate that Paperless is told to trust. Kept on a rerun,
# so an update doesn't break the connection.
if [ ! -f "$PREFIX/etc/cert.pem" ]; then
  cat >"$work/cert.cnf" <<CNF
[req]
distinguished_name = dn
prompt = no
[dn]
CN = local-models
[v3]
basicConstraints = critical, CA:TRUE, pathlen:0
keyUsage = critical, digitalSignature, keyCertSign
extendedKeyUsage = serverAuth
subjectKeyIdentifier = hash
subjectAltName = IP:$address
CNF
  (
    umask 077
    /usr/bin/openssl ecparam -name prime256v1 -genkey -noout -out "$work/key.pem"
  )
  /usr/bin/openssl req -x509 -new -sha256 -days 825 -key "$work/key.pem" \
    -config "$work/cert.cnf" -extensions v3 -out "$work/cert.pem"
  install -o "$run_user" -m 400 "$work/key.pem" "$PREFIX/etc/key.pem"
  install -o root -g wheel -m 644 "$work/cert.pem" "$PREFIX/etc/cert.pem"
fi
/usr/bin/openssl x509 -in "$PREFIX/etc/cert.pem" -noout -text | grep -qE "IP Address:$address\$" ||
  fail "the certificate is for another address; delete $PREFIX/etc/cert.pem and run this again"

(
  umask 077
  printf 'API_KEY=%s\nALLOW="%s"\n' "$key" "$allow" >"$work/caddy.env"
)
install -o "$run_user" -m 400 "$work/caddy.env" "$PREFIX/etc/caddy.env"
install -o root -g wheel -m 644 "$here/Caddyfile" "$PREFIX/etc/Caddyfile"
sudo -u "$run_user" env HOME="$PREFIX/home" "$PREFIX/bin/caddy" validate \
  --config "$PREFIX/etc/Caddyfile" --envfile "$PREFIX/etc/caddy.env" >/dev/null 2>"$work/validate.log" ||
  { cat "$work/validate.log" >&2; fail "Caddy refused its settings"; }

# Only matters when the macOS firewall is on.
firewall=/usr/libexec/ApplicationFirewall/socketfilterfw
"$firewall" --add "$PREFIX/bin/caddy" >/dev/null || true
"$firewall" --unblockapp "$PREFIX/bin/caddy" >/dev/null || true

for name in ollama caddy; do
  label=family.bruner.local-models.$name
  sed "s/@USER@/$run_user/" "$here/$label.plist" >"$work/$label.plist"
  plutil -lint -s "$work/$label.plist"
  install -o root -g wheel -m 644 "$work/$label.plist" "/Library/LaunchDaemons/$label.plist"
  launchctl bootstrap system "/Library/LaunchDaemons/$label.plist"
done

for _ in $(seq 1 60); do
  curl -fsS -o /dev/null http://127.0.0.1:11434/api/version 2>/dev/null && break
  sleep 1
done
curl -fsS -o /dev/null http://127.0.0.1:11434/api/version || fail "Ollama did not start, see $PREFIX/log/ollama.log"

for model in $models; do
  echo "Downloading the model $model"
  sudo -u "$run_user" env HOME="$PREFIX/home" OLLAMA_HOST=127.0.0.1:11434 "$PREFIX/ollama/ollama" pull "$model"
done

echo "Done. The public certificate is $PREFIX/etc/cert.pem."
