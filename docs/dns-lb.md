# ansible/dns-lb

Ansible automation for the **DNS + load balancer** Raspberry Pi servers. Manages both roles in a single playbook — Technitium DNS and Caddy reverse proxy — intended to run on the `dns-lb` image produced by `build/rpi/`.

Two servers are planned for DNS redundancy. Run this playbook against each independently.

## Directory Structure

```
ansible/dns-lb/
├── dns-lb.yml                       # Combined playbook (dns + lb roles)
├── install.sh                       # Runner — pulls all secrets from 1Password
├── ansible.cfg
└── roles/
    ├── dns/                         # Technitium DNS role
    │   ├── defaults/main.yml        # NFS, backup, and Technitium defaults
    │   ├── handlers/main.yml
    │   └── tasks/
    │       ├── main.yml             # Task order: user → install → backup
    │       ├── user.yml             # Create pi user, sudo, SSH key
    │       ├── install.yml          # Install/upgrade Technitium
    │       └── backup.yml           # NFS mount, backup script, systemd timer
    └── rpi-lb/                      # Caddy reverse proxy role
        ├── defaults/main.yml        # Backends, Caddy version, domain config
        ├── handlers/main.yml        # reload/restart caddy, reload systemd
        └── tasks/
            ├── main.yml             # Task order: install → configure
            ├── install.yml          # Install Docker + Caddy (base + plugin build)
            └── configure.yml        # Template Caddyfile, env file, systemd drop-in
```

## Inventory

Hosts are defined in `inv`. Add or remove servers there.

```ini
[dns_lb]
192.168.1.3

[dns_lb:vars]
ansible_user=pi
```

## Run

```bash
# Full run
./install.sh

# DNS role only
./install.sh --tags dns

# LB role only
./install.sh --tags lb

# Dry run
./install.sh --check
```

`install.sh` targets all hosts in `inv` and reads all secrets from 1Password.

## Secrets (via 1Password)

| `op://` path | Variable | Purpose |
|---|---|---|
| `op://private/Personal Key/public key` | `pi_ssh_pubkey` | SSH public key authorized for the `pi` user |
| `op://lab/cloudflare-proxmox/acme-token` | `cloudflare_api_token` | Cloudflare DNS-01 token for TLS cert provisioning |
| `op://lab/test/client-id` | `pocket_id_client_id` | Pocket ID OIDC client ID |
| `op://lab/test/client-secret` | `pocket_id_client_secret` | Pocket ID OIDC client secret |
| `op://lab/caddy-lb/key` | `caddy_auth_key` | JWT signing key for Caddy auth cookies (32+ chars) |
| `op://lab/technitium/password` | `technitium_admin_password` | Technitium DNS admin password (set manually on first login) |

---

## DNS Role (`roles/dns/`)

### User (`user.yml`)

Creates a `pi` user with passwordless sudo and the SSH public key from 1Password. The `dns-lb` image already has the `pi` user from pi-gen — this task is idempotent and ensures the correct key and sudo config are in place.

### Technitium DNS (`install.yml`)

Installs or upgrades Technitium via the official install script. The `dns-lb` image pre-installs Technitium at build time; Ansible re-runs the script on each playbook run to pick up upgrades.

- Install script: `https://download.technitium.com/dns/install.sh`
- Data directory: `/etc/dns`
- Service: `dns` (enabled, started)

Technitium zones, forwarders, and clustering are configured through the web UI (port 5380) or API — not managed by Ansible.

### Backup (`backup.yml`)

Mounts an NFS share and runs a nightly backup of `/etc/dns/` to the NAS.

| Variable | Default | Description |
|---|---|---|
| `nfs_server` | `192.168.10.5` | NFS server address |
| `nfs_export` | `/var/nfs/shared/homelab` | NFS export path |
| `nfs_mount_point` | `/mnt/backup/homelab` | Local mount point |
| `backup_retain_days` | `7` | Days to retain backup archives |
| `backup_schedule` | `02:00:00` | Nightly backup time (systemd OnCalendar) |

Backups are written to `<nfs_mount_point>/dns/`:
- `latest/` — rsync mirror of `/etc/dns/` (always current)
- `dns-backup-YYYYMMDD-HHMMSS.tar.gz` — dated archives, retained for 7 days

### Clustering

Technitium supports multi-primary clustering natively. After both servers are provisioned, configure replication through the Technitium web UI on each node.

---

## LB Role (`roles/rpi-lb/`)

### Install (`install.yml`)

- **Docker** — installed via `get.docker.com` convenience script
- **Caddy** — base package from the official apt repo, then replaced with a custom plugin build containing:
  - `caddy-dns/cloudflare` — DNS-01 TLS challenge support
  - `greenpau/caddy-security` — OIDC authentication portal

The `dns-lb` image pre-installs Docker and the Caddy base package at build time. Ansible replaces the binary with the plugin build.

The plugin build is pinned by checksum. It's built from `build/caddy/`, published as a GitHub release of this repo, and downloaded only when `/usr/bin/caddy` doesn't have the checksum in `caddy_lb_sha256`. To change the version, see [`build/caddy/README.md`](../build/caddy/README.md).

