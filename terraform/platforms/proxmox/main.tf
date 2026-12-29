locals {
  hosts = toset([for n in var.nodes : n.host])
}

# The Talos disk image, on every host that runs a node.
resource "proxmox_download_file" "talos" {
  for_each = local.hosts

  node_name    = each.key
  datastore_id = "local"
  content_type = "import"
  url          = "https://factory.talos.dev/image/${var.talos_schematic_id}/${var.talos_version}/nocloud-amd64.qcow2"
  file_name    = "talos-${var.talos_version}-${substr(var.talos_schematic_id, 0, 8)}-nocloud-amd64.qcow2"

  # The Image Factory may rebuild an image with a different size. Don't
  # re-download it because of that.
  overwrite = false
}

resource "proxmox_virtual_environment_vm" "node" {
  for_each = var.nodes

  name        = each.key
  node_name   = each.value.host
  vm_id       = each.value.vm_id
  description = "Talos node, managed by Terraform (homelab-automation terraform/platforms/proxmox)."
  tags        = ["talos", "terraform", split("-", each.key)[0]]

  # Control planes first, workers 60 seconds later. These match the Ansible
  # proxmox role (tasks/vms.yml), which checks them weekly.
  on_boot = true

  startup {
    order    = startswith(each.key, "control-") ? 1 : 2
    up_delay = startswith(each.key, "control-") ? 60 : -1
  }

  scsi_hardware = "virtio-scsi-single"
  boot_order    = ["scsi0"]

  operating_system {
    type = "l26"
  }

  cpu {
    cores = each.value.cores
    type  = "x86-64-v2-AES"
  }

  # No ballooning: Talos doesn't support memory hotplug.
  memory {
    dedicated = each.value.memory_mb
    floating  = 0
  }

  # In maintenance mode the agent isn't running yet, so don't wait long for it.
  agent {
    enabled = true
    timeout = "10s"
  }

  disk {
    interface    = "scsi0"
    datastore_id = "local-lvm"
    import_from  = proxmox_download_file.talos[each.value.host].id
    size         = each.value.disk_gb
    discard      = "on"
    ssd          = true
    iothread     = true
  }

  network_device {
    bridge = "vmbr0"
    model  = "virtio"
  }

  # Gives the node its final address while it's still in maintenance mode, so
  # `apply-config.sh -b -e <ip>` works without looking up a DHCP lease.
  initialization {
    datastore_id = "local-lvm"

    dns {
      servers = var.dns_servers
    }

    ip_config {
      ipv4 {
        address = "${each.value.ip}/24"
        gateway = var.gateway
      }
    }
  }

  lifecycle {
    # Talos upgrades itself in place. A newer boot image must not replace a
    # running node.
    ignore_changes = [disk[0].import_from]
  }
}
