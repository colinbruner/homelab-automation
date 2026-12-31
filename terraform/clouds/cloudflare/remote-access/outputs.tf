output "tunnel_token" {
  description = "Token for cloudflared on the DNS Pis. Store it in 1Password (docs/home-access.md)."
  value       = data.cloudflare_zero_trust_tunnel_cloudflared_token.home_access.token
  sensitive   = true
}
