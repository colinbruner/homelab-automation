output "terraform_ci_token_id" {
  description = "ID of the account-owned CI token (not secret) — use it to find the token in the dashboard or audit log"
  value       = cloudflare_account_token.terraform_ci.id
}

output "terraform_ci_token" {
  description = "Token value for the CLOUDFLARE_API_TOKEN GitHub Actions secret. Pipe it straight into `gh secret set`; never print it."
  value       = cloudflare_account_token.terraform_ci.value
  sensitive   = true
}
