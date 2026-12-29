terraform {
  required_version = ">= 1.12.0"

  # The backend is here and not in backend.tf on purpose. CI treats every
  # directory with a backend.tf as a workspace it can plan and apply, and
  # GitHub-hosted runners can't reach Proxmox on the Lab VLAN. See README.md.
  backend "gcs" {
    bucket = "bruner-infra"
    prefix = "platforms/proxmox/"
  }

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.127.0"
    }
  }
}
