variable "cloudflare_api_token" {
  description = "Cloudflare API token. Account: Access: Apps and Policies Edit, MCP Portals Write. Zone (bruner.family): DNS Edit."
  type        = string
  sensitive   = true
}

variable "cloudflare_account_id" {
  description = "Cloudflare account ID"
  type        = string
}

variable "cloudflare_zone_id" {
  description = "Zone ID of bruner.family, which holds the portal hostname"
  type        = string
}

variable "zone_name" {
  description = "Zone the portal hostname lives in"
  type        = string
  default     = "bruner.family"
}

variable "portal_hostname" {
  description = "Hostname of the personal-data MCP portal. One label under the zone, so Universal SSL covers it."
  type        = string
  default     = "mcp.bruner.family"

  validation {
    condition     = can(regex("^[a-z0-9-]+\\.${replace(var.zone_name, ".", "\\.")}$", var.portal_hostname))
    error_message = "portal_hostname must be exactly one label under zone_name, e.g. mcp.bruner.family."
  }
}

variable "identity_provider_ids" {
  description = "Access identity providers allowed to sign in to the portal. Use the Pocket ID IdP the MCP backends use, so one passkey sign-in covers both."
  type        = list(string)

  validation {
    condition     = length(var.identity_provider_ids) > 0
    error_message = "At least one identity provider is required."
  }
}

variable "allowed_emails" {
  description = "Emails allowed through the portal's Access policy. Sensitive so they stay out of plan output, which is posted publicly."
  type        = list(string)
  sensitive   = true
}

variable "oauth_redirect_uris" {
  description = "Redirect URIs MCP clients may register through Managed OAuth"
  type        = list(string)
  default     = ["https://claude.ai/api/mcp/auth_callback"]
}

variable "session_duration" {
  description = "Access session length for the portal"
  type        = string
  default     = "24h"
}

variable "oauth_session_duration" {
  description = "How long an MCP client's Managed OAuth grant lasts before the user signs in again"
  type        = string
  default     = "336h"
}

variable "oauth_access_token_lifetime" {
  description = "Lifetime of each Managed OAuth access token"
  type        = string
  default     = "1h"
}
