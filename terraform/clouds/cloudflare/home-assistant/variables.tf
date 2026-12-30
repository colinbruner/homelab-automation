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