The apt package also owns `/usr/bin/caddy`. A `dpkg` diversion sends its copy to `/usr/bin/caddy.default`, so `apt upgrade` can update the package without touching the plugin build. Don't run `caddy upgrade` or `caddy add-package` on a Pi: they replace the binary, and the next Ansible run puts the pinned one back.

### Configure (`configure.yml`)

Nothing goes live until both files pass validation together:

1. Template `caddy.env.j2` → `/etc/caddy/caddy.env.staged` and `Caddyfile.j2` → `/etc/caddy/Caddyfile.staged`, then run `caddy fmt`
2. Run `caddy validate` on the staged pair. If it fails, the run stops, and the live files and the running Caddy stay as they were
3. Copy both to `/etc/caddy/`. Caddy restarts if either changed, or if it still runs a build that has since been replaced
4. Reload Caddy on every run. It loads the config on disk if an earlier run failed before its restart, and ignores a config it already runs, so open connections stay up
5. Check that the login portal and every backend serve a valid certificate on this Pi. Each site gets three minutes, and a site without one fails the run. `caddy_lb_verify_tls: false` turns this off

A systemd drop-in, `/etc/systemd/system/caddy.service.d/env.conf`, loads `/etc/caddy/caddy.env`. It also drops `--force` from the package's reload command, because a forced reload closes open WebSockets even when nothing changed. So after you change only a certificate file, restart Caddy instead of reloading it.

The drop-in also drops `--environ` from the package's start command. That flag prints every variable in `caddy.env` to the system journal at each start. The drop-in doesn't remove what earlier starts wrote: the Cloudflare token, the Pocket ID client ID and secret, and Caddy's signing key stay in the journal until it rotates them out. Anyone who can read the journal, its backups, or a place it's forwarded to can read them. To see how many old lines a Pi still holds, without printing them:

```bash
sudo journalctl -u caddy | grep -cE '(CLOUDFLARE_API_TOKEN|POCKET_ID_CLIENT_SECRET|CADDY_AUTH_KEY)='
```

Replacing those three secrets makes the old lines useless. A new signing key signs everyone out of the protected sites.

Caddy's admin API listens on `localhost:2019` only. It has no authentication, so don't bind it to a network address. To reach it from another machine, use an SSH tunnel: `ssh -L 2019:localhost:2019 pi@192.168.1.3`.

### Backends

Configured in `roles/rpi-lb/defaults/main.yml` under `caddy_backends`.

| Name | FQDN | Upstream | OIDC |
|---|---|---|---|
| truenas | `truenas.colinbruner.com` | `https://192.168.10.50` | Yes (TLS verify disabled) |
| dashboard | `dashboard.colinbruner.com` | `http://192.168.10.50:30333` | No |
| dashboard-internal | `dashboard-internal.colinbruner.com` | `http://192.168.10.50:30333` | No |
| technitium-dns | `dns.colinbruner.com` | `https://192.168.1.3:53443`, `https://192.168.1.4:53443` | Yes (TLS verify disabled) |
| home-assistant | `ha-internal.bruner.family` | `http://192.168.30.10` | No (Home Assistant signs in with Pocket ID itself) |

The `home-assistant` entry differs from the others in three ways: it is in another DNS zone, it answers only some networks, and it gives both Pis one client address. See [`home-assistant-internal.md`](home-assistant-internal.md).

`192.168.10.50` is a TrueNAS server on old desktop hardware. For now it mostly serves as a local, on-site backup of the UniFi NAS (`192.168.10.5`). It also runs the Beszel hub that the two dashboard names point to, so moving or retiring it means moving the hub first.

To add a backend:
```yaml
caddy_backends:
  - name: myservice
    fqdn: "myservice.{{ caddy_base_domain }}"
    upstream: "http://192.168.10.x:port"
    oidc_protected: true
    tls_skip_verify: false
```

### OIDC Configuration

The auth portal lives at `lb.colinbruner.com`. Register the following redirect URI in Pocket ID before running the playbook:

```
https://lb.colinbruner.com/auth/oauth2/pocket-id/authorization-code-callback
```

Caddy fetches Pocket ID's settings in the background, one second after it loads, and tries again every 10 seconds for a day. So Caddy starts, and the playbook passes, while Pocket ID is down. New sign-ins to the protected sites get a `401` until Pocket ID is back. Neither `caddy validate` nor a passing run shows that Pocket ID works, and failed tries are only in Caddy's debug log.

### Key Variables

| Variable | Default | Description |
|---|---|---|
| `caddy_lb_version`, `caddy_lb_sha256` | see `defaults/main.yml` | Pinned Caddy build (arm64), written by `build/caddy/build.sh --pin` |
| `caddy_base_domain` | `colinbruner.com` | Base domain for all FQDNs |
| `caddy_auth_fqdn` | `lb.colinbruner.com` | Auth portal hostname |
| `pocket_id_issuer_url` | `https://auth.colinbruner.com` | Pocket ID OIDC issuer |
