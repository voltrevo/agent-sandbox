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

Each channel is an isolated agent instance with its own gateway, mounts, and
egress policy. Each gets a separate compose project via `-p sandbox-<name>`.

```sh
./channel.sh <name> up                  # create dirs + start containers
./channel.sh <name> exec                # interactive shell (claude user)
./channel.sh <name> down                # stop and remove containers
./channel.sh <name> logs                # tail agent logs
./channel.sh <name> allow .example.com  # add domain to allowlist (live)
./channel.sh <name> deny .example.com   # remove domain from allowlist (live)
./channel.sh <name> domains             # list allowed domains
./channel.sh <name> refresh             # restart gateway after manual config edits
```

Runtime state lives under `local/channels/<name>/`:
- `inbox/` — drop files here from the host; the agent sees them at `/inbox`
  (read-only mount, agent cannot modify)
- `agent-home/` — the agent's `/home/claude`; persists across restarts; host
  can read everything the agent writes
- `squid.conf` — proxy config for this channel (seeded from top-level default)
- `allowed_domains.txt` — domain allowlist for this channel (seeded from
  top-level default)
- `agent-home/CLAUDE.md` — instructions for the agent (seeded from
  `agent-CLAUDE.md`)

Multiple channels can run simultaneously.

## Egress filtering

Each channel gets its own `squid.conf` and `allowed_domains.txt` under
`local/channels/<name>/`, seeded from the top-level defaults on first `up`.

For quick changes use `allow`/`deny` subcommands. For bulk edits, modify
`local/channels/<name>/allowed_domains.txt` directly and run `refresh`.
`allow` reloads squid in-place; `deny` and `refresh` restart the gateway
container to ensure existing HTTPS tunnels are dropped.

Default allowlist covers: Anthropic/Claude API + auth, npm registry, PyPI, and
apt repos (Ubuntu, Debian, NodeSource). GitHub is not allowed by default — add
per-channel with `allow` if a package dependency requires it.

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
| `squid.conf`           | Default proxy config (seeded into new channels)    |
| `allowed_domains.txt`  | Default domain allowlist (seeded into new channels) |
| `agent-CLAUDE.md`      | Default CLAUDE.md for agents (seeded into new channels) |
| `entrypoint-agent.sh`  | Proxy env, SSH setup, volume ownership             |
| `entrypoint-gateway.sh`| Squid init, log tailing, signal handling           |
| `channel.sh`           | CLI: up/down/exec/logs/allow/deny/domains/refresh  |
| `local/`               | Git-ignored; all runtime channel state lives here  |