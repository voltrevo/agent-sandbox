# agent-sandbox

Sandboxed environment for running [Claude Code](https://docs.anthropic.com/en/docs/claude-code) inside Docker with network-level egress filtering. The agent can only reach the internet through a Squid forward proxy with a domain allowlist — no direct internet access.

## Why

Giving an AI coding agent unrestricted network access is risky. This project isolates the agent in a container that can only reach domains you explicitly allow (package registries, the Claude API, etc). Everything else is blocked at the network level.

## Security caveat

This sandbox is designed to prevent **accidental** network access and keep the agent within expected boundaries during normal operation. It is not hardened against an agent that is actively trying to escape. I have tried asking the agent to see if it can escape and it could not, but that is not a good enough test. If you need a security boundary that withstands adversarial behavior, this is not sufficient on its own.

## Prerequisites

- Docker with Compose v2
- A Claude Code login (the agent authenticates interactively on first run)

## Quick start

```sh
./channel.sh default create   # build images (first run) + create & start containers
./channel.sh default exec     # shell into agent as claude user
./channel.sh default stop     # pause the channel (containers preserved)
./channel.sh default start    # resume a stopped channel
./channel.sh default delete   # remove containers (channel dir preserved)
```

Inside the agent, run `claude` to start Claude Code.

## Architecture

```
Host                              Docker (internal network)
────                              ────────────────────────────
local/channels/<ch>/
  inbox/      ──(bind, ro)──▶     /inbox
  agent-home/ ──(bind, rw)──▶     /home/claude

                ┌─────────┐  internal   ┌─────────┐  egress   ┌──────────┐
                │  agent  │────────────▶│ gateway │──────────▶│ internet │
                └─────────┘             │ (squid) │           │(filtered)│
                                        └─────────┘           └──────────┘
```

- **sandbox-net** (`internal: true`): no direct internet route. All traffic goes through the Squid proxy.
- **gateway-egress**: normal bridge network. Only the gateway container is attached, giving it (and only it) internet access.

## Channels

Each channel is an isolated agent instance with its own containers, mounts, and egress policy.

```sh
./channel.sh <name> create         # create channel + start containers (errors if it exists)
./channel.sh <name> start          # start an existing stopped channel
./channel.sh <name> stop           # stop running channel (container + writable layer preserved)
./channel.sh <name> delete         # remove containers; channel dir preserved for reuse
./channel.sh <name> delete --full  # also remove the channel dir
./channel.sh <name> exec           # interactive shell
./channel.sh <name> logs           # tail agent logs
./channel.sh <name> reload-gateway # restart gateway after editing squid.conf / allowed_domains.txt
```

Multiple channels can run simultaneously. Each gets its own compose project (`sandbox-<name>`).

`stop`/`start` preserve the container's writable layer — runtime changes (apt installs, edits under `/etc`, etc.) survive. `delete` removes the container, discarding that layer; only bind-mounted state under `local/channels/<name>/` persists. A subsequent `create` reuses the channel dir (so auth, workspaces, allowlist, etc. carry over) but creates a fresh container from the image. Use `delete --full` to wipe the channel dir as well.

### Channel state

Runtime state lives under `local/channels/<name>/` (git-ignored):

| Path | Description |
|------|-------------|
| `agent-home/` | Agent's `/home/claude` — persists across restarts |
| `inbox/` | Read-only mount at `/inbox` — drop files here from the host |
| `squid.conf` | Proxy config for this channel |
| `allowed_domains.txt` | Domain allowlist for this channel |
| `agent-home/CLAUDE.md` | Instructions for the agent |

All channel state is seeded from the top-level defaults on first `create`.

## Egress filtering

The default allowlist permits:

- Anthropic / Claude API + auth
- npm registry
- PyPI
- apt repos (Ubuntu, Debian, NodeSource)

GitHub is **not** allowed by default. To change the allowlist, edit `local/channels/<name>/allowed_domains.txt` directly (one domain per line; leading `.` means "and all subdomains"), then:

```sh
./channel.sh <name> reload-gateway
```

`reload-gateway` restarts the gateway container so new entries take effect and removed entries' existing HTTPS tunnels are dropped.

## Agent image

Ubuntu 24.04 with: Node.js 22, Claude Code, Python 3, build-essential, git, gh, ripgrep, fd, bat, jq, curl, tmux, htop.

Non-root `claude` user with passwordless sudo. SSH available (key-only) via the `SSH_AUTHORIZED_KEYS` environment variable.

Deno, Go, Rust, etc. are not pre-installed — add them to `Dockerfile.agent` or install at runtime. Installs into `/home/claude` always persist. System-level installs (e.g. `sudo apt install`) persist across `stop`/`start` but are lost on `delete` + `create` — bake long-term tooling into the image.

## Key files

| File | Purpose |
|------|---------|
| `docker-compose.yml` | Two services (gateway, agent), two networks |
| `Dockerfile.agent` | Agent image: Ubuntu + Node + Claude Code + dev tools |
| `Dockerfile.gateway` | Gateway image: Ubuntu + Squid |
| `channel.sh` | CLI for managing channels |
| `squid.conf` | Default proxy config (seeded into new channels) |
| `allowed_domains.txt` | Default domain allowlist (seeded into new channels) |
| `agent-CLAUDE.md` | Default CLAUDE.md for agents (seeded into new channels) |
| `entrypoint-agent.sh` | Agent startup: proxy env, SSH, volume ownership |
| `entrypoint-gateway.sh` | Gateway startup: Squid init, signal handling |

## License

MIT
