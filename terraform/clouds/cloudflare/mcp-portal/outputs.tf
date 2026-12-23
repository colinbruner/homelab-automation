output "portal_url" {
  description = "MCP endpoint to add as a custom connector in Claude"
  value       = "https://${var.portal_hostname}/mcp"
}

output "portal_access_application_aud" {
  description = "AUD tag of the portal's Access application"
  value       = cloudflare_zero_trust_access_application.mcp_portal.aud
}

output "servers_callback_url" {
  description = "Per-user OAuth callback the portal uses with each backend. Add it to every backend Access app's allowed redirect URIs."
  value       = "https://${var.portal_hostname}/servers-callback"
}

output "home_portal_url" {
  description = "MCP endpoint of the house-control portal, to add as its own custom connector in Claude"
  value       = "https://${var.home_portal_hostname}/mcp"
}

output "home_servers_callback_url" {
  description = "Per-user OAuth callback of the house-control portal. Add it to the allowed redirect URIs of every backend behind it."
  value       = "https://${var.home_portal_hostname}/servers-callback"
}
