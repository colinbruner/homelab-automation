# Remote access to home from an iPhone

An iPhone with the Cloudflare One Agent app reaches chosen addresses at home
from anywhere.

```
iPhone ── Cloudflare (Gateway rules) ── "home-access" tunnel ── cloudflared on ns1 and ns2 ── home
```

The tunnel dials out from the Pis. There is no open port, and no DNS record
shows the home IP. UniFi Teleport stays as the backup, and the UniFi WireGuard
server is unchanged.

| Piece | Where |
| --- | --- |
| Tunnel, routes, enrollment, Gateway rules, device profiles | `terraform/clouds/cloudflare/remote-access` (CI) |
| CI token for that workspace | `terraform/clouds/cloudflare/api-tokens` (applied locally) |
| cloudflared on both Pis, home beacon on ns2 | `ansible/roles/home_access`, `ansible/playbooks/home-access.yml` |

## Design

**The connectors run on the DNS Pis, on a tunnel of their own.** The `homelab`
tunnel runs as pods in the cluster, so remote access would go down exactly when
it's needed to fix the cluster. The `home-assistant` tunnel runs inside one VM
on Proxmox. The Pis are outside both, there are two of them, and UniFi already
lets them reach nearly everything on the list.

**One list decides what is reachable.** `destinations` in the workspace's
`variables.tf` creates the tunnel's routes, the client's include list and the
Gateway allow rules. Routes are single addresses, not networks. A last rule
blocks every other private address. IoT, Kids, Work and Guest aren't on the
list.

**Only the owner can enroll a device**, by signing in with Pocket ID as one of
`allowed_emails`. The allow rules check the same emails again.

**The block rule doesn't touch anything else.** Gateway network rules only see
traffic from enrolled devices. The Access apps, the MCP portals and the quant
Workers use public hostnames or Cloudflare's own network. When this was written
the account had no enrolled devices, no private routes and no Workers VPC
services, and both MCP portals had Gateway routing off.

**Only home addresses and the sign-in pages go through Cloudflare.** Other
traffic goes out directly. DNS lookups do go to Cloudflare's resolver, where the
existing "Security Blocks" rule applies and the lookups show in the Gateway
log. `bruner.home` and `bruner.lab` go to ns1. The `*-internal.colinbruner.com`
names are in public DNS and work as they are.

The sign-in pages are on the list because Cloudflare requires them there for
"Reauthenticate session" in the app. Reaching home doesn't depend on it: no rule
sets a session limit.

**The same profile applies at home.** The first version had a second profile,
"At home", that turned the tunnel off on the home Wi-Fi. When the phone left
home, the iOS client (1.12.7) switched back to the first profile but didn't
restart its tunnel. It showed "connected" and carried nothing until the switch
was turned off and on. Cloudflare documents that mobile clients only apply
split tunnel rules when the tunnel starts, so a different "At home" profile
could fail in the same way.

The "At home" profile is turned off, not deleted. To try it again with a newer
client, set `enabled = true` on it in `devices.tf`, then join and leave the home
Wi-Fi and repeat the tests below. The client recognizes home by a TLS endpoint
on ns2, the beacon, that only the Default network can reach.

### Limits

- **ns2 (192.168.1.4) can't be reached through this**, because the client always
  keeps the beacon's address out of the tunnel. Go through ns1, or use Teleport.
- **On another Wi-Fi that also uses 192.168.1.x**, iOS sends those addresses to
  that Wi-Fi, so ns1, the UniFi console and the `bruner.*` names don't work
  there. The Lab addresses and Home Assistant do. Cellular is not affected.
- **iOS runs one VPN at a time.** Turn Cloudflare One off before using Teleport.
  It turns itself back on after `reconnect_after_seconds` (one hour).
- **At home, DNS lookups and traffic to the Lab addresses and Home Assistant
  still go through Cloudflare.** If the internet is down at home, turn the switch
  off to reach them directly.

## Set up

### 1. Before merging

1. Create the CI token. Follow `terraform/clouds/cloudflare/api-tokens/README.md`
   and save `remote_access_ci_token` in 1Password. It has two account
   permissions: Zero Trust Write and Cloudflare Tunnel Write.
