output "home_assistant_ci_token" {
  description = "Token value for the home-assistant workspace; save it in 1Password"
  value       = cloudflare_account_token.home_assistant_ci.value
  sensitive   = true
}
