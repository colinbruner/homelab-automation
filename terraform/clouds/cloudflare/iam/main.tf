# ---------------------------------------------------------------------------
# Account-owned API token for GitHub Actions Terraform CI
#
# CI previously ran with a user API token, so every change was attributed to
# a human user and a leaked CI secret carried that user's full reach. This
# token is owned by the account instead and is scoped to exactly what the
# CI-managed workspaces touch:
#
#   clouds/cloudflare/zero-trust      Tunnel, Access apps/policies/IdP, DNS
#   clouds/cloudflare/zone/...        DNS records (colinbruner.com)
#   clouds/gcp/auth.colinbruner.com   Tunnel, DNS record (colinbruner.com)
#
# When a workspace starts managing a new resource type, add the matching
# permission group below and apply this workspace locally.
#
# This workspace is local-only (.ci-skip): the credential that can mint
# tokens must never live in GitHub.
# ---------------------------------------------------------------------------

data "cloudflare_account_api_token_permission_groups_list" "all" {
  account_id = var.cloudflare_account_id
}

locals {
  account_scope = "com.cloudflare.api.account"
  zone_scope    = "com.cloudflare.api.account.zone"

  # Some permission group names exist at both account and zone scope (e.g.
  # "Access: Apps and Policies Write"), so build one name -> id map per scope.
  account_permission_ids = {
    for g in data.cloudflare_account_api_token_permission_groups_list.all.result :
    g.name => g.id if contains(g.scopes, local.account_scope)
  }
  zone_permission_ids = {
    for g in data.cloudflare_account_api_token_permission_groups_list.all.result :
    g.name => g.id if contains(g.scopes, local.zone_scope)
  }

  ci_account_permissions = [
    "Cloudflare Tunnel Write",                                     # tunnels + tunnel configs
    "Access: Apps and Policies Write",                             # Access applications + policies
    "Access: Organizations, Identity Providers, and Groups Write", # Pocket ID identity provider
  ]

  ci_zone_permissions = [
    "DNS Write", # tunnel CNAMEs + internal A records
    "Zone Read", # zone lookups by the v4 cloudflare_record resource
  ]
}

resource "cloudflare_account_token" "terraform_ci" {
  account_id = var.cloudflare_account_id
  name       = var.ci_token_name

  policies = [
    {
      effect            = "allow"
      permission_groups = [for name in local.ci_account_permissions : { id = local.account_permission_ids[name] }]
      resources         = jsonencode({ "${local.account_scope}.${var.cloudflare_account_id}" = "*" })
    },
    {
      effect            = "allow"
      permission_groups = [for name in local.ci_zone_permissions : { id = local.zone_permission_ids[name] }]
      resources         = jsonencode({ "${local.zone_scope}.${var.cloudflare_zone_id}" = "*" })
    },
  ]

  lifecycle {
    precondition {
      condition = alltrue(concat(
        [for name in local.ci_account_permissions : contains(keys(local.account_permission_ids), name)],
        [for name in local.ci_zone_permissions : contains(keys(local.zone_permission_ids), name)],
      ))
      error_message = "A permission group named in ci_account_permissions or ci_zone_permissions was not found at its scope. Check the names against GET /accounts/{id}/tokens/permission_groups."
    }
  }
}
