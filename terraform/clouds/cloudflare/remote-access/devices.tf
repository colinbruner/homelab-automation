# ---------------------------------------------------------------------------
# How the client behaves
#
# Two profiles. The first match wins:
#   1. on the home Wi-Fi: the client stays signed in but carries nothing
#   2. anywhere else: only the addresses in var.destinations go to Cloudflare
#
# The account's default profile isn't managed here and reaches nothing at home.
# ---------------------------------------------------------------------------

# The client knows it's home when it can open a TLS connection to this address
# and the certificate has this fingerprint. UniFi lets only the Default network
# (BrunerHome) reach it.
resource "cloudflare_zero_trust_device_managed_networks" "home" {
  account_id = var.cloudflare_account_id
  name       = "home"
  type       = "tls"
  config = {
    tls_sockaddr = "${var.beacon_ip}:${var.beacon_port}"
    sha256       = lower(var.beacon_sha256)
  }

  lifecycle {
    precondition {
      condition     = !contains(local.routed_cidrs, "${var.beacon_ip}/32")
      error_message = "beacon_ip can't be a destination: the client always keeps the beacon's address out of the tunnel."
    }
  }
}

resource "cloudflare_zero_trust_device_custom_profile" "at_home" {
  account_id  = var.cloudflare_account_id
  name        = "At home"
  description = "On the home Wi-Fi: no traffic or DNS goes to Cloudflare"
  precedence  = 100
  enabled     = true
  match       = "network == \"${cloudflare_zero_trust_device_managed_networks.home.name}\""

  # Shown as "Posture only" in the dashboard. DNS stays with the home resolver.
  service_mode_v2 = {
    mode = "posture_only"
  }

  allow_mode_switch = false
  switch_locked     = false
  auto_connect      = var.reconnect_after_seconds
}

resource "cloudflare_zero_trust_device_custom_profile" "away" {
  account_id  = var.cloudflare_account_id
  name        = "Away from home"
  description = "Only home addresses go to Cloudflare; everything else goes out directly"
  precedence  = 200
  enabled     = true
  match       = local.allowed_identity

  service_mode_v2 = {
    mode = "warp"
  }
  tunnel_protocol = "masque"

  include = [
    for cidr in sort(tolist(local.routed_cidrs)) : {
      address     = cidr
      description = "Home access"
    }
  ]

  allow_mode_switch = false
  switch_locked     = false
  auto_connect      = var.reconnect_after_seconds
}

# This replaces the profile's whole list, so Cloudflare's default suffixes are
# repeated. They have no server of their own: the client uses the network's.
resource "cloudflare_zero_trust_device_custom_profile_local_domain_fallback" "away" {
  account_id = var.cloudflare_account_id
  policy_id  = cloudflare_zero_trust_device_custom_profile.away.id

  domains = concat(
    [
      for suffix in var.home_dns_suffixes : {
        suffix      = suffix
        description = "Home resolver (ns1)"
        dns_server  = [var.home_dns_server]
      }
    ],
    [
      for suffix in [
        "corp", "domain", "home", "home.arpa", "host", "internal", "intranet",
        "invalid", "lan", "local", "localdomain", "localhost", "private", "test",
        ] : {
        suffix      = suffix
        description = null
        dns_server  = null
      }
    ],
  )
}
