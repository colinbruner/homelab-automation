# Home Assistant with TLS at home

`https://ha-internal.bruner.family` opens Home Assistant on the home network,
and away from home through the "home-access" tunnel (`home-access.md`).

```
browser ── https ── Caddy on ns1 (192.168.1.3) ── http ── Home Assistant (192.168.30.10)
```

Pocket ID refuses to return to a plain `http://` address, so signing in at
`http://192.168.30.10` can't work. `https://ha.bruner.family` is unchanged. It
goes through Cloudflare and keeps working if ns1 is down.

| Piece | Where |
| --- | --- |
| DNS records | `terraform/clouds/cloudflare/home-assistant/internal.tf` (CI) |
| Caddy site and certificate | `home-assistant` in `caddy_lb_backends`, `ansible/roles/caddy_lb/defaults/main.yml` |
| Trusted proxies | Home Assistant, Settings > System > Network |
| Callback URL | Pocket ID, the Home Assistant client |

## Design

**The certificate check is delegated.** Caddy's Cloudflare token can edit DNS in
`colinbruner.com` only (`proxmox.md`). `_acme-challenge.ha-internal.bruner.family`
is a CNAME into that zone, and Caddy writes the check there. The Pis need no
rights on `bruner.family`, which also holds the MCP portals.

**Both Pis look like one client to Home Assistant.** The tunnel has a connector
on each Pi, and a phone's connections move between them. The Pocket ID login
add-on (`auth_oidc`) ties each sign-in to one client address, so it failed when
the address changed partway. For requests from 192.168.1.3 or .4, Caddy always
sends 192.168.1.3 in `X-Forwarded-For`. Other clients keep their own address,
and Caddy replaces any `X-Forwarded-For` a client sends itself. The cost: Home
Assistant's log can't tell apart devices on the tunnel, and an IP ban on one is
a ban on all of them.

**Only networks that could already reach Home Assistant are let in.** UniFi lets
the Lab reach Caddy, but not Home Assistant. Without `allowed_sources`, Caddy
would open that path. It allows Default (192.168.1.0/24), WireGuard
(192.168.9.0/24) and Teleport (192.168.2.0/24), and answers 403 to the rest. If
one of those ranges changes in UniFi, change it here too.

### Limits

- **ns1 is the only path for this name.** ns2 runs the same Caddy site, but
  phones on the tunnel can't reach it. If ns1 is down, use
  `https://ha.bruner.family`.
- **The name is public.** Certificates are listed in public logs and the DNS
  record shows 192.168.1.3. Neither shows the home's public IP.
- **Caddy to Home Assistant is plain HTTP**, between two VLANs on the UniFi
  gateway.

## Set up

Steps 1 and 2 change nothing for the addresses in use today.

### 1. Pocket ID

Add a second callback URL to the Home Assistant client. Keep the first one.

```
https://ha-internal.bruner.family/auth/oidc/callback
```

### 2. Home Assistant

**This restarts Home Assistant.** Settings > System > Network > HTTP server:

1. Turn on **Trust X-Forwarded-For**, if it's off.
2. Add `192.168.1.3` and `192.168.1.4` to **Trusted proxies**. Keep every entry
   that is already there: the Cloudflared app may depend on it.
3. Save, wait for the restart, sign in and confirm the new settings. Without
   that, Home Assistant goes back to the old ones after five minutes.
4. Check that `https://ha.bruner.family` still opens.

Until this is done, Home Assistant answers `400: Bad Request` through Caddy.

### 3. Merge

1. Merge, then approve the apply of `clouds/cloudflare/home-assistant`
   (`terraform-gha-setup.md`, "Approving an apply"). It adds two DNS records.
2. Run the playbook, from `ansible/` or as a Semaphore template. If you don't,
   the next scheduled Semaphore run does it. The run validates the Caddyfile,
   reloads Caddy on each Pi, and checks that each site serves a valid
   certificate. If the check fails, the run stops on that Pi and names the site.

   ```bash
   ansible-playbook playbooks/dns-lb.yml --tags lb
   ```

If Caddy starts before the DNS records exist, it can't get the certificate yet.
It keeps trying by itself, and the other sites are not affected.

### 4. Test

1. The certificate, from a computer on BrunerHome:

   ```bash
   curl -sSo /dev/null -w '%{http_code}\n' https://ha-internal.bruner.family
   ```

   `200` means that the certificate, Caddy and the trusted proxy all work.
2. At home: open `https://ha-internal.bruner.family` in a private window and
   sign in with Pocket ID.
3. Away: turn Wi-Fi off with Cloudflare One connected, and do the same on the
   phone. Do it two or three times, since the old failure came and went.
4. From a machine in the Lab, the `curl` above must print `403`.

### 5. Use it

Once it works, set **Local network** to `https://ha-internal.bruner.family` in
Settings > System > Network > Home Assistant URL, and as the internal URL in the
Home Assistant app on each phone.

## If something fails

| What you see | Likely cause |
| --- | --- |
| Certificate or TLS error | Caddy has no certificate yet, or the running config is stale. On each Pi: `journalctl -u caddy \| grep ha-internal`, and `curl -v --resolve ha-internal.bruner.family:443:<Pi IP> https://ha-internal.bruner.family/`. Then run the `lb` tags of `dns-lb.yml` against that Pi |
| `400: Bad Request` | Step 2 is missing or went back after five minutes |
| `403` with an empty page | The client's network isn't in `allowed_sources` |
| `502` | ns1 can't reach Home Assistant on port 80 |
| Pocket ID says the callback URL is wrong | Step 1 |
| "State cookie" error | Home Assistant sees changing addresses. Compare the addresses in its log with `client_ip_aliases` |

## Turn it off

1. Set the internal URL back to `http://192.168.30.10`, if you changed it.
2. Revert the pull request, approve the apply and run the playbook.
3. Remove the callback URL and the two trusted proxies.

`http://192.168.30.10` and `https://ha.bruner.family` work throughout.
