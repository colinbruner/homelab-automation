# ---------------------------------------------------------------------------
# Home Assistant inside the house (ha-internal.bruner.family)
#
# Caddy on the DNS Pis serves this name with a Let's Encrypt certificate and
# passes it on to Home Assistant (ansible/roles/caddy_lb). Nothing here opens
# a way in: the address is private, and the traffic never goes through the
# tunnel above. Runbook: docs/home-assistant-internal.md.
# ---------------------------------------------------------------------------

resource "cloudflare_dns_record" "internal" {
  zone_id = var.cloudflare_zone_id
  name    = var.internal_hostname
  type    = "A"
  content = var.internal_proxy_ip
  proxied = false
  ttl     = 1
  comment = "Home Assistant through Caddy at home (managed by Terraform, homelab-automation)"
}

# Caddy proves it controls the name with a TXT record. Its Cloudflare token
# can only edit colinbruner.com, so this sends the check there, and the Pis
# never need edit rights on this zone. Must match acme_challenge_domain in the
# caddy_lb role. The target exists only while a certificate is being issued.
resource "cloudflare_dns_record" "internal_acme_challenge" {
  zone_id = var.cloudflare_zone_id
  name    = "_acme-challenge.${var.internal_hostname}"
  type    = "CNAME"
  content = var.internal_acme_challenge_target
  proxied = false
  ttl     = 1
  comment = "Certificate check for ${var.internal_hostname} (managed by Terraform, homelab-automation)"
}
