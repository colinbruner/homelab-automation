# ---------------------------------------------------------------------------
# Remote access to home (Cloudflare One client on Colin's iPhone)
#
#   iPhone -> Cloudflare (Gateway rules) -> tunnel -> cloudflared on the DNS Pis
#
# The tunnel dials out, so there is no open port and no DNS record that shows
# the home IP. Design, setup order and rollback: docs/home-access.md.
# ---------------------------------------------------------------------------

locals {
  # Single addresses rather than whole networks, so a device can't even route
  # to anything that isn't in var.destinations.
  routed_cidrs = toset(flatten([
    for d in values(var.destinations) : [for ip in d.ips : "${ip}/32"]
  ]))

  allowed_identity = "identity.email in {${join(" ", formatlist("\"%s\"", var.allowed_emails))}}"
}

# ---------------------------------------------------------------------------
# Tunnel and routes
# ---------------------------------------------------------------------------

# The connectors run on the DNS Pis (ansible/roles/home_access), so this keeps
# working when the cluster is down. It has no public hostnames.
resource "cloudflare_zero_trust_tunnel_cloudflared" "home_access" {
  account_id = var.cloudflare_account_id
  name       = "home-access"
  config_src = "cloudflare"
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "home_access" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.home_access.id
}

resource "cloudflare_zero_trust_tunnel_cloudflared_route" "home" {
  for_each = local.routed_cidrs

  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.home_access.id
  network    = each.value
  comment    = "Home access (managed by Terraform, homelab-automation)"

  # A route is usable as soon as a device is enrolled, so the block rule has
  # to exist first.
  depends_on = [cloudflare_zero_trust_gateway_policy.block_private]
}

# ---------------------------------------------------------------------------
# Who can enroll a device
# ---------------------------------------------------------------------------

resource "cloudflare_zero_trust_access_policy" "enroll" {
  account_id = var.cloudflare_account_id
  name       = "Enroll devices: owner only"
  decision   = "allow"
  include = [
    for e in var.allowed_emails : {
      email = {
        email = e
      }
    }
  ]
}

# An account has one enrollment app. There was none before this, so nobody
# could enroll.
resource "cloudflare_zero_trust_access_application" "enrollment" {
  account_id = var.cloudflare_account_id
  name       = "Warp Login App" # Cloudflare sets this name itself
  type       = "warp"

  session_duration          = "24h"
  allowed_idps              = var.identity_provider_ids
  auto_redirect_to_identity = length(var.identity_provider_ids) == 1

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.enroll.id
      precedence = 1
    },
  ]
}

# ---------------------------------------------------------------------------
# What an enrolled device can reach
#
# Gateway network rules only see traffic from enrolled devices. Public
# hostnames (the Access apps, the MCP portals, the Workers) don't pass through
# them.
# ---------------------------------------------------------------------------

# Account-wide. Private routes don't work without the TCP proxy, and DNS to
# ns1 needs the UDP one. The other three match what was set before.
resource "cloudflare_zero_trust_device_settings" "account" {
  account_id                            = var.cloudflare_account_id
  gateway_proxy_enabled                 = true
  gateway_udp_proxy_enabled             = true
  use_zt_virtual_ip                     = true
  root_certificate_installation_enabled = false
  disable_for_time                      = 0

  # Traffic starts flowing when this turns on.
  depends_on = [cloudflare_zero_trust_gateway_policy.block_private]
}

resource "cloudflare_zero_trust_gateway_policy" "allow" {
  for_each = var.destinations

  account_id  = var.cloudflare_account_id
  name        = "Home access: ${each.key}"
  description = "Managed by Terraform, homelab-automation remote-access"
  precedence  = each.value.precedence
  enabled     = true
  action      = "allow"
  filters     = ["l4"]
  traffic     = "net.dst.ip in {${join(" ", each.value.ips)}} and net.dst.port in {${join(" ", each.value.ports)}}"
  identity    = local.allowed_identity
}

# Everything private that no rule above allows, for every device and user.
# Includes the range Cloudflare gives enrolled devices, so they can't reach
# each other either.
resource "cloudflare_zero_trust_gateway_policy" "block_private" {
  account_id  = var.cloudflare_account_id
  name        = "Home access: block all other private addresses"
  description = "Managed by Terraform, homelab-automation remote-access"
  precedence  = 9000
  enabled     = true
  action      = "block"
  filters     = ["l4"]
  traffic     = "net.dst.ip in {10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.96.0.0/12}"
}
