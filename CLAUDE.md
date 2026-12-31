# CLAUDE.md

This file provides context and guidance for Claude when working in this repository.

## Repository Purpose

This repo automates a homelab built on **Proxmox** and **Talos Linux**. It keeps the Proxmox hosts and the DNS/load balancer Pis configured, creates Talos worker VMs, manages cloud resources with Terraform, and builds supporting images.

## Directory Structure

```
homelab-automation/
├── ansible/
│   ├── ansible.cfg              # host_key_checking off, roles_path, default inventory
│   ├── requirements.yml         # ansible.posix, community.general
│   ├── inventory/
│   │   ├── hosts.yml            # groups: proxmox, dns_lb
│   │   ├── group_vars/          # all.yml, proxmox.yml, dns_lb.yml
│   │   └── host_vars/           # ns1.yml, ns2.yml, proxmox-1..3.yml
│   ├── playbooks/
│   │   ├── site.yml             # converge-everything entry point (manual)
│   │   ├── dns-lb.yml           # Technitium DNS + Caddy LB
│   │   ├── home-access.yml      # Remote access tunnel + home beacon (scheduled daily by Semaphore)
│   │   ├── proxmox.yml          # Proxmox ACME + OIDC
│   │   └── ops/                 # manual-only: capacity-report, provision-worker
│   └── roles/
│       ├── technitium/          # Technitium DNS server
│       ├── caddy_lb/            # Caddy reverse proxy / load balancer
│       ├── home_access/         # Remote access tunnel + home beacon (docs/home-access.md)
│       └── proxmox/             # Proxmox ACME + OIDC configuration
└── build/
    ├── caddy/         # Pinned Caddy build with plugins for the DNS/LB Pis
    └── sftp/          # Alpine SFTP container for network scanner
```

## Key Technologies

- **Ansible** — primary automation tool; uses `ansible.posix` collection
- **Proxmox** — hypervisor; LXC containers managed via `pct` CLI
- **Talos Linux** — Kubernetes-optimized OS in VMs on Proxmox (cluster config lives in `homelab-talos`)
- **NFS** — shared storage on the NAS (192.168.10.5)
- **1Password CLI (`op`)** — credential management for provisioning scripts
- **Podman/Docker** — for building the SFTP container image

## Network Layout

| Host | IP | Role |
|------|----|------|
| Proxmox | 192.168.10.13 | Hypervisor |
| NFS Server | 192.168.10.5 | UniFi NAS: shared storage |
| TrueNAS | 192.168.10.50 | Old desktop hardware. Mostly a local, on-site backup of the UniFi NAS for now; also runs the Beszel hub (port 30333) |

## Common Tasks

### Run a playbook
```bash
cd ansible
ansible-galaxy collection install -r requirements.yml   # one-time
export OP_CONNECT_HOST="https://<connect-host>"
export OP_CONNECT_TOKEN="$(op read 'op://lab/onepassword-connect/token')"
ansible-playbook playbooks/proxmox.yml
ansible-playbook playbooks/dns-lb.yml
ansible-playbook playbooks/site.yml   # converge all
```

### Run an ops (manual-only) playbook
```bash
cd ansible
ansible-playbook playbooks/ops/capacity-report.yml
ansible-playbook playbooks/ops/provision-worker.yml
```

### Build the SFTP container
```bash
cd build/sftp
podman build -t sftp .
```

## Important Files

| File | Purpose |
|------|---------|
| `ansible/ansible.cfg` | Project-wide Ansible configuration |
| `ansible/inventory/hosts.yml` | Host inventory (proxmox, dns_lb groups) |
| `ansible/playbooks/site.yml` | Converge-everything entry point (imports the config playbooks) |

## Conventions & Patterns

- **Idempotency**: Tasks check for file existence before downloading/extracting (use `creates:` or `stat`)
- **Handlers**: services such as `caddy` are restarted via handlers on config change
- **Secrets**: Never hardcoded — resolved at runtime via 1Password Connect lookups in `group_vars`; export `OP_CONNECT_HOST` and `OP_CONNECT_TOKEN` before running playbooks that touch secrets

## Notes for Making Changes

- When updating Caddy on the DNS/LB Pis: follow `build/caddy/README.md`; never edit `caddy_lb_version` or `caddy_lb_sha256` by hand
- The SFTP container uses RSA host keys specifically because older network scanners don't support ed25519
- `playbooks/ops/` playbooks are manual-only, intentionally excluded from `site.yml`, and never scheduled in Semaphore
- Semaphore runs `proxmox.yml`, `dns-lb.yml` and `home-access.yml` daily (runbook: `docs/semaphore.md`), so merging to `main` applies changes on the next scheduled run
- Secrets (Cloudflare tokens, OIDC credentials, etc.) are resolved via `community.general.onepassword` lookups in `group_vars`; no wrapper scripts needed
