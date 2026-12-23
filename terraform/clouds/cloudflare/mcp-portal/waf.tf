# ---------------------------------------------------------------------------
# Zone custom WAF rules for bruner.family
#
# A zone has one entry point ruleset per phase, so every custom WAF rule for
# the zone lives here. It was created by Bruner-Family/icloud-mail-mcp and is
# imported below; that repo now forgets it with a `removed` block.
#
# Claude reaches the portals from Anthropic's egress range; the portals then
# call each backend from Cloudflare's own addresses. So the rule guards the
# portal hostnames only, never a backend hostname. Access identity stays the
# real control: the range is shared by every Anthropic customer.
# ---------------------------------------------------------------------------

import {
  to = cloudflare_ruleset.zone_custom
  id = "zones/${var.cloudflare_zone_id}/${var.zone_custom_ruleset_id}"
}

resource "cloudflare_ruleset" "zone_custom" {
  zone_id     = var.cloudflare_zone_id
  name        = "zone custom rules"
  description = "Custom WAF rules (managed by Terraform, homelab-automation)"
  kind        = "zone"
  phase       = "http_request_firewall_custom"

  rules = [
    {
      # Ref kept from icloud-mail-mcp so the rule keeps its identity.
      ref         = "mail_mcp_anthropic_only"
      description = "MCP portals: /mcp only from Anthropic egress"
      action      = "block"
      enabled     = true
      expression  = "(http.host in {${join(" ", [for h in [var.portal_hostname, var.home_portal_hostname] : "\"${h}\""])}} and starts_with(http.request.uri.path, \"/mcp\") and not ip.src in {${join(" ", var.anthropic_egress_cidrs)}})"
    },
  ]
}
