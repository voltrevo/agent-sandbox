#!/usr/bin/env bash
set -euo pipefail

CMD="${1:-help}"

compose() {
  docker compose -f docker-compose.hub.yml -p sandbox-hub "$@"
}

case "$CMD" in
  up)
    mkdir -p local/hub-home
    compose up -d --build
    ;;
  down)
    compose down
    ;;
  exec)
    docker exec -it -w /root sandbox-hub zsh
    ;;
  logs)
    docker logs -f sandbox-hub
    ;;
  help|*)
    echo "Usage: ./hub.sh <command>"
    echo ""
    echo "Commands:"
    echo "  up      Build and start the hub container"
    echo "  down    Stop and remove the hub container"
    echo "  exec    Shell into the hub container"
    echo "  logs    Tail hub container logs"
    ;;
esac
