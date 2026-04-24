#!/usr/bin/env bash
set -euo pipefail

# Usage: ./channel.sh <channel-name> <action> [args]
# Examples:
#   ./channel.sh research up                  # start channel
#   ./channel.sh research exec                # shell into agent
#   ./channel.sh research down                # stop channel
#   ./channel.sh research logs                # tail agent logs
#   ./channel.sh research allow .example.com  # add domain to allowlist
#   ./channel.sh research deny .example.com   # remove domain from allowlist
#   ./channel.sh research domains             # list allowed domains
#   ./channel.sh research refresh             # reload squid after manual edits

CHANNEL="${1:?Usage: $0 <channel> [up|down|exec|logs]}"
if ! [[ "$CHANNEL" =~ ^[a-zA-Z0-9._-]+$ ]]; then
    echo "Channel name must contain only alphanumerics, dots, dashes, underscores"
    exit 1
fi
ACTION="${2:-up}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Ensure channel dirs exist
CHANNEL_DIR="$SCRIPT_DIR/local/channels/$CHANNEL"
mkdir -p "$CHANNEL_DIR/inbox"
mkdir -p "$CHANNEL_DIR/agent-home"

# Seed config from top-level defaults if not already present
[ -f "$CHANNEL_DIR/squid.conf" ] || cp "$SCRIPT_DIR/squid.conf" "$CHANNEL_DIR/squid.conf"
[ -f "$CHANNEL_DIR/allowed_domains.txt" ] || cp "$SCRIPT_DIR/allowed_domains.txt" "$CHANNEL_DIR/allowed_domains.txt"
[ -f "$CHANNEL_DIR/agent-home/CLAUDE.md" ] || sed '1,/^$/d' "$SCRIPT_DIR/agent-CLAUDE.md" > "$CHANNEL_DIR/agent-home/CLAUDE.md"

export CHANNEL

# Build compose file flags (base + optional per-channel override)
COMPOSE_FILES=(-f "$SCRIPT_DIR/docker-compose.yml")
OVERRIDE="$CHANNEL_DIR/docker-compose.override.yml"
if [ -f "$OVERRIDE" ]; then
  COMPOSE_FILES+=(-f "$OVERRIDE")
fi

case "$ACTION" in
  up)
    docker compose "${COMPOSE_FILES[@]}" \
      -p "sandbox-$CHANNEL" up -d --build
    echo "Channel '$CHANNEL' is up."
    echo "  inbox:      $SCRIPT_DIR/local/channels/$CHANNEL/inbox"
    echo "  agent-home: $SCRIPT_DIR/local/channels/$CHANNEL/agent-home"
    echo "  exec:       ./channel.sh $CHANNEL exec"
    ;;
  down)
    docker compose "${COMPOSE_FILES[@]}" \
      -p "sandbox-$CHANNEL" down
    ;;
  exec)
    docker exec -it -u claude "sandbox-agent-$CHANNEL" sh -lc 'exec "$(getent passwd claude | cut -d: -f7)"'
    ;;
  logs)
    docker compose "${COMPOSE_FILES[@]}" \
      -p "sandbox-$CHANNEL" logs -f agent
    ;;
  allow)
    DOMAIN="${3:?Usage: $0 $CHANNEL allow <domain>}"
    if grep -qFx "$DOMAIN" "$CHANNEL_DIR/allowed_domains.txt" 2>/dev/null; then
      echo "Already allowed: $DOMAIN"
    else
      echo "$DOMAIN" >> "$CHANNEL_DIR/allowed_domains.txt"
      echo "Added: $DOMAIN"
    fi
    docker exec "sandbox-gateway-$CHANNEL" squid -k reconfigure 2>/dev/null \
      && echo "Squid reloaded." \
      || echo "Warning: gateway not running. Change will apply on next up."
    ;;
  deny)
    DOMAIN="${3:?Usage: $0 $CHANNEL deny <domain>}"
    if grep -qFx "$DOMAIN" "$CHANNEL_DIR/allowed_domains.txt" 2>/dev/null; then
      grep -vFx "$DOMAIN" "$CHANNEL_DIR/allowed_domains.txt" > "$CHANNEL_DIR/allowed_domains.txt.tmp"
      mv "$CHANNEL_DIR/allowed_domains.txt.tmp" "$CHANNEL_DIR/allowed_domains.txt"
      echo "Removed: $DOMAIN"
    else
      echo "Not in allowlist: $DOMAIN"
    fi
    # Restart gateway to kill existing CONNECT tunnels (reconfigure won't drop them)
    docker restart "sandbox-gateway-$CHANNEL" 2>/dev/null \
      && echo "Gateway restarted." \
      || echo "Warning: gateway not running. Change will apply on next up."
    ;;
  domains)
    echo "Allowed domains for channel '$CHANNEL':"
    cat "$CHANNEL_DIR/allowed_domains.txt"
    ;;
  refresh)
    # Restart gateway to pick up config changes and kill existing tunnels
    docker restart "sandbox-gateway-$CHANNEL"
    echo "Gateway restarted for channel '$CHANNEL'."
    ;;
  *)
    echo "Unknown action: $ACTION"
    echo "Valid actions: up, down, exec, logs, allow, deny, domains, refresh"
    exit 1
    ;;
esac
