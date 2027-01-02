# Local models on the Mac mini (trial)

Runs the two AI models behind the Paperless trial (`k8s/apps/paperless` in
homelab-k8s) on the Mac mini: one answers questions, one builds the search index.
Nothing is sent to an outside AI service.

```mermaid
flowchart LR
  paperless["Paperless<br/>(cluster workers)"] -->|"TLS + key, TCP 11443"| caddy["Caddy<br/>on the mini"]
  caddy -->|"this Mac only"| ollama["Ollama<br/>127.0.0.1:11434"]
```

| Safeguard | How |
|---|---|
| Ollama isn't on the network | It listens on `127.0.0.1` only, with its cloud features off |
| Only Paperless can call it | Caddy checks the sender's address, a key and the path, and answers 403 otherwise |
| Callers can't manage models | Only `/v1/chat/completions` and `/v1/embeddings` pass |
| A break-in stays small | Both services run as a standard account; programs and settings belong to root |
| The downloads are the real ones | Versions and checksums are pinned in `install.sh` |

Requests are not logged by Caddy, and Ollama doesn't log their text.

## Before you start

1. Give the mini a fixed address in Technitium (DHCP is served there). The mini is
   wired at `192.168.1.27` today.
2. Create a standard account on the mini for the services, for example `localmodels`
   (System Settings > Users & Groups). Don't use your own.
3. Create the 1Password item `paperless` in the `lab` vault. The homelab-k8s README for
   `k8s/apps/paperless` has the command.
4. Check the memory: the answering model takes about 16 GB and the index model 1.2 GB,
   next to everything else the mini runs.

## Install

On the mini, from this folder, signed in as an admin:

```bash
op read "op://lab/paperless/llm-api-key" | sudo ./install.sh \
  --user localmodels \
  --address 192.168.1.27 \
  --allow "192.168.10.31 192.168.10.32"
```

Those two addresses are the cluster's workers; pods reach the mini with the address of
the worker they run on. The command downloads about 17 GB of models. Then:

1. Put the public certificate in the 1Password item, so Paperless can check it:

   ```bash
   op item edit paperless --vault lab "llm-cert[text]=$(cat /opt/local-models/etc/cert.pem)"
   ```

2. Add one UniFi firewall rule, above the block: from `192.168.10.31` and `192.168.10.32`
   (Lab) to `192.168.1.27` (Internal), TCP `11443`, allow.

To try another model, run the install again with, for example,
`--models "muse-glimmer-1.5:30b"`, and change `PAPERLESS_AI_LLM_MODEL` in homelab-k8s.
Only one answering model fits in memory at a time.

To update, change the versions and checksums at the top of `install.sh` and run it again.
Models, certificate and settings stay. The certificate lasts 825 days.

## Check

`ollama ps` shows what is loaded and whether it uses the GPU:

```bash
OLLAMA_HOST=127.0.0.1:11434 /opt/local-models/ollama/ollama ps
```

Logs are in `/opt/local-models/log`. Nothing starts after a power cut until FileVault is
unlocked, if FileVault is on.

## Remove

Remove Paperless first (homelab-k8s), then:

1. On the mini: `sudo ./uninstall.sh`. It deletes the services, the key, the certificate
   and the models.
2. Delete the UniFi rule, the address reservation and the `localmodels` account.
3. Revert the change that added this folder and the `paperless-internal` DNS record.
