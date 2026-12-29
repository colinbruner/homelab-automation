# The API token comes from the environment (PROXMOX_VE_API_TOKEN), so it never
# lands in a file or in state. See README.md.
provider "proxmox" {
  endpoint = var.proxmox_endpoint
}
