terraform {
  backend "gcs" {
    bucket = "bruner-infra"
    prefix = "clouds/cloudflare/mcp-portal/"
  }
}