2. Make the beacon's certificate, in an empty directory outside the repo:

   ```bash
   openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
     -keyout beacon.key -out beacon.crt \
     -subj "/CN=home-beacon" -addext "subjectAltName=IP:192.168.1.4"
   # beacon_sha256 for the next step
   openssl x509 -in beacon.crt -noout -fingerprint -sha256 | cut -d= -f2 | tr -d :
   ```

3. Create the 1Password item `cloudflared-home-access` in the `semaphore`
   vault with two fields, then delete the local files:

   ```bash
   base64 < beacon.crt | tr -d '\n' | pbcopy # field: beacon-cert
   base64 < beacon.key | tr -d '\n' | pbcopy # field: beacon-key
   ```

4. Write `terraform/clouds/cloudflare/remote-access/terraform.tfvars`
   (gitignored) and copy it to the repository secret. The account ID, the
   Pocket ID IdP and the email are the ones in the `home-assistant` workspace.

   ```hcl
   cloudflare_api_token  = "..." # step 1
   cloudflare_account_id = "..."
   identity_provider_ids = ["..."]
   allowed_emails        = ["..."]
   beacon_sha256         = "..." # step 2
   ```

   ```bash
   gh secret set TFVARS_CLOUDS_CLOUDFLARE_REMOTE_ACCESS \
     < terraform/clouds/cloudflare/remote-access/terraform.tfvars
   ```

5. Re-run the pull request's failed plan job and read the plan.

### 2. Merge and start the connectors

1. Merge, then approve the apply (`docs/terraform-gha-setup.md`, "Approving an
   apply"). Until the connectors run, the routes lead nowhere.
2. Copy the tunnel's token into the field `token` of the 1Password item:

   ```bash
   cd terraform/clouds/cloudflare/remote-access
   terraform init && terraform output -raw tunnel_token | pbcopy
   ```

3. Run the playbooks, from `ansible/` or as Semaphore templates. The first one
   adds the line to Caddy's config that loads the beacon.

   ```bash
   ansible-playbook playbooks/dns-lb.yml --tags lb
   ansible-playbook playbooks/home-access.yml
   ```

4. From a computer on BrunerHome, check that the beacon shows the fingerprint
   in `beacon_sha256`:

   ```bash
   openssl s_client -connect 192.168.1.4:3333 </dev/null 2>/dev/null \
     | openssl x509 -noout -fingerprint -sha256 | cut -d= -f2 | tr -d :
   ```

### 3. UniFi (only for Proxmox)

Connections from the phone reach the Lab network from the Pis' addresses. The
Pis can already reach the UNAS, TrueNAS, the Lab web apps and Home Assistant.
Direct Proxmox access needs one more policy. Without it, use
`pve.colinbruner.com`.

| Field | Value |
| --- | --- |
| Name | Allow DNS Pis to Proxmox |
| Source | Internal zone, 192.168.1.3 and 192.168.1.4 |
| Destination | Lab zone, 192.168.10.11, .12 and .13, TCP 22 and 8006 |

### 4. Enroll the iPhone

1. Install **Cloudflare One Agent** from the App Store (not 1.1.1.1 or WARP).
2. Open it, tap **Next**, and read and accept the privacy policy.
3. Enter the team name: the part before `.cloudflareaccess.com`.
4. Sign in with Pocket ID.
5. Tap **Install VPN Profile**, then allow it.
6. Turn the switch to **Connected** if it isn't already.

### 5. Test

1. Wi-Fi off: open `https://argocd-internal.colinbruner.com` and
   `http://192.168.30.10`. The pages opening is the test. To sign in to Home
   Assistant, use `https://ha.bruner.family`: Pocket ID refuses to return to a
   plain `http://` address.
2. Wi-Fi off: open `http://192.168.250.91` (the printer). It must not load.
3. Join BrunerHome: the first two addresses should still open.
4. Turn Wi-Fi off again, without touching the app's switch: they should still
   open.

Gateway's network log shows which rule allowed or blocked each connection.

Semaphore applies `home-access.yml` every day (`docs/semaphore.md`,
"Schedules"). Once this has worked for a while, it can be imported in `site.yml`
instead.

## Change what is reachable

Add an entry to `destinations`. Check that UniFi lets the Pis reach the address.

## Turn it off

- **One phone:** turn off the switch, or remove the device in Zero Trust.
- **Everything, at once:** `sudo systemctl disable --now cloudflared-home-access`
  on both Pis.
- **For good:** revert the pull request and approve the apply, then stop the
  service as above. The Gateway proxy goes back to off, as it was.
