// Caddy with the two plugins the DNS/LB Pis need. go.mod and go.sum lock Caddy,
// both plugins and every dependency, so the same commit always builds the same
// binary. See README.md for how to change the version.
package main

import (
	_ "time/tzdata"

	caddycmd "github.com/caddyserver/caddy/v2/cmd"

	_ "github.com/caddyserver/caddy/v2/modules/standard"

	_ "github.com/caddy-dns/cloudflare"
	_ "github.com/greenpau/caddy-security"
)

func main() {
	caddycmd.Main()
}
