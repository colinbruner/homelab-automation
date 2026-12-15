terraform {
  required_version = ">= 1.5"

  required_providers {
    cloudflare = {
      source = "cloudflare/cloudflare"
      # 5.30 is the first version this workspace was tested with that has the
      # MCP portal resources. The zero-trust workspace is still on v4, which
      # lacks them, so the portal lives in its own workspace.
      version = "~> 5.30"
    }
  }
}
