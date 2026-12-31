# Semaphore: Scheduled Ansible Applies

Canonical runbook for deploying and configuring [Semaphore UI](https://semaphoreui.com/)
to run this repo's Ansible playbooks on a schedule. A separate session in the
`homelab-k8s` repo reads this document before writing any manifests.

## Purpose

Semaphore exists to run this repo's config playbooks every day so the lab
converges to what is in `main` without manual intervention. Configuration drift
on the Proxmox hosts and the DNS/LB pis gets corrected automatically instead of
accumulating until the next hand-run.

Only `proxmox.yml`, `dns-lb.yml` and `home-access.yml` are ever scheduled. The
playbooks under `ansible/playbooks/ops/` are **manual-only** and must never be
given a schedule.

## Deployment (homelab-k8s repo)

Semaphore is deployed as an ArgoCD application in the homelab Kubernetes
cluster:

- **Image**: the official `semaphoreui/semaphore` image.
- **Database**: BoltDB (Semaphore's embedded store) on a PersistentVolumeClaim.
  No external database is needed at this scale; the PVC is the only state.
- **Secrets environment**: the pod gets `OP_CONNECT_HOST` (the cluster-local
  1Password Connect service URL) and `OP_CONNECT_TOKEN` sourced from a
  Kubernetes Secret. The Connect token must be scoped **read-only to the
  `semaphore` vault** — Semaphore only ever reads secrets, and the blast radius of a leaked
  token should stay small. Playbook runs inherit these env vars, which is how
  the `community.general.onepassword` lookups in `group_vars/` resolve.
- **`op` CLI binary**: the `community.general.onepassword` lookup is a wrapper
  around the 1Password `op` CLI — even in Connect mode it just passes
  `OP_CONNECT_HOST`/`OP_CONNECT_TOKEN` through to the binary. Lookups run on
  the Ansible controller (the Semaphore pod), so `op` must be present **inside
  the Semaphore container**; the remote hosts never need it. The official
  image does not ship it. Rather than maintaining a custom image, use an init
  container that copies the binary from 1Password's official image into a
  shared volume, mounted with `subPath` so it lands on the PATH Semaphore
  builds for task runs:

  ```yaml
  initContainers:
    - name: install-op
      image: 1password/op:2
      command: ["cp", "/usr/local/bin/op", "/op-bin/op"]
      volumeMounts:
        - name: op-bin
          mountPath: /op-bin
  containers:
    - name: semaphore
      # ...existing config...
      volumeMounts:
        - name: op-bin
          mountPath: /usr/local/bin/op
          subPath: op
  volumes:
    - name: op-bin
      emptyDir: {}
  ```
- **Network egress**: the pod must be able to reach the lab management networks
  `192.168.1.0/24` and `192.168.10.0/24` over SSH. Verify this with a debug pod
  (e.g. `kubectl run -it --rm debug --image=busybox -- sh`, then try connecting
  to a host on each subnet) **before** installing Semaphore — if egress is
  blocked, fix routing/NetworkPolicy first.
- **Repo access**: a GitHub deploy key (read-only) on
  `colinbruner/homelab-automation` so Semaphore can clone the repo.

## In-Semaphore setup

Configure the following inside the Semaphore UI once it is running:

1. **Key Store** — add an SSH key named `semaphore`. The private key is stored
   at `op://lab/semaphore-ssh/private-key`; paste it into the Key Store. It is
   never committed to any repo. The matching public key is distributed to all
   root-login hosts by the `lab_user` role via `lab_authorized_pubkeys` in
   `ansible/inventory/group_vars/all.yml`.

2. **Repository** — `colinbruner/homelab-automation`, branch `main`, playbook
   path `ansible/` (so `ansible.cfg`, `inventory/`, and relative role paths
   resolve correctly). Authenticate with the GitHub deploy key.

3. **Environment** — an environment exposing the two 1Password Connect
   variables (`OP_CONNECT_HOST`, `OP_CONNECT_TOKEN`) to task runs, matching the
   values injected into the pod. It also holds the two variables of the
   `chronos_site_status` callback plugin (`ansible/callback_plugins/`), which
   reports each run's start, success or failure to Chronos:

   - `CHRONOS_BASE_URL`: `https://chronos.bruner.family/ping`. Without it
     nothing is reported.
   - `CHRONOS_SITE_TOKEN`, as a **secret**: the ping token for `site`.

   The scheduled playbooks don't need a variable. The plugin reads the ping
   token of each one's Chronos job from the `semaphore` vault, field `token`:

   | Playbook | 1Password item | Chronos job |
   |---|---|---|
   | `proxmox.yml` | `chronos-proxmox` | `semaphore-proxmox` |
   | `dns-lb.yml` | `chronos-dns-lb` | `semaphore-dns-lb` |
   | `home-access.yml` | `chronos-home-access` | `semaphore-home-access` |

   Each job expects a ping every day, with an hour of grace, so Chronos also
   alerts when runs stop. If an item is missing, the run goes ahead, prints a
   warning and isn't reported.

4. **Task templates** — one template per playbook:

   | Template | Playbook | Limit | Schedule |
   |---|---|---|---|
   | proxmox | `playbooks/proxmox.yml` | `proxmox` | daily |
   | dns-lb | `playbooks/dns-lb.yml` | `dns_lb` | daily |
   | home-access | `playbooks/home-access.yml` | `dns_lb` | daily |
   | site | `playbooks/site.yml` | `proxmox,dns_lb` | none (manual) |

   All four let you set Limit and Tags per run.

   The ops playbooks (`playbooks/ops/`) have no templates. If one gets a
   template, it must not be scheduled under any circumstances.

## Schedules

One schedule per playbook, so that a failure in one doesn't stop the others.
When they all ran as `site.yml`, a Proxmox failure ended the run before it
reached the Pis.

| Template | Cron (UTC) | Central time | Takes about |
|---|---|---|---|
| proxmox | `45 11 * * *` | 05:45 CST, 06:45 CDT | 5 minutes |
| dns-lb | `0 12 * * *` | 06:00 CST, 07:00 CDT | 8 minutes |
| home-access | `15 12 * * *` | 06:15 CST, 07:15 CDT | 3 minutes |

Schedules set no tags. Use tags for one-off runs, such as `dns-lb` with limit
`ns2` and tag `lb` for Caddy alone.

### Before adding a DNS/LB Pi to the scheduled run

A full run sets up the DNS backup before Caddy, so a missing item here fails the
run before Caddy is updated. Until all four are in place, name the working Pi in
the limit instead of the group, for example `ns1`.

1. The Pi's `pi` user has the `semaphore@lab` public key (see `all.yml`) and
   passwordless sudo.
2. Chronos has a job for its DNS backup.
3. The 1Password item `chronos-<host>-dns-backup` is in the `semaphore` vault,
   with that job's token in the field `token`.
4. The UNAS allows its IP to mount the `homelab` NFS share.

`dns-lb.yml` updates one Pi at a time, so the other keeps answering DNS.

## Notifications

Configure a Semaphore alert integration (e.g. Telegram, Slack, or email) so
**failed tasks** send a notification. A silent scheduled failure is worse than
no schedule at all — drift correction that silently stops running looks
identical to a healthy lab until something breaks.

## Consequence: main is live

Once the daily schedule is enabled, **merging to `main` means Semaphore
applies it on the next scheduled run** — within a day, with no human in the
loop. The CI lint/syntax gate is load-bearing: it is the last check before a
change reaches real hosts. Treat every merge to `main` as a deploy.
