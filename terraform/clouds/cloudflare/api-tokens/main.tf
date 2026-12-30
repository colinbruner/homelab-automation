locals {
  # Permission group IDs are global Cloudflare constants, not secrets. List them
  # with GET /accounts/{account_id}/tokens/permission_groups.
  permission_groups = {
    dns_write         = "4755a26eedb94da69e1066d98aa820be" # DNS Write (zone)
    mcp_portals_write = "db3d398df73946acb755c05b69edfc30" # MCP Portals Write (account)
    tunnel_write      = "c07321b023e944ff818fec44d8203567" # Cloudflare Tunnel Write (account)
    access_apps_write = "1e13c5124ca64b72b1969a67e8829049" # Access: Apps and Policies Write (account)
  }
}

# Used by the clouds/cloudflare/home-assistant workspace. Same access as the
# "unifi-mcp CI" token, which was created outside Terraform.
resource "cloudflare_account_token" "home_assistant_ci" {
  account_id = var.cloudflare_account_id
  name       = "home-assistant CI"

  policies = [
    {
      effect = "allow"
      resources = jsonencode({
        "com.cloudflare.api.account.zone.${var.cloudflare_zone_id}" = "*"
      })
      permission_groups = [
        { id = local.permission_groups.dns_write },
      ]
    },
    {
      effect = "allow"
      resources = jsonencode({
        "com.cloudflare.api.account.${var.cloudflare_account_id}" = "*"
      })
      permission_groups = [
        { id = local.permission_groups.mcp_portals_write },
        { id = local.permission_groups.tunnel_write },
        { id = local.permission_groups.access_apps_write },
      ]
    },
  ]
}
