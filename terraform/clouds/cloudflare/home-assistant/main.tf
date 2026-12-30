# ---------------------------------------------------------------------------
# Home Assistant (ha.bruner.family)
#
# Home Assistant has its own tunnel. The connector is the Cloudflared app
# inside HAOS, so it needs no firewall rule from Lab to the VM, does not
# depend on the cluster, and moves with the VM.
# ---------------------------------------------------------------------------

resource "random_bytes" "tunnel_secret" {
  length = 32
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "home_assistant" {
  account_id    = var.cloudflare_account_id
  name          = "home-assistant"
  config_src    = "cloudflare"
  tunnel_secret = random_bytes.tunnel_secret.base64
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "home_assistant" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.home_assistant.id
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "home_assistant" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.home_assistant.id

  config = {
    ingress = [
      {
        hostname = var.hostname
        service  = var.origin_service
        origin_request = {
          # cloudflared also checks the Access token, so a missing or broken
          # Access app fails closed instead of exposing the login page.
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.home_assistant.aud]
          }
        }
      },
      {
        # Only ha-mcp's webhook is forwarded on this hostname (mcp.tf).
        hostname = var.mcp_hostname
        path     = "^${var.mcp_webhook_path}$"
        service  = var.origin_service
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.ha_mcp.aud]
          }
        }
      },
      {
        service = "http_status:404"
      },
    ]
  }
}

resource "cloudflare_zero_trust_access_application" "home_assistant" {
  account_id = var.cloudflare_account_id
  name       = "Home Assistant"
  type       = "self_hosted"
  domain     = var.hostname
  destinations = [
    {
      type = "public"
      uri  = var.hostname
    },
  ]

  session_duration          = var.session_duration
  allowed_idps              = var.identity_provider_ids
  auto_redirect_to_identity = length(var.identity_provider_ids) == 1

  policies = [
    {
      name       = "allow-household"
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

# Published last, once the route and the Access app exist.
resource "cloudflare_dns_record" "home_assistant" {
  zone_id = var.cloudflare_zone_id
  name    = var.hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.home_assistant.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "Home Assistant tunnel (managed by Terraform, homelab-automation)"

  depends_on = [cloudflare_zero_trust_tunnel_cloudflared_config.home_assistant]
}
