# Proxmox VMs for the Talos cluster

Defines the five Talos VMs. Terraform creates each VM from a Talos Image Factory
disk image, and the VM boots into maintenance mode at its final IP address. The
machine config, bootstrap and upgrades are in
[homelab-talos](https://github.com/colinbruner/homelab-talos); a full rebuild is
in its `docs/rebuild.md`.

| Node | Host | VM ID | IP | Size |
|---|---|---|---|---|
| control-01 | pve1 | 121 | 192.168.10.21 | 2 vCPU / 4 GiB / 20 GB |
| control-02 | pve2 | 122 | 192.168.10.22 | 2 vCPU / 4 GiB / 20 GB |
| control-03 | pve3 | 123 | 192.168.10.23 | 2 vCPU / 4 GiB / 20 GB |
| worker-01 | pve1 | 131 | 192.168.10.31 | 4 vCPU / 8 GiB / 80 GB |
| worker-02 | pve2 | 132 | 192.168.10.32 | 4 vCPU / 8 GiB / 40 GB |

The IPs are the ones the UNAS exports and firewall rules already allow. Changing
one means changing those too.

## Run it from a machine on the LAN, not from CI

GitHub-hosted runners can't reach Proxmox, and the self-hosted ones run inside
the cluster this creates. CI plans and applies every directory with a
`backend.tf`, so the backend is in `versions.tf` here. **Don't add a
`backend.tf`.** `terraform fmt` still runs in CI; `validate` doesn't.

```bash
gcloud auth application-default login    # state is in gs://bruner-infra
export PROXMOX_VE_API_TOKEN="$(op read 'op://Homelab/Proxmox Terraform Token/credential')"
terraform init
terraform plan
```

## One-time Proxmox setup

On any Proxmox host, as root. The first command lets the `local` storage hold
disk images; the rest create a user limited to VMs and storage.

```bash
pvesm set local --content backup,vztmpl,iso,import
pveum role add Terraform --privs 'Datastore.Allocate Datastore.AllocateSpace Datastore.AllocateTemplate Datastore.Audit Pool.Audit SDN.Audit SDN.Use Sys.AccessNetwork Sys.Audit VM.Allocate VM.Audit VM.Config.CDROM VM.Config.CPU VM.Config.Cloudinit VM.Config.Disk VM.Config.HWType VM.Config.Memory VM.Config.Network VM.Config.Options VM.GuestAgent.Audit VM.PowerMgmt'
pveum user add terraform@pve
pveum acl modify / --users terraform@pve --roles Terraform
pveum user token add terraform@pve terraform --privsep 0
```

Save the token in 1Password as `Proxmox Terraform Token` in the Homelab vault,
field `credential`, in the form `terraform@pve!terraform=<secret>`.

## Changing things

- **Talos version:** upgrade running nodes with homelab-talos
  `scripts/upgrade-talos.sh`. `talos_version` here only affects new VMs.
- **Size:** CPU and memory changes need a VM restart. Drain the node first and
  use `-target` for one node at a time. Disks can grow, not shrink.
- **Start order** is set only by the Ansible `proxmox` role (`--tags vms`),
  because Proxmox requires `Sys.Modify` on `/` for it. Run the role after
  creating VMs. It also checks start on boot, discard and the guest agent.
