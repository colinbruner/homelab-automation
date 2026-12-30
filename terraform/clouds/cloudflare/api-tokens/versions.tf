terraform {
  required_version = ">= 1.5"

  # Deliberately not in a backend.tf: CI treats every directory holding one as
  # a workspace to plan and apply. This one needs a credential that can create
  # API tokens, which must not be stored in GitHub, so it is applied locally.
  backend "gcs" {
    bucket = "bruner-infra"
    prefix = "clouds/cloudflare/api-tokens/"
  }

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.30"
    }
  }
}
