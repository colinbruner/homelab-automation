variable "cloudflare_api_token" {
  description = "Short-lived bootstrap token with Account API Tokens Write. Pass it as TF_VAR_cloudflare_api_token; never write it to a file."
  type        = string
  sensitive   = true
}

variable "cloudflare_account_id" {
  description = "Cloudflare account that owns the tokens"
  type        = string
}

variable "cloudflare_zone_id" {
  description = "Zone the tokens may edit DNS in (bruner.family)"
  type        = string
}
