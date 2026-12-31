# Semaphore: Scheduled Ansible Applies

Canonical runbook for deploying and configuring [Semaphore UI](https://semaphoreui.com/)
to run this repo's Ansible playbooks on a schedule. A separate session in the
`homelab-k8s` repo reads this document before writing any manifests.

## Purpose

Semaphore exists to run `ansible/playbooks/site.yml` on a daily schedule so the
lab converges to what is in `main` without manual intervention. Configuration
drift on the Proxmox hosts, the PXE server, the DNS/LB pis, and the WARP
connector gets corrected automatically instead of accumulating until the next
hand-run.

Only the four config playbooks (via `site.yml`) are ever scheduled. The
playbooks under `ansible/playbooks/ops/` (`capacity-report.yml`,
`provision-worker.yml`, `download-talos.yml`) are **manual-only**: they get
task templates in Semaphore so they can be triggered from the UI, but they must
never be given a schedule.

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
   values injected into the pod. The **`site`** task template additionally
   needs `CHRONOS_BASE_URL` (`https://chronos.bruner.family/ping`) and
   `CHRONOS_SITE_TOKEN` (from a `chronos-site-converge` 1Password item, field
   `token`, vault `lab` — same pattern as the per-host
   `chronos-ns1-dns-backup`/`chronos-ns2-dns-backup` items) so the
   `chronos_site_status` callback plugin (`ansible/callback_plugins/`) can
   report the scheduled converge run's start/success/failure. The
   **`home-access`** template reports to a Chronos job of its own, so it needs
   `CHRONOS_BASE_URL` and `CHRONOS_HOME_ACCESS_TOKEN` (that job's ping token).
   Without the token it runs normally and reports nothing. Other task templates
   don't need these vars — the plugin only activates for the playbooks in its
   `TOKEN_VARS`.

4. **Task templates** — one template per playbook:

   | Template | Playbook | Schedule |
   |---|---|---|
   | site | `playbooks/site.yml` | daily (see below) |
   | dns-lb | `playbooks/dns-lb.yml` | none (manual) |
   | pxe | `playbooks/pxe.yml` | none (manual) |
   | warp-connector | `playbooks/warp-connector.yml` | none (manual) |
   | proxmox | `playbooks/proxmox.yml` | none (manual) |
   | home-access | `playbooks/home-access.yml` | daily (see below) |
   | ops: capacity-report | `playbooks/ops/capacity-report.yml` | **never** |
   | ops: provision-worker | `playbooks/ops/provision-worker.yml` | **never** |
   | ops: download-talos | `playbooks/ops/download-talos.yml` | **never** |

   The individual config playbook templates exist for targeted manual runs;
   the ops templates exist for one-off operational tasks and must not be
   scheduled under any circumstances.

## Schedules

- **Daily apply**: `site.yml` every day at 11:45 UTC (05:45 CST, 06:45 CDT) —
  cron `45 11 * * *`.
  - **Limit**: `proxmox,dns_lb`. The `pxe` group is left out because that
    container was deleted on 2026-12-29.
  - **Tags**: none. `--tags dns,lb` would skip the Proxmox role, which the same
    run keeps in line. Use tags for one-off runs, such as `--limit ns2 --tags lb`
    for Caddy alone.
- **Daily home-access apply**: `home-access.yml` every day at 12:15 UTC (06:15
  CST, 07:15 CDT) — cron `15 12 * * *`, limit `dns_lb`. It's after the daily
  apply, which takes about 13 minutes, so it also puts right anything that run
  breaks. If `home-access.yml` is ever imported in `site.yml`, delete this
  schedule and its Chronos job.
- **First-month check run**: for the first month, an additional template runs
  `site.yml` with `--check --diff` every Wednesday at 04:00 — cron
  `0 4 * * 3`. This surfaces what the next apply would change without
  touching anything. Delete this template once a few weeks of clean runs have
  established confidence in the scheduled apply.

### Before adding a DNS/LB Pi to the scheduled run

A full run sets up the DNS backup before Caddy, so a missing item here fails the
run before Caddy is updated. Until all four are in place, name the working Pi in
the limit instead of the group, for example `proxmox,ns1`.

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
