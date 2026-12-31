output "url" {
  description = "Public URL of Home Assistant"
  value       = "https://${var.hostname}"
}

output "oidc_callback_url" {
  description = "Callback URL for the Home Assistant OIDC client in Pocket ID"
  value       = "https://${var.hostname}/auth/oidc/callback"
}

output "internal_url" {
  description = "URL of Home Assistant inside the house"
  value       = "https://${var.internal_hostname}"
}

output "internal_oidc_callback_url" {
  description = "Second callback URL for the Home Assistant OIDC client in Pocket ID"
  value       = "https://${var.internal_hostname}/auth/oidc/callback"
}

output "tunnel_token" {
  description = "Token for the Cloudflared app in Home Assistant. Store it in 1Password."
  value       = data.cloudflare_zero_trust_tunnel_cloudflared_token.home_assistant.token
  sensitive   = true
}
