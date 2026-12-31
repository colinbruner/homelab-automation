# Cloudflare API tokens

Creates the scoped, account-owned API tokens that other workspaces use.

**Applied locally, never by CI.** Creating tokens needs a credential with
`Account API Tokens Write`, which can mint a token with any access. CI finds
workspaces by looking for `backend.tf`, so the backend block here is in
`versions.tf` instead. Don't move it.

Token values are also stored in this workspace's state in the private
`bruner-infra` bucket.

## Apply

1. In the Cloudflare dashboard, under Manage Account > Account API Tokens,
   create a bootstrap token with only `Account API Tokens: Edit` and a short
   expiry.
2. Put `cloudflare_account_id` and `cloudflare_zone_id` in `terraform.tfvars`
   (gitignored).
3. Run:

   ```bash
   gcloud auth application-default login # if not already signed in
   read -rs TF_VAR_cloudflare_api_token && export TF_VAR_cloudflare_api_token
   terraform init && terraform apply
   terraform output -raw home_assistant_ci_token | pbcopy # save in 1Password
   terraform output -raw remote_access_ci_token | pbcopy  # save in 1Password
   unset TF_VAR_cloudflare_api_token
   ```

4. Delete the bootstrap token.
