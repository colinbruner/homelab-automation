# MCP portals

Two MCP server portals, each with its own Access application and DNS record:

- `mcp.bruner.family` (`main.tf`): personal data, such as mail. Servers here
  read untrusted content and cannot act on the house.
- `home-mcp.bruner.family` (`home-mcp.tf`): house control, such as UniFi.
  Claude connects to it as a separate custom connector.

`waf.tf` holds the zone's custom WAF ruleset, which lets only Anthropic's
egress range reach `/mcp` on both portal hostnames. Design and spike results:
`Bruner-Family/icloud-mail-mcp` `docs/portal-design.md`.

This workspace is on Cloudflare provider v5. `zero-trust` is still on v4,
which has no MCP portal resources.

## What lives where

| Piece | Where |
| --- | --- |
| Portal, its `mcp_portal` Access app, its CNAME | here |
| Which servers each portal exposes, and which of their tools | here, `local.servers` in `main.tf` and `local.home_servers` in `home-mcp.tf` |
| The bruner.family zone's custom WAF rules | here, `waf.tf` |
| Each server's registration, its `mcp` Access app, backend tunnel and hostname | the server's own repo |

## Variables

CI reads them from the `TFVARS_CLOUDS_CLOUDFLARE_MCP_PORTAL` repository
secret (see `docs/terraform-gha-setup.md`):

```hcl
cloudflare_api_token  = "..." # Account: Access: Apps and Policies Edit, MCP Portals Write. Zone bruner.family: DNS Edit, Zone WAF Edit.
cloudflare_account_id = "..."
cloudflare_zone_id    = "..." # bruner.family
identity_provider_ids = ["..."] # the Pocket ID IdP the MCP backends use
allowed_emails        = ["..."]
```

```sh
gh secret set TFVARS_CLOUDS_CLOUDFLARE_MCP_PORTAL < terraform/clouds/cloudflare/mcp-portal/terraform.tfvars
```

## Adding a server

1. Register the server in its own repo: `cloudflare_zero_trust_access_ai_controls_mcp_server`
   with `auth_type = "oauth"`, a type `mcp` Access app, and the
   `servers_callback_url` output in the backend Access app's allowed redirect URIs.
2. Authorize it once in the dashboard (Zero Trust > Access controls > AI controls
   > MCP Portals > MCP servers). Until then it has no tool list.
3. Add it to `local.servers` (personal data) or `local.home_servers` (house
   control) with the tools to enable, and merge. A server behind the home
   portal lists `https://home-mcp.bruner.family/servers-callback` in its
   backend Access app's redirect URIs.

## Connecting Claude

In claude.ai, **Customize > Connectors > Add custom connector**, enter
`https://mcp.bruner.family/mcp`, and sign in with Pocket ID. Add
`https://home-mcp.bruner.family/mcp` the same way, as a second connector.
