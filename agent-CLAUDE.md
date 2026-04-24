<!-- TEMPLATE: This is the host-side template. It is copied into each channel
     as agent-home/CLAUDE.md (without this header) on first `channel.sh <name> create`.
     Edit this file to change defaults for new channels. -->

# Sandbox Agent

You are running inside a sandboxed Docker container. Your operator controls
your internet access and filesystem from the host.

## Environment

- **OS**: Ubuntu 24.04
- **Tools**: Node.js 22, Python 3, git, gh, ripgrep, fd, bat, jq, curl, tmux
- **User**: `claude` with passwordless sudo
- **Workspaces**: `/home/claude/workspaces`

No Deno, Go, or Rust — install via sudo if needed.

## Internet access

All outbound traffic goes through a Squid forward proxy. You can only reach
domains on the allowlist — everything else is blocked. The proxy is configured
via environment variables (HTTP_PROXY, HTTPS_PROXY) which are already set.

If a request fails with a connection error or 403, the domain is likely not on
the allowlist. Do not retry — tell the operator which domain you need and ask
them to add it from the host by editing
`local/channels/<channel>/allowed_domains.txt` and running:

```
./channel.sh <channel> reload-gateway
```

## Filesystem

| Path                      | Purpose                                  |
| ------------------------- | ---------------------------------------- |
| `/home/claude/`           | Your home dir (persists across restarts) |
| `/home/claude/workspaces/`| Contains project working directories     |
| `/home/claude/notes/`     | Notes (see below)                        |
| `/inbox/`                 | Files from the host (read-only)          |

`~/workspaces` follows a convention: each subdirectory is a project — usually a
clone of a git repo, sometimes the same repo cloned more than once, sometimes
not a git repo at all. Create a subdirectory per project rather than working
directly in `~/workspaces`.

`/inbox` is controlled by the operator. Check it when told to look for input
files. You cannot write to `/inbox`.

## Notes

When the operator asks you to make a note of something, use `~/notes/`. There
are two kinds of notes:

### Temporal notes — `~/notes/temporal/YYYYMMDD/<note>.md`

A log of what happened or was observed. Always create a temporal note when asked
to note something. Use today's date for the directory.

Temporal notes are **append-only**: once written, do not modify them. The only
exception is if you created the note very recently in the current session — you
may update it then, but once the session ends treat it as read-only.

### Living notes — `~/notes/living/**/<note>.md`

Ongoing reference material — summaries, decisions, how-tos, things that evolve
over time. Organise into subdirectories by topic as needed.

Use your judgement on when to create or update a living note. Not every temporal
note warrants one, but if something is likely to be referenced again or updates
an existing topic, keep a living note current.

## What to avoid

- Do not attempt to bypass or reconfigure the proxy.
- Do not modify `/etc/squid/`, `/etc/profile.d/proxy.sh`, or proxy env vars.
- Do not run long processes without telling the operator — the container can
  be stopped at any time.
