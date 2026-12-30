# ---------------------------------------------------------------------------
# ha-mcp (ha-mcp.bruner.family)
#
# The MCP server inside Home Assistant, reached by Claude through the
# home-mcp.bruner.family portal (../mcp-portal/home-mcp.tf). Same shape as
# Bruner-Family/unifi-mcp, except that it shares Home Assistant's tunnel,
# because the connector already runs next to the server.
#
# ha-mcp acts as a Home Assistant administrator for every caller and does not
# check identity itself. Its webhook address is secret, but the Access check
# in cloudflared is the real control: keep access.required = true.
#
# After the first apply, authorize the server once in the dashboard (Zero
# Trust > Access controls > AI controls > MCP Portals > MCP servers). Until
# then it has no tool list and can't be added to the portal.
# ---------------------------------------------------------------------------

locals {
  # Callbacks the portal uses with this server's Access app: the dashboard one
  # for the one-time authorization, the portal one for each user's own.
  mcp_portal_redirect_uris = [
    "https://dash.cloudflare.com/${var.cloudflare_account_id}/one/access-controls/ai-controls/mcp-server/oauth-callback/${var.mcp_server_id}",
    "https://${var.mcp_portal_hostname}/servers-callback",
  ]
}

resource "cloudflare_zero_trust_access_application" "ha_mcp" {
  account_id = var.cloudflare_account_id
  name       = "ha-mcp"
  type       = "self_hosted"
  domain     = var.mcp_hostname
  destinations = [
    {
      type = "public"
      uri  = var.mcp_hostname
    },
  ]

  session_duration          = var.session_duration
  app_launcher_visible      = false
  allowed_idps              = var.identity_provider_ids
  auto_redirect_to_identity = length(var.identity_provider_ids) == 1

  # Managed OAuth: Access is the OAuth authorization server for the portal.
  oauth_configuration = {
    enabled = true
    dynamic_client_registration = {
      enabled                = true
      allowed_uris           = local.mcp_portal_redirect_uris
      allow_any_on_localhost = false
      allow_any_on_loopback  = false
    }
    grant = {
      session_duration      = var.mcp_oauth_session_duration
      access_token_lifetime = var.mcp_oauth_access_token_lifetime
    }
  }

  policies = [
    {
      name       = "allow-owner"
      decision   = "allow"
      precedence = 1
      include = [
        for e in var.allowed_emails : {
          email = {
            email = e
          }
        }
      ]
    },
  ]
}

resource "cloudflare_dns_record" "ha_mcp" {
  zone_id = var.cloudflare_zone_id
  name    = var.mcp_hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.home_assistant.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "ha-mcp, on the Home Assistant tunnel (managed by Terraform, homelab-automation)"

  depends_on = [cloudflare_zero_trust_tunnel_cloudflared_config.home_assistant]
}

resource "cloudflare_zero_trust_access_ai_controls_mcp_server" "ha_mcp" {
  account_id  = var.cloudflare_account_id
  id          = var.mcp_server_id
  name        = var.mcp_server_id
  description = "Home Assistant through ha-mcp (managed by Terraform, homelab-automation)"
  hostname    = "https://${var.mcp_hostname}${var.mcp_webhook_path}"
  auth_type   = "oauth"

  depends_on = [cloudflare_dns_record.ha_mcp]
}

# Decides who sees this server in a portal. A server needs its own Access
# policy as well as the portal's.
resource "cloudflare_zero_trust_access_application" "ha_mcp_server" {
  account_id = var.cloudflare_account_id
  name       = "ha-mcp (portal server ${var.mcp_server_id})"
  type       = "mcp"
  destinations = [
    {
      type          = "via_mcp_server_portal"
      mcp_server_id = cloudflare_zero_trust_access_ai_controls_mcp_server.ha_mcp.id
    },
  ]

  allowed_idps              = var.identity_provider_ids
  auto_redirect_to_identity = length(var.identity_provider_ids) == 1
  cors_headers = {
    allow_all_headers = true
    allow_all_methods = true
    allow_all_origins = true
  }

  policies = [
    {
      name       = "allow-owner"
      decision   = "allow"
      precedence = 1
      include = [
        for e in var.allowed_emails : {
          email = {
            email = e
          }
        }
      ]
    },
  ]
}
