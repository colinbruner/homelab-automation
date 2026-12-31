#!/usr/bin/env bash
# Builds the Caddy binary for the DNS/LB Pis. See README.md.
#
#   ./build.sh          build and print the version and checksum
#   ./build.sh --pin    also write them to the caddy_lb role
#   ./build.sh --check  also fail if they differ from the caddy_lb role (CI)
set -euo pipefail

mode="${1:-}"
case "$mode" in
  "" | --pin | --check) ;;
  *) echo "usage: $0 [--pin|--check]" >&2; exit 2 ;;
esac

cd "$(dirname "$0")"
defaults=../../ansible/roles/caddy_lb/defaults/main.yml
out=dist/caddy-linux-arm64

# Everything that can change the bytes is fixed here or in go.mod and go.sum:
# compiler version, flags and target. GOENV=off ignores personal Go settings.
go_version="$(awk '$1 == "go" { print $2; exit }' go.mod)"
export GOTOOLCHAIN="go${go_version}" GOENV=off GOWORK=off GOFLAGS=-mod=readonly
export GOEXPERIMENT='' GOFIPS140=off CGO_ENABLED=0 GOOS=linux GOARCH=arm64 GOARM64=v8.0

# Same flags and tags as xcaddy and Caddy's own releases. -buildvcs=false keeps
# the commit hash out, so an unrelated commit doesn't change the checksum.
mkdir -p dist
go build -trimpath -buildvcs=false -tags nobadger,nomysql,nopgx -ldflags '-w -s' -o "$out" .

version="$(awk '$1 == "github.com/caddyserver/caddy/v2" { print $2; exit }' go.mod)"
sha256="$(shasum -a 256 "$out" | cut -d' ' -f1)"
echo "caddy_lb_version: \"$version\""
echo "caddy_lb_sha256: \"$sha256\""

case "$mode" in
  --pin)
    VERSION="$version" SHA256="$sha256" perl -pi -e '
      s/^caddy_lb_version: .*/caddy_lb_version: "$ENV{VERSION}"/;
      s/^caddy_lb_sha256: .*/caddy_lb_sha256: "$ENV{SHA256}"/;
    ' "$defaults"
    ;;
esac

if [[ -n "$mode" ]]; then
  if ! grep -qxF "caddy_lb_version: \"$version\"" "$defaults" ||
     ! grep -qxF "caddy_lb_sha256: \"$sha256\"" "$defaults"; then
    echo "The pin in ansible/roles/caddy_lb/defaults/main.yml doesn't match this build." >&2
    echo "Run build/caddy/build.sh --pin, or paste the two lines above into it." >&2
    exit 1
  fi
fi
