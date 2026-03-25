#!/usr/bin/env bash
set -euo pipefail

# Usage: ./channel.sh <channel-name> [up|down|exec|logs]
# Examples:
#   ./channel.sh research up      # start channel "research"
#   ./channel.sh research exec    # shell into agent
#   ./channel.sh research down    # stop channel
#   ./channel.sh research logs    # tail agent logs

CHANNEL="${1:?Usage: $0 <channel> [up|down|exec|logs]}"
ACTION="${2:-up}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Ensure channel dirs exist
mkdir -p "$SCRIPT_DIR/local/channels/$CHANNEL/inbox"
mkdir -p "$SCRIPT_DIR/local/channels/$CHANNEL/agent-home"

export CHANNEL

case "$ACTION" in
  up)
    docker compose -f "$SCRIPT_DIR/docker-compose.yml" \
      -p "sandbox-$CHANNEL" up -d
    echo "Channel '$CHANNEL' is up."
    echo "  inbox:      $SCRIPT_DIR/local/channels/$CHANNEL/inbox"
    echo "  agent-home: $SCRIPT_DIR/local/channels/$CHANNEL/agent-home"
    echo "  exec:       ./channel.sh $CHANNEL exec"
    ;;
  down)
    docker compose -f "$SCRIPT_DIR/docker-compose.yml" \
      -p "sandbox-$CHANNEL" down
    ;;
  exec)
    docker exec -it -u claude "sandbox-agent-$CHANNEL" bash
    ;;
  logs)
    docker compose -f "$SCRIPT_DIR/docker-compose.yml" \
      -p "sandbox-$CHANNEL" logs -f agent
    ;;
  *)
    echo "Unknown action: $ACTION"
    echo "Valid actions: up, down, exec, logs"
    exit 1
    ;;
esac
