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
./channel.sh default up      # build images + start containers
./channel.sh default exec    # shell into agent as claude user
./channel.sh default down    # tear down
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
./channel.sh <name> up                  # create channel + start containers
./channel.sh <name> exec                # interactive shell
./channel.sh <name> down                # stop and remove containers
./channel.sh <name> logs                # tail agent logs
./channel.sh <name> allow .example.com  # add domain to allowlist
./channel.sh <name> deny .example.com   # remove domain from allowlist
./channel.sh <name> domains             # list allowed domains
./channel.sh <name> refresh             # restart gateway after manual edits
```

Multiple channels can run simultaneously. Each gets its own compose project (`sandbox-<name>`).

### Channel state

Runtime state lives under `local/channels/<name>/` (git-ignored):

| Path | Description |
|------|-------------|
| `agent-home/` | Agent's `/home/claude` — persists across restarts |
| `inbox/` | Read-only mount at `/inbox` — drop files here from the host |
| `squid.conf` | Proxy config for this channel |
| `allowed_domains.txt` | Domain allowlist for this channel |
| `agent-home/CLAUDE.md` | Instructions for the agent |

All channel state is seeded from the top-level defaults on first `up`.

## Egress filtering

The default allowlist permits:

- Anthropic / Claude API + auth
- npm registry
- PyPI
- apt repos (Ubuntu, Debian, NodeSource)

GitHub is **not** allowed by default. Add it per-channel if needed:

```sh
./channel.sh myproject allow .github.com
./channel.sh myproject allow .githubusercontent.com
```

For bulk edits, modify `local/channels/<name>/allowed_domains.txt` directly and run `refresh`.

## Agent image

Ubuntu 24.04 with: Node.js 22, Claude Code, Python 3, build-essential, git, gh, ripgrep, fd, bat, jq, curl, tmux, htop.

Non-root `claude` user with passwordless sudo. SSH available (key-only) via the `SSH_AUTHORIZED_KEYS` environment variable.

Deno, Go, Rust, etc. are not pre-installed — add them to `Dockerfile.agent` or install at runtime (installs to `/home/claude` persist; system packages don't survive `down`/`up`).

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
