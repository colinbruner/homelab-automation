#!/bin/bash
# Checks an install on this Mac through its network door. CI runs it with a
# small embedding model; it needs the same key, and 127.0.0.1 allowed.
# Usage: API_KEY=... tests/smoke.sh MODEL
set -euo pipefail

model=$1
base=https://127.0.0.1:11443
cert=/opt/local-models/etc/cert.pem
body="{\"model\":\"$model\",\"input\":\"hello\"}"
failed=0

status() { curl -sS --cacert "$cert" -o /tmp/smoke-answer -w '%{http_code}' "$@" || true; }
check() {
  local want=$1 what=$2 got
  shift 2
  got=$(status "$@")
  if [ "$got" = "$want" ]; then
    echo "ok: $what ($got)"
  else
    echo "FAILED: $what: wanted $want, got $got"
    failed=1
  fi
}

for _ in $(seq 1 30); do
  [ "$(status "$base/")" = 403 ] && break
  sleep 1
done

auth="Authorization: Bearer $API_KEY"
check 200 "the key gets an embedding" -H "$auth" -d "$body" "$base/v1/embeddings"
grep -q '"embedding"' /tmp/smoke-answer || { echo "FAILED: the answer holds no embedding"; failed=1; }
check 403 "no key" -d "$body" "$base/v1/embeddings"
check 403 "a wrong key" -H "$auth-no" -d "$body" "$base/v1/embeddings"
check 403 "downloading a model" -H "$auth" -d "{\"model\":\"$model\"}" "$base/api/pull"
check 403 "deleting a model" -H "$auth" -X DELETE -d "{\"model\":\"$model\"}" "$base/api/delete"
check 403 "listing models" -H "$auth" "$base/v1/models"

if curl -sS -o /dev/null "$base/" 2>/dev/null; then
  echo "FAILED: the certificate is trusted without being named"
  failed=1
fi
if lsof -nP -iTCP:11434 -sTCP:LISTEN | tail -n +2 | grep -v '127.0.0.1:11434'; then
  echo "FAILED: Ollama listens on more than this Mac"
  failed=1
fi
if pgrep -u root -f /opt/local-models/ >/dev/null; then
  echo "FAILED: a service runs as root"
  failed=1
fi

exit "$failed"
