# ---------------------------------------------------------------------------
# House-control MCP portal (home-mcp.bruner.family)
#
# A second portal, separate from mcp.bruner.family, for servers that can see
# or act on the house (UniFi Network, the UNAS and Home Assistant). Claude adds it
# as its own custom connector, so mail and house tools never share a session
# or an OAuth grant, and an instruction injected through mail cannot reach
# these tools.
#
# Plan: "UniFi MCP: review and self-hosted deployment plan" (Claude Doc).
# ---------------------------------------------------------------------------

locals {
  # Same rule as local.servers in main.tf: add a server only after its own
  # repo has registered it and it has been authorized once in the dashboard.
  home_servers = {
    unifi = {
      # Every tool, writes included: the server previews each write and needs
      # its own preview token to confirm it, and keeps tools that erase data
      # behind a closed gate (Bruner-Family/unifi-mcp, deploy/k8s/config.env).
      # default_disabled does not hide a tool left out of this list (the
      # portal served all eight anyway), so list each one: a tool the server
      # adds in a later release shows up, so check the portal after
      # unifi-mcp upgrades.
      enabled_tools = [
        "unifi_tool_index",
        "unifi_read",
        "unifi_change",
        "unifi_disrupt",
        "unifi_load_tools",
        "unifi_get_support_bundle",
        "unifi_get_incident_evidence",
        "unifi_get_client_details",
      ]
      # Tools to hide by name; empty for now.
      disabled_tools = []
    }
    unas = {
      # UniFi Drive on the UNAS, writes included (Bruner-Family/unifi-mcp,
      # drive/). The server previews each write and needs its own preview
      # token to confirm it; it has no tool that deletes a drive or data.
      enabled_tools = [
        "drive_tool_index",
        "drive_read",
        "drive_change",
        "drive_disrupt",
      ]
      # Not needed: drive_read, drive_change and drive_disrupt reach every
      # tool. Listed because default_disabled alone does not hide it.
      disabled_tools = [
        "drive_load_tools",
      ]
    }
    homeassistant = {
      # Home Assistant through ha-mcp, with full admin access
      # (../home-assistant/mcp.tf). This is its search catalog: the three
      # ha_call_* tools reach every other ha-mcp tool, so hiding a single
      # tool here does not block it. Restrict tools in ha-mcp's own settings.
      enabled_tools = [
        "ha_search_tools",
        "ha_call_read_tool",
        "ha_call_write_tool",
        "ha_call_delete_tool",
        "ha_search",
        "ha_get_overview",
        "ha_get_skill_guide",
        "ha_config_get_automation",
        "ha_config_set_automation",
        "ha_manage_backup",
        "ha_report_issue",
      ]
      disabled_tools = []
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
