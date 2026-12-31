# ---------------------------------------------------------------------------
# How the client behaves
#
# One profile, at home and away: only the addresses in var.destinations and the
# sign-in pages go to Cloudflare. A second one, for the home Wi-Fi, is kept but turned off.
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
  description = "Turned off. On the home Wi-Fi: no traffic or DNS goes to Cloudflare"
  precedence  = 100

  # Off because the iOS client (1.12.7) didn't bring its tunnel back after
  # leaving this profile: it showed "connected" but carried nothing until the
  # switch was turned off and on. See docs/home-access.md before turning it on.
  enabled = false
  match   = "network == \"${cloudflare_zero_trust_device_managed_networks.home.name}\""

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
  name        = "Home access"
  description = "Only home addresses go to Cloudflare; everything else goes out directly"
  precedence  = 200
  enabled     = true
  match       = local.allowed_identity

  service_mode_v2 = {
    mode = "warp"
  }
  tunnel_protocol = "masque"

  include = concat(
    [
      for cidr in sort(tolist(local.routed_cidrs)) : {
        address     = cidr
        description = "Home access"
        host        = null
      }
    ],
    # In Include mode the sign-in pages have to be listed too, or "Reauthenticate
    # session" in the app fails with "please enable WARP".
    [
      for ip in var.team_domain_ips : {
        address     = "${ip}/32"
        description = "Cloudflare Access sign-in"
        host        = null
      }
    ],
    [
      {
        address     = null
        description = "Pocket ID sign-in"
        host        = var.identity_provider_host
      }
    ],
  )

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
