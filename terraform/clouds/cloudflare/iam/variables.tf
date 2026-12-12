variable "cloudflare_api_token" {
  description = "Bootstrap Cloudflare API token used only for local applies of this workspace — requires Account:Account API Tokens:Write. Never store this in GitHub."
  type        = string
  sensitive   = true
}

variable "cloudflare_account_id" {
  description = "Cloudflare account ID that owns the CI token and the resources it manages"
  type        = string
}

variable "cloudflare_zone_id" {
  description = "Zone ID for colinbruner.com — the only zone CI manages DNS records in"
  type        = string
}

variable "ci_token_name" {
  description = "Display name of the account-owned token GitHub Actions uses"
  type        = string
  default     = "homelab-automation-terraform-ci"
}
