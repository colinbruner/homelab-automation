# homelab-automation

Infrastructure automation for a personal homelab built on **Proxmox** and **Talos Linux**.

## Overview

1. **Host configuration** — Ansible playbooks for the Proxmox hosts and the two DNS/load balancer Raspberry Pis, applied daily by Semaphore. Ops playbooks report Proxmox capacity and create Talos worker VMs.

2. **Cloud resources** — Terraform for Cloudflare, GCP and Supabase, applied by GitHub Actions.

3. **Builds** — Raspberry Pi images, a pinned Caddy build with plugins, and an SFTP container that lets network scanners reach the Kubernetes cluster.

## Repository Structure

```
homelab-automation/
├── ansible/
│   ├── ansible.cfg              # host_key_checking off, roles_path, default inventory
│   ├── requirements.yml         # ansible.posix, community.general
│   ├── inventory/
│   │   ├── hosts.yml            # groups: proxmox, dns_lb
│   │   ├── group_vars/
│   │   │   ├── all.yml
│   │   │   ├── proxmox.yml      # ansible_user: root; proxmox secrets lookups
│   │   │   └── dns_lb.yml       # ansible_user: pi; technitium/caddy secrets lookups
│   │   └── host_vars/           # ns1.yml, ns2.yml, proxmox-1..3.yml
│   ├── playbooks/
│   │   ├── site.yml             # imports the config playbooks (manual)
│   │   ├── dns-lb.yml
│   │   ├── home-access.yml      # remote access tunnel + home beacon
│   │   ├── proxmox.yml
│   │   └── ops/                 # manual-only, never scheduled
│   │       ├── provision-worker.yml
│   │       └── capacity-report.yml
│   └── roles/
│       ├── technitium/          # Technitium DNS server
│       ├── caddy_lb/            # Caddy reverse proxy / load balancer
│       ├── home_access/         # Remote access tunnel + home beacon (docs/home-access.md)
│       └── proxmox/             # Proxmox ACME + OIDC configuration
├── macos/
│   └── local-models/           # Local AI models on the Mac mini (trial)
└── build/
    ├── caddy/                      # Pinned Caddy build with plugins for the DNS/LB Pis
    ├── rpi/                        # Raspberry Pi OS image for the DNS/LB Pis
    └── sftp/                       # SFTP container for network scanner
        ├── Containerfile           # Alpine + OpenSSH
        ├── files/                  # authorized_keys, sshd_config
        └── README.md
```

## Prerequisites

- **Ansible** with the `ansible.posix` and `community.general` collections
- **1Password CLI** (`op`) for credential retrieval during provisioning
- **Proxmox** host accessible over SSH
- **Podman or Docker** (only needed to build the SFTP container)

## Running playbooks

All commands run from `ansible/` (`cd ansible`). One-time: `ansible-galaxy collection install -r requirements.yml`.

| Old command | New command |
|---|---|
| `ansible/dns-lb/install.sh` | `ansible-playbook playbooks/dns-lb.yml` |
| `ansible/proxmox/configure.sh` | `ansible-playbook playbooks/proxmox.yml` |
| `ansible/proxmox/assess.sh` | `ansible-playbook playbooks/ops/capacity-report.yml` |
| `ansible/proxmox/provision-worker.sh` | `ansible-playbook playbooks/ops/provision-worker.yml` |
| (new) remote access from the iPhone | `ansible-playbook playbooks/home-access.yml` |
| (new) converge everything | `ansible-playbook playbooks/site.yml` |

### Secrets

Playbooks resolve secrets at runtime from the in-cluster 1Password Connect server.
Export before running anything that touches secrets:

    export OP_CONNECT_HOST="https://<connect-host>"   # cluster Connect endpoint
    export OP_CONNECT_TOKEN="$(op read 'op://lab/onepassword-connect/token')"

Lint and --syntax-check never need these (lookups are lazy).

## Scheduled applies (Semaphore)

`proxmox.yml`, `dns-lb.yml` and `home-access.yml` run daily from a
[Semaphore UI](https://semaphoreui.com/) instance in the homelab Kubernetes
cluster, so **merging to `main` means the
change is applied on the next scheduled run**. Ops playbooks are never
scheduled. See [docs/semaphore.md](docs/semaphore.md) for the deployment and
configuration runbook.

## Usage

### Build the SFTP Container

```bash
cd build/sftp
podman build -t sftp .
```

Deploy to Kubernetes with an NFS PersistentVolume for scanner document uploads.

## Technology Stack

| Technology | Role |
|------------|------|
| Ansible | Provisioning and configuration management |
| Proxmox | Hypervisor |
| Talos Linux | Immutable Kubernetes OS |
| NFS | Shared storage, DNS backups |
| 1Password CLI | Secrets management |
| Alpine Linux | Base for SFTP container |
| Podman | Container builds |
