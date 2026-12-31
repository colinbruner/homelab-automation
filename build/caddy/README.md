# Caddy for the DNS/LB Pis

Builds the Caddy binary that the `caddy_lb` role installs: Caddy plus the
`caddy-dns/cloudflare` and `greenpau/caddy-security` plugins, for arm64.

Caddy's own download service (`caddyserver.com/api/download`) can't pin a
version. It ignores `caddy_version` and always sends the newest release. So the
binary is built here instead, the same way `xcaddy` does it, but with every
version locked in `go.mod` and `go.sum`.

## How the pin works

- The same commit always builds the same bytes, on any machine. `build.sh` fixes
  the Go version (the `go` line in `go.mod`), the flags and the target.
- `ansible/roles/caddy_lb/defaults/main.yml` holds the Caddy version and the
  binary's SHA-256.
- On a pull request, `.github/workflows/caddy.yml` builds the binary, fails if
  the checksum differs from the role's, and tests the role's install steps.
- On `main`, it publishes the binary as a release named
  `caddy-<version>-<first 12 characters of the checksum>`.
- The role downloads that release only when the binary on the Pi has another
  checksum, and refuses a file that doesn't match.

Keep old releases: reverting a version change downloads the earlier one again.

## Change the version

You need Go 1.21 or later. It fetches the exact Go version by itself.

```bash
cd build/caddy
go get github.com/caddyserver/caddy/v2@v2.X.Y
go mod tidy
./build.sh --pin
```

`--pin` writes the version and checksum to the role. Open a pull request with
the changes in `build/caddy` and the role. After the merge, the next scheduled
Semaphore run updates the Pis, one at a time, and restarts Caddy on each.

Plugins work the same way, for example
`go get github.com/greenpau/caddy-security@v1.X.Y`. For a new Go version, run
`go mod edit -go=1.X.Y`.

If the release is missing when Semaphore runs, the play stops at the first Pi
and Caddy keeps running on the old binary. Check the `publish` job of the Caddy
workflow, which can also be started by hand.
