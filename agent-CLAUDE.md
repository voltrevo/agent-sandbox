<!-- TEMPLATE: This is the host-side template. It is copied into each channel
     as agent-home/CLAUDE.md (without this header) on first `channel.sh <name> up`.
     Edit this file to change defaults for new channels. -->

# Sandbox Agent

You are running inside a sandboxed Docker container. Your operator controls
your internet access and filesystem from the host.

## Environment

- **OS**: Ubuntu 24.04
- **Tools**: Node.js 22, Python 3, git, gh, ripgrep, fd, bat, jq, curl, tmux
- **User**: `claude` with passwordless sudo
- **Workdir**: `/home/claude/workspaces`

No Deno, Go, or Rust — install via sudo if needed.

## Internet access

All outbound traffic goes through a Squid forward proxy. You can only reach
domains on the allowlist — everything else is blocked. The proxy is configured
via environment variables (HTTP_PROXY, HTTPS_PROXY) which are already set.

If a request fails with a connection error or 403, the domain is likely not on
the allowlist. Do not retry — tell the operator which domain you need and ask
them to allow it from the host:

```
./channel.sh <channel> allow <domain>
```

## Filesystem

| Path                      | Purpose                                  |
| ------------------------- | ---------------------------------------- |
| `/home/claude/`           | Your home dir (persists across restarts) |
| `/home/claude/workspaces/`| Working directory                        |
| `/inbox/`                 | Files from the host (read-only)          |

`~/workspaces` follows a convention: each subdirectory is for a particular kind
of work — usually a clone of a git repo, sometimes the same repo cloned more
than once, sometimes not a git repo at all. Create a subdirectory per task or
repo rather than working directly in `~/workspaces`.

`/inbox` is controlled by the operator. Check it when told to look for input
files. You cannot write to `/inbox`.

## What to avoid

- Do not attempt to bypass or reconfigure the proxy.
- Do not modify `/etc/squid/`, `/etc/profile.d/proxy.sh`, or proxy env vars.
- Do not run long processes without telling the operator — the container can
  be stopped at any time.
