# ---------------------------------------------------------------------------
# Personal-data MCP portal (mcp.bruner.family)
#
# Claude adds one custom connector, https://mcp.bruner.family/mcp, signs in
# once with Pocket ID through Managed OAuth, and sees the enabled tools of
# every server below, prefixed with the server ID (mail_ping, ...).
#
# Only servers that read untrusted content and cannot act on the house
# belong here (mail, documents, notes). The portal adds tools that let the
# client switch servers on and off, so a server parked here "off" is still
# one injected instruction away. Home control gets its own portal.
#
# Design: Bruner-Family/icloud-mail-mcp docs/portal-design.md
# ---------------------------------------------------------------------------

locals {
  # Servers are registered by their own repos (cloudflare_..._mcp_server plus
  # a type "mcp" Access app). Add one here only after it exists and has been
  # authorized once in the dashboard (Zero Trust > Access controls >
  # AI controls > MCP Portals > MCP servers); until then it has no tool
  # list and the portal rejects enabled_tools that name its tools.
  #
  # Every tool is hidden unless listed in enabled_tools, including tools a
  # server adds later.
  servers = {
    mail = {
      # icloud-mail-mcp cannot send, move or delete mail. mark_read and
      # mark_unread change only the read flag; list_accounts names the
      # iCloud accounts it reads. These three were enabled in the dashboard
      # (the server is default-enabled there today); listing them here keeps
      # the next apply from hiding them.
      # get_attachment opens a message's files as text or a picture.
      # create_draft adds a message to Drafts, which only the owner can send,
      # change or delete.
      enabled_tools = [
        "ping",
        "list_accounts",
        "list_mailboxes",
        "search_messages",
        "get_message",
        "get_thread",
        "get_attachment",
        "mark_read",
        "mark_unread",
        "create_draft",
      ]
    }
  }
}

resource "cloudflare_zero_trust_access_ai_controls_mcp_portal" "mcp" {
  account_id  = var.cloudflare_account_id
  id          = "mcp"
  name        = "mcp"
  description = "Personal data: mail, documents, notes (managed by Terraform)"
  hostname    = var.portal_hostname

  # Code Mode would let one call chain several tools in a sandbox. With a
  # small, injection-exposed tool surface the plain tool list is easier to
  # reason about.
  code_mode = "off"

  servers = length(local.servers) == 0 ? null : [
    for id, s in local.servers : {
      server_id = id
      # Each user authorizes the backend with their own Access identity, so
      # the backend sees their email in Cf-Access-Jwt-Assertion.
      on_behalf        = true
      default_disabled = true
      updated_tools = [
        for t in s.enabled_tools : {
          name    = t
          enabled = true
        }
      ]
    }
  ]
}

# The portal's own Access app is not created automatically through the API
# or Terraform; it is a separate app of type mcp_portal.
resource "cloudflare_zero_trust_access_application" "mcp_portal" {
  account_id = var.cloudflare_account_id
  name       = "MCP portal (${var.portal_hostname})"
  type       = "mcp_portal"
  domain     = var.portal_hostname
  destinations = [
    {
      type = "public"
      uri  = var.portal_hostname
    },
  ]

  # app_launcher_visible is not accepted on mcp_portal apps.
  session_duration          = var.session_duration
  allowed_idps              = var.identity_provider_ids
  auto_redirect_to_identity = length(var.identity_provider_ids) == 1

  # Managed OAuth: Access is the OAuth authorization server, so Claude's
  # custom connector can complete the MCP OAuth flow.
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

  depends_on = [cloudflare_zero_trust_access_ai_controls_mcp_portal.mcp]
}

# The portal answers on Cloudflare's agents gateway; without this record the
# hostname returns 522. A new portal hostname can return 1014 for a couple
# of minutes after creation.
resource "cloudflare_dns_record" "mcp_portal" {
  zone_id = var.cloudflare_zone_id
  name    = var.portal_hostname
  type    = "CNAME"
  content = "gateway.agents.cloudflare.com"
  proxied = true
  ttl     = 1
  comment = "MCP portal (managed by Terraform, homelab-automation)"
}
