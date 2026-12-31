variable "cloudflare_api_token" {
  description = "Cloudflare API token. Account: Zero Trust Write, Cloudflare Tunnel Write. Created by ../api-tokens."
  type        = string
  sensitive   = true
}

variable "cloudflare_account_id" {
  description = "Cloudflare account ID"
  type        = string
}

variable "identity_provider_ids" {
  description = "Access identity providers allowed to enroll a device. Use the Pocket ID IdP."
  type        = list(string)

  validation {
    condition     = length(var.identity_provider_ids) > 0
    error_message = "At least one identity provider is required."
  }
}

variable "allowed_emails" {
  description = "Emails that may enroll a device and reach home. Sensitive so they stay out of plan output, which is posted publicly."
  type        = list(string)
  sensitive   = true

  validation {
    condition     = length(var.allowed_emails) > 0
    error_message = "allowed_emails must contain at least one address."
  }
}

variable "beacon_sha256" {
  description = "SHA-256 fingerprint of the home beacon's certificate, 64 hex characters without colons. Not a secret; see docs/home-access.md for how to make it."
  type        = string

  validation {
    condition     = can(regex("^[0-9A-Fa-f]{64}$", var.beacon_sha256))
    error_message = "beacon_sha256 must be 64 hex characters, without colons."
  }
}

variable "beacon_ip" {
  description = "Address of the home beacon (ns2, see ansible/roles/home_access). The client never sends this address through the tunnel, so it can't be a destination."
  type        = string
  default     = "192.168.1.4"
}

variable "beacon_port" {
  description = "Port of the home beacon"
  type        = number
  default     = 3333
}

variable "home_dns_server" {
  description = "Resolver at home for home_dns_suffixes (ns1). Must be reachable through a destination that allows port 53."
  type        = string
  default     = "192.168.1.3"
}

variable "home_dns_suffixes" {
  description = "Names only the home resolver knows. The *-internal.colinbruner.com names are in public DNS, so they need nothing here."
  type        = list(string)
  default     = ["bruner.home", "bruner.lab"]
}

variable "team_domain_ips" {
  description = "Addresses Cloudflare publishes for every <team>.cloudflareaccess.com, from its split tunnels page. Addresses rather than the name, so the team name stays out of public plan output."
  type        = list(string)
  default     = ["104.19.194.29", "104.19.195.29"]
}

variable "identity_provider_host" {
  description = "Hostname of the Pocket ID sign-in page"
  type        = string
  default     = "auth.colinbruner.com"
}

variable "reconnect_after_seconds" {
  description = "How long the client stays off after someone turns it off. iOS runs one VPN at a time, so this is also how long a Teleport session gets before Cloudflare One comes back."
  type        = number
  default     = 3600
}

# The one list of what an enrolled device can reach. It drives the tunnel's
# routes, what the client sends to Cloudflare, and the Gateway allow rules, so
# an address that isn't here is unreachable in three places.
#
# Traffic leaves from the Pis (192.168.1.3 and .4), so UniFi's rules for them
# apply too. Everything here is already open to the Pis except Proxmox, which
# needs the UniFi policy described in docs/home-access.md.
variable "destinations" {
  description = "What enrolled devices can reach at home, by name. precedence orders the Gateway rules and must be unique and below 9000."
  type = map(object({
    precedence = number
    ips        = list(string)
    ports      = list(number)
  }))
  default = {
    "UniFi console" = {
      precedence = 100
      ips        = ["192.168.1.1"]
      ports      = [443]
    }
    "ns1 DNS, Caddy and SSH" = {
      precedence = 110
      ips        = ["192.168.1.3"]
      ports      = [22, 53, 80, 443, 53443]
    }
    "Lab web apps" = {
      precedence = 120
      ips        = ["192.168.10.240"]
      ports      = [80, 443]
    }
    "UNAS web and files" = {
      precedence = 130
      ips        = ["192.168.10.5"]
      ports      = [443, 445]
    }
    "TrueNAS web" = {
      precedence = 140
      ips        = ["192.168.10.50"]
      ports      = [443]
    }
    "Proxmox web and SSH" = {
      precedence = 150
      ips        = ["192.168.10.11", "192.168.10.12", "192.168.10.13"]
      ports      = [22, 8006]
    }
    "Home Assistant" = {
      precedence = 160
      ips        = ["192.168.30.10"]
      ports      = [80]
    }
  }

  validation {
    condition     = alltrue([for d in values(var.destinations) : d.precedence < 9000 && length(d.ips) > 0 && length(d.ports) > 0])
    error_message = "Every destination needs at least one IP, at least one port, and a precedence below 9000."
  }

  validation {
    condition     = length(distinct([for d in values(var.destinations) : d.precedence])) == length(var.destinations)
    error_message = "Each destination needs its own precedence."
  }

  validation {
    condition     = alltrue(flatten([for d in values(var.destinations) : [for ip in d.ips : can(cidrhost("${ip}/32", 0))]]))
    error_message = "ips must be single IPv4 addresses, not ranges."
  }
}
