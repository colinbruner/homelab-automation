variable "proxmox_endpoint" {
  description = "Proxmox API URL. Any cluster member can manage all three hosts."
  type        = string
  default     = "https://pve1.colinbruner.com:8006/"
}

variable "talos_version" {
  description = "Talos version of the boot image. Only used when a VM is created; running nodes are upgraded with talosctl."
  type        = string
  default     = "v1.15.0"
}

variable "talos_schematic_id" {
  description = "Image Factory schematic (qemu-guest-agent only). Keep in step with homelab-talos scripts/lib/consts.sh."
  type        = string
  default     = "ce4c980550dd2ab1b17bbf2b08801c7eb59418eafe8f279833297925d67c7515"
}

variable "gateway" {
  description = "Default gateway of the Lab VLAN."
  type        = string
  default     = "192.168.10.1"
}

variable "dns_servers" {
  description = "Resolvers used until the Talos machine config is applied."
  type        = list(string)
  default     = ["192.168.10.1", "9.9.9.9"]
}

variable "nodes" {
  description = "Talos VMs, keyed by hostname."
  type = map(object({
    host      = string # Proxmox host, also the Kubernetes zone label
    vm_id     = number
    ip        = string
    cores     = number
    memory_mb = number
    disk_gb   = number
  }))

  # VM IDs are the last octet of the IP plus 100. They're deliberately not the
  # IDs of the pre-rebuild VMs (100-103, 201-213): Proxmox prunes backups per
  # VM ID, so reusing one would age out the old cluster's last backup.
  #
  # Disks fit inside each host's thin pool without overcommitting it:
  # pve1 100 of 137 GiB, pve2 60 of 63 GiB, pve3 20 of 141 GiB.
  default = {
    control-01 = { host = "pve1", vm_id = 121, ip = "192.168.10.21", cores = 2, memory_mb = 4096, disk_gb = 20 }
    control-02 = { host = "pve2", vm_id = 122, ip = "192.168.10.22", cores = 2, memory_mb = 4096, disk_gb = 20 }
    control-03 = { host = "pve3", vm_id = 123, ip = "192.168.10.23", cores = 2, memory_mb = 4096, disk_gb = 20 }
    worker-01  = { host = "pve1", vm_id = 131, ip = "192.168.10.31", cores = 4, memory_mb = 8192, disk_gb = 80 }
    worker-02  = { host = "pve2", vm_id = 132, ip = "192.168.10.32", cores = 4, memory_mb = 8192, disk_gb = 40 }
  }

  validation {
    condition     = alltrue([for name, _ in var.nodes : can(regex("^(control|worker)-[0-9]{2}$", name))])
    error_message = "Node names must look like control-01 or worker-01; the tags and the Ansible start order depend on it."
  }

  validation {
    condition     = length(distinct([for n in var.nodes : n.ip])) == length(var.nodes) && length(distinct([for n in var.nodes : n.vm_id])) == length(var.nodes)
    error_message = "Every node needs its own IP and VM ID."
  }
}
