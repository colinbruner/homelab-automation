# ---------------------------------------------------------------------------
# House-control MCP portal (home-mcp.bruner.family)
#
# A second portal, separate from mcp.bruner.family, for servers that can see
# or act on the house (UniFi first). Claude adds it as its own custom
# connector, so mail and house tools never share a session or an OAuth grant,
# and an instruction injected through mail cannot reach these tools.
#
# Plan: "UniFi MCP: review and self-hosted deployment plan" (Claude Doc).
# ---------------------------------------------------------------------------

locals {
  # Same rule as local.servers in main.tf: add a server only after its own
  # repo has registered it and it has been authorized once in the dashboard.
  home_servers = {
    unifi = {
      # Read-only: the server runs in read-only mode, and unifi_read refuses
      # any tool that is not annotated read-only. unifi_change,
      # unifi_disrupt and unifi_load_tools stay hidden.
      enabled_tools = [
        "unifi_tool_index",
        "unifi_read",
      ]
      # default_disabled alone did not hide the rest: the server registration
      # marks every tool enabled, and the portal served all eight. So name
      # each one that must stay hidden. A tool the server adds later is not
      # covered here; check the portal after unifi-mcp upgrades.
      disabled_tools = [
        "unifi_change",
        "unifi_disrupt",
        "unifi_load_tools",
        "unifi_get_support_bundle",
        "unifi_get_incident_evidence",
        "unifi_get_client_details",
      ]
    }
  }
}

resource "cloudflare_zero_trust_access_ai_controls_mcp_portal" "home_mcp" {
  account_id  = var.cloudflare_account_id
  id          = "home-mcp"
  name        = "home-mcp"
  description = "House control: network, cameras, devices (managed by Terraform)"
  hostname    = var.home_portal_hostname

  code_mode = "off"

  servers = length(local.home_servers) == 0 ? null : [
    for id, s in local.home_servers : {
      server_id        = id
      on_behalf        = true
      default_disabled = true
      updated_tools = concat(
        [
          for t in s.enabled_tools : {
            name    = t
            enabled = true
          }
        ],
        [
          for t in lookup(s, "disabled_tools", []) : {
            name    = t
            enabled = false
          }
        ],
      )
    }
  ]
}

resource "cloudflare_zero_trust_access_application" "home_mcp_portal" {
  account_id = var.cloudflare_account_id
  name       = "MCP portal (${var.home_portal_hostname})"
  type       = "mcp_portal"
  domain     = var.home_portal_hostname
  destinations = [
    {
      type = "public"
      uri  = var.home_portal_hostname
    },
  ]

  session_duration          = var.session_duration
  allowed_idps              = var.identity_provider_ids
  auto_redirect_to_identity = length(var.identity_provider_ids) == 1

  oauth_configuration = {
    enabled = true
    dynamic_client_registration = {
      enabled                = true
      allowed_uris           = var.oauth_redirect_uris
      allow_any_on_localhost = false
      allow_any_on_loopback  = false
    }
    grant = {
      session_duration      = var.oauth_session_duration
      access_token_lifetime = var.oauth_access_token_lifetime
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

  depends_on = [cloudflare_zero_trust_access_ai_controls_mcp_portal.home_mcp]
}

resource "cloudflare_dns_record" "home_mcp_portal" {
  zone_id = var.cloudflare_zone_id
  name    = var.home_portal_hostname
  type    = "CNAME"
  content = "gateway.agents.cloudflare.com"
  proxied = true
  ttl     = 1
  comment = "House-control MCP portal (managed by Terraform, homelab-automation)"
}
