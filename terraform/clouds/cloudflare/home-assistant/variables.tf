variable "cloudflare_api_token" {
  description = "Cloudflare API token. Account: Cloudflare Tunnel Edit, Access: Apps and Policies Edit. Zone (bruner.family): DNS Edit."
  type        = string
  sensitive   = true
}

variable "cloudflare_account_id" {
  description = "Cloudflare account ID"
  type        = string
}

variable "cloudflare_zone_id" {
  description = "Zone ID of bruner.family"
  type        = string
}

variable "zone_name" {
  description = "Zone the hostname lives in"
  type        = string
  default     = "bruner.family"
}

variable "hostname" {
  description = "Public hostname for Home Assistant. One label under the zone, so Universal SSL covers it."
  type        = string
  default     = "ha.bruner.family"

  validation {
    condition     = can(regex("^[a-z0-9-]+\\.${replace(var.zone_name, ".", "\\.")}$", var.hostname))
    error_message = "hostname must be exactly one label under zone_name, e.g. ha.bruner.family."
  }
}

variable "internal_hostname" {
  description = "Name for Home Assistant inside the house, served by Caddy on the DNS Pis. Must match the caddy_lb backend."
  type        = string
  default     = "ha-internal.bruner.family"

  validation {
    condition     = can(regex("^[a-z0-9-]+\\.${replace(var.zone_name, ".", "\\.")}$", var.internal_hostname))
    error_message = "internal_hostname must be exactly one label under zone_name, e.g. ha-internal.bruner.family."
  }
}

variable "internal_proxy_ip" {
  description = "Caddy's address for internal_hostname (ns1). ns2 can't be used: it is the home beacon, so phones on the home-access tunnel can't reach it (docs/home-access.md)."
  type        = string
  default     = "192.168.1.3"
}

variable "internal_acme_challenge_target" {
  description = "Where Caddy writes the certificate check for internal_hostname, in the zone its token can edit. Must match acme_challenge_domain in the caddy_lb role."
  type        = string
  default     = "_acme-challenge.ha-internal.colinbruner.com"
}

variable "origin_service" {
  description = "Where cloudflared reaches Home Assistant. cloudflared runs as an app inside HAOS, so this is the internal name, not the LAN address. HAOS serves on port 80 since 2026.8."
  type        = string
  default     = "http://homeassistant:80"
}

variable "access_team_name" {
  description = "Zero Trust team name (the <team> in <team>.cloudflareaccess.com)"
  type        = string
}

variable "identity_provider_ids" {
  description = "Access identity providers allowed to sign in. Use the Pocket ID IdP."
  type        = list(string)

  validation {
    condition     = length(var.identity_provider_ids) > 0
    error_message = "At least one identity provider is required."
  }
}

variable "allowed_emails" {
  description = "Emails allowed through Access. Sensitive so they stay out of plan output, which is posted publicly."
  type        = list(string)
  sensitive   = true

  validation {
    condition     = length(var.allowed_emails) > 0
    error_message = "allowed_emails must contain at least one address."
  }
}

variable "session_duration" {
  description = "Access session length"
  type        = string
  default     = "24h"
}

variable "mcp_hostname" {
  description = "Public hostname for ha-mcp, one label under the zone. Only the MCP portal uses it."
  type        = string
  default     = "ha-mcp.bruner.family"

  validation {
    condition     = can(regex("^[a-z0-9-]+\\.${replace(var.zone_name, ".", "\\.")}$", var.mcp_hostname))
    error_message = "mcp_hostname must be exactly one label under zone_name, e.g. ha-mcp.bruner.family."
  }
}

variable "mcp_webhook_path" {
  description = "Path of ha-mcp's webhook, with the search catalog suffix. Contains the secret webhook ID, so it is sensitive."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^/api/webhook/mcp_[0-9a-f]{32}/catalog/search$", var.mcp_webhook_path))
    error_message = "mcp_webhook_path must look like /api/webhook/mcp_<32 hex characters>/catalog/search."
  }
}

variable "mcp_portal_hostname" {
  description = "Hostname of the MCP portal this server is added to (managed in ../mcp-portal, home-mcp.tf)"
  type        = string
  default     = "home-mcp.bruner.family"
}

variable "mcp_server_id" {
  description = "Server ID in the MCP portal. Tools appear to clients as <id>_<tool>."
  type        = string
  default     = "homeassistant"

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.mcp_server_id))
    error_message = "mcp_server_id must be lowercase letters, digits and hyphens, with no underscores."
  }
}

variable "mcp_oauth_session_duration" {
  description = "How long the portal's OAuth grant for ha-mcp stays valid"
  type        = string
  default     = "336h" # 14 days
}

variable "mcp_oauth_access_token_lifetime" {
  description = "Lifetime of each OAuth access token issued to the portal"
  type        = string
  default     = "1h"
}
