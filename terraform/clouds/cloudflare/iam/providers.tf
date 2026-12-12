# Bootstrap credential: a short-lived token with "Account API Tokens Write".
# It is used only from a workstation and never stored in GitHub (see README).
provider "cloudflare" {
  api_token = var.cloudflare_api_token
}
