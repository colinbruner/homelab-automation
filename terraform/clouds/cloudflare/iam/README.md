# cloudflare / iam

Mints the **account-owned** Cloudflare API token that GitHub Actions uses for
every Cloudflare workspace, scoped to what those workspaces manage:

| Scope | Permission groups |
|-------|-------------------|
| Account | Cloudflare Tunnel Write, Access: Apps and Policies Write, Access: Organizations, Identity Providers, and Groups Write |
| Zone `colinbruner.com` only | DNS Write, Zone Read |

Being account-owned, the token survives changes to any one user, shows up in
the audit log as its own actor (not a person), and cannot reach other zones,
Workers, R2, billing or token management.

**Local-only.** The `.ci-skip` file keeps CI from planning or applying this
workspace, because doing so would need a token-creating credential stored in
GitHub. Apply it from a workstation.

## Bootstrap / rotate

1. In the dashboard, create a short-lived **bootstrap** token
   (Manage Account → Account API Tokens → Create, or My Profile → API Tokens)
   with only **Account API Tokens Write** on this account. Give it a short
   expiry or delete it straight after step 3.

2. Create `terraform.tfvars` (gitignored):

   ```hcl
   cloudflare_account_id = "<account-id>"
   cloudflare_zone_id    = "<colinbruner.com zone id>"
   # cloudflare_api_token comes from the environment, see below
   ```

3. Apply and hand the value straight to GitHub without printing it:

   ```bash
   cd terraform/clouds/cloudflare/iam
   gcloud auth application-default login   # GCS state backend
   export TF_VAR_cloudflare_api_token='<bootstrap token>'   # or op read ...
   terraform init
   terraform apply

   terraform output -raw terraform_ci_token | gh secret set CLOUDFLARE_API_TOKEN
   # Optional: keep a copy in 1Password for local applies of other workspaces
   ```

4. Delete the bootstrap token.

To **rotate** the CI token, `terraform apply -replace=cloudflare_account_token.terraform_ci`
with a fresh bootstrap token, then repeat the `gh secret set` line.

## Adding permissions

When a CI workspace starts managing a new Cloudflare resource type, add its
permission group name to `ci_account_permissions` or `ci_zone_permissions` in
`main.tf` and apply locally. Names are looked up per scope because some exist
at both account and zone scope. List them with
`GET /accounts/{account_id}/tokens/permission_groups`.

State is stored in GCS (`bruner-infra`, prefix `clouds/cloudflare/iam/`). It
holds the token value, like the tunnel tokens in other workspaces' state.
