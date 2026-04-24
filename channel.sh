#!/usr/bin/env bash
set -euo pipefail

# Usage: ./channel.sh <channel-name> <action> [args]
# Actions:
#   create                 Create a channel and start it. Errors if it already exists.
#                          Reuses an existing home dir (from a prior delete without --full).
#   start                  Start an existing stopped channel.
#   stop                   Stop a running channel. Preserves container + writable layer.
#   delete [--full]        Remove containers. Without --full, preserves the channel dir
#                          so a future create reuses its home/config. With --full,
#                          also removes the channel dir.
#   exec                   Interactive shell as claude user.
#   logs                   Tail agent logs.
#   reload-gateway           Restart gateway to pick up edits to squid.conf or
#                          allowed_domains.txt (also drops existing HTTPS tunnels).
#
# To change the egress allowlist, edit
#   local/channels/<channel>/allowed_domains.txt
# then run `reload-gateway`.

ACTIONS="create|start|stop|delete|exec|logs|reload-gateway"

CHANNEL="${1:?Usage: $0 <channel> <$ACTIONS>}"
if ! [[ "$CHANNEL" =~ ^[a-zA-Z0-9._-]+$ ]]; then
    echo "Channel name must contain only alphanumerics, dots, dashes, underscores" >&2
    exit 1
fi
ACTION="${2:?Usage: $0 $CHANNEL <$ACTIONS>}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

CHANNEL_DIR="$SCRIPT_DIR/local/channels/$CHANNEL"
COMPOSE=(docker compose -p "sandbox-$CHANNEL" -f "$SCRIPT_DIR/docker-compose.yml")
OVERRIDE="$CHANNEL_DIR/docker-compose.override.yml"
[ -f "$OVERRIDE" ] && COMPOSE+=(-f "$OVERRIDE")

export CHANNEL

containers_exist() {
    local ids
    ids=$("${COMPOSE[@]}" ps -a -q 2>/dev/null || true)
    [ -n "$ids" ]
}

require_exists() {
    if ! containers_exist; then
        echo "Channel '$CHANNEL' does not exist. Use 'create' to create it." >&2
        exit 1
    fi
}

seed_channel_dir() {
    mkdir -p "$CHANNEL_DIR/inbox" "$CHANNEL_DIR/agent-home"
    [ -f "$CHANNEL_DIR/squid.conf" ] \
        || cp "$SCRIPT_DIR/squid.conf" "$CHANNEL_DIR/squid.conf"
    [ -f "$CHANNEL_DIR/allowed_domains.txt" ] \
        || cp "$SCRIPT_DIR/allowed_domains.txt" "$CHANNEL_DIR/allowed_domains.txt"
    [ -f "$CHANNEL_DIR/agent-home/CLAUDE.md" ] \
        || sed '1,/^$/d' "$SCRIPT_DIR/agent-CLAUDE.md" > "$CHANNEL_DIR/agent-home/CLAUDE.md"
}

case "$ACTION" in
  create)
    if containers_exist; then
        echo "Channel '$CHANNEL' already exists. Use 'start' to run it, or 'delete' first." >&2
        exit 1
    fi
    reused=no
    if [ -d "$CHANNEL_DIR" ]; then
        reused=yes
    fi
    seed_channel_dir
    "${COMPOSE[@]}" up -d --build
    echo "Channel '$CHANNEL' created and started."
    if [ "$reused" = yes ]; then
        echo "Reused existing channel dir: $CHANNEL_DIR"
    fi
    echo "  inbox:      $CHANNEL_DIR/inbox"
    echo "  agent-home: $CHANNEL_DIR/agent-home"
    echo "  exec:       ./channel.sh $CHANNEL exec"
    ;;

  start)
    require_exists
    "${COMPOSE[@]}" start
    ;;

  stop)
    require_exists
    "${COMPOSE[@]}" stop
    ;;

  delete)
    full=no
    [ "${3:-}" = "--full" ] && full=yes

    had_containers=no
    had_dir=no
    containers_exist && had_containers=yes
    [ -d "$CHANNEL_DIR" ] && had_dir=yes

    if [ "$had_containers" = no ] && [ "$had_dir" = no ]; then
        echo "Channel '$CHANNEL' does not exist."
        exit 0
    fi

    if [ "$had_containers" = yes ]; then
        "${COMPOSE[@]}" down
    fi

    if [ "$full" = yes ]; then
        rm -rf "$CHANNEL_DIR"
        if [ "$had_containers" = yes ]; then
            echo "Channel '$CHANNEL' deleted (channel dir removed)."
        else
            echo "Channel dir for '$CHANNEL' removed (no containers existed)."
        fi
    else
        if [ "$had_containers" = yes ]; then
            echo "Channel '$CHANNEL' deleted."
        else
            echo "No containers for '$CHANNEL' — nothing to delete."
        fi
        if [ "$had_dir" = yes ]; then
            echo "Channel dir preserved at $CHANNEL_DIR"
            echo "Create '$CHANNEL' again to reuse its home/config. Use --full to remove it."
        fi
    fi
    ;;

  exec)
    require_exists
    docker exec -it -u claude "sandbox-agent-$CHANNEL" sh -lc 'exec "$(getent passwd claude | cut -d: -f7)"'
    ;;

  logs)
    require_exists
    "${COMPOSE[@]}" logs -f agent
    ;;

  reload-gateway)
    require_exists
    docker restart "sandbox-gateway-$CHANNEL"
    echo "Gateway restarted for channel '$CHANNEL'."
    ;;

  *)
    echo "Unknown action: $ACTION" >&2
    echo "Valid actions: $ACTIONS" >&2
    exit 1
    ;;
esac
