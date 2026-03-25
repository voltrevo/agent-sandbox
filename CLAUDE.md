# agent-sandbox

Sandboxed Claude Code environment. Two Docker containers — an agent (Ubuntu +
Claude Code + dev tools) and a gateway (Squid forward proxy) — on an internal
network. The agent can only reach the internet through the proxy's domain
allowlist. No other services.

## Quick start

```sh
cp .env.example .env              # optional: configure SSH_AUTHORIZED_KEYS
./channel.sh default up           # builds images on first run
./channel.sh default exec         # shell into agent as claude user
./channel.sh default down         # tear down
```

## Architecture

```
Host                              Docker (internal network, 172.28.0.0/24)
────                              ──────────────────────────────────────────
local/channels/<ch>/
  inbox/      ──(bind, ro)──▶     /inbox              agent can read, not write
  agent-home/ ──(bind, rw)──▶     /home/claude         agent's full home dir

                ┌─────────┐  internal   ┌─────────┐  egress   ┌──────────┐
                │  agent  │────────────▶│ gateway │──────────▶│ internet │
                └─────────┘             │ (squid) │           │(filtered)│
                                        └─────────┘           └──────────┘
```

- **sandbox-net**: `internal: true` — containers on this network have no direct
  internet route. All egress goes through squid.
- **gateway-egress**: normal bridge — only the gateway is attached, giving it
  (and only it) internet access.

## Channels

Each channel is an isolated agent instance with its own mounts. Channels share
a single gateway per compose project.

```sh
./channel.sh <name> up      # create dirs + start containers
./channel.sh <name> exec    # interactive shell (claude user)
./channel.sh <name> down    # stop and remove containers
./channel.sh <name> logs    # tail agent logs
```

Runtime state lives under `local/channels/<name>/`:
- `inbox/` — drop files here from the host; the agent sees them at `/inbox`
  (read-only mount, agent cannot modify)
- `agent-home/` — the agent's `/home/claude`; persists across restarts; host
  can read everything the agent writes

Multiple channels can run simultaneously (each gets a separate compose project
via `-p sandbox-<name>`).

## Proxy allowlist

Edit `allowed_domains.txt` to add or remove allowed destinations. The file is
bind-mounted into the gateway container. After editing, reload squid:

```sh
docker exec sandbox-gateway squid -k reconfigure
```

Current allowlist covers: Anthropic/Claude API, GitHub, npm, PyPI, apt repos,
NodeSource, GitHub CLI.

## Agent image contents

Ubuntu 24.04 with: Node.js 22, Claude Code, Python 3, build-essential, git, gh,
ripgrep, fd, bat, jq, curl, tmux, htop. Non-root `claude` user with passwordless
sudo. SSH server (key-only, configured via `SSH_AUTHORIZED_KEYS` env var).

No Deno, Go, or Rust — install as needed.

## Environment variables

Set in `.env` (loaded by compose automatically):

| Variable               | Required | Purpose                          |
| ---------------------- | -------- | -------------------------------- |
| `SSH_AUTHORIZED_KEYS`  | no       | Public key(s) for SSH into agent |

Authentication for Claude Code is handled interactively inside the container
(not via environment variables).

## Key files

| File                   | Purpose                                           |
| ---------------------- | ------------------------------------------------- |
| `docker-compose.yml`   | Two services (gateway, agent), two networks        |
| `Dockerfile.agent`     | Ubuntu + Node + Claude Code + dev tools            |
| `Dockerfile.gateway`   | Ubuntu + Squid                                     |
| `squid.conf`           | Proxy config: port ACLs, domain allowlist, no cache|
| `allowed_domains.txt`  | Editable domain allowlist (bind-mounted into gateway)|
| `entrypoint-agent.sh`  | Proxy env, SSH setup, volume ownership             |
| `entrypoint-gateway.sh`| Squid init, log tailing, signal handling           |
| `channel.sh`           | CLI wrapper: up/down/exec/logs per channel         |
| `local/`               | Git-ignored; all runtime channel state lives here  |