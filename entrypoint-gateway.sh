#!/usr/bin/env bash
set -euo pipefail

log() { echo "[gateway] $(date '+%H:%M:%S') $*"; }

# Remove stale PID file from previous run (survives container restart)
rm -f /run/squid.pid

# Start squid
log "Initializing Squid..."
squid -z -N -f /etc/squid/squid.conf 2>&1
squid -N -f /etc/squid/squid.conf &
SQUID_PID=$!

# Tail logs to stdout
tail -F /var/log/squid/access.log /var/log/squid/cache.log 2>/dev/null &

# Signal handling
cleanup() {
    log "Shutting down..."
    kill "$SQUID_PID" 2>/dev/null || true
    wait
    exit 0
}
trap cleanup SIGTERM SIGINT

log "Gateway ready."
wait
