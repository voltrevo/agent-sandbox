#!/usr/bin/env bash
set -euo pipefail

log() { echo "[agent] $(date '+%H:%M:%S') $*"; }

GATEWAY_IP="${GATEWAY_IP:-gateway}"
GATEWAY_PORT="${GATEWAY_PORT:-3128}"
PROXY_URL="http://${GATEWAY_IP}:${GATEWAY_PORT}"

# Seed zsh config into bind-mounted home if missing
if [ ! -f /home/claude/.oh-my-zsh/oh-my-zsh.sh ]; then
    log "Seeding oh-my-zsh into home dir..."
    rm -rf /home/claude/.oh-my-zsh /home/claude/.zshrc
    cp -a /etc/skel/.oh-my-zsh /home/claude/.oh-my-zsh
    cp -a /etc/skel/.zshrc /home/claude/.zshrc
fi

# Fix ownership (home dir is a bind mount)
log "Fixing volume ownership..."
chown -R claude:claude /home/claude 2>/dev/null || true

# Proxy environment (idempotent — overwrites, not appends)
log "Configuring proxy..."
cat > /etc/profile.d/proxy.sh <<EOF
export http_proxy='${PROXY_URL}'
export https_proxy='${PROXY_URL}'
export HTTP_PROXY='${PROXY_URL}'
export HTTPS_PROXY='${PROXY_URL}'
export no_proxy='localhost,127.0.0.1'
export NO_PROXY='localhost,127.0.0.1'
EOF
chmod 644 /etc/profile.d/proxy.sh

# Write .bashrc proxy block (idempotent)
BASHRC="/home/claude/.bashrc"
cat > /tmp/proxy-rc <<EOF

# Sandbox proxy
export http_proxy='${PROXY_URL}'
export https_proxy='${PROXY_URL}'
export HTTP_PROXY='${PROXY_URL}'
export HTTPS_PROXY='${PROXY_URL}'
export no_proxy='localhost,127.0.0.1'
export NO_PROXY='localhost,127.0.0.1'
EOF
# Only add if not already present
if ! grep -q "# Sandbox proxy" "$BASHRC" 2>/dev/null; then
    cat /tmp/proxy-rc >> "$BASHRC"
else
    # Replace existing block
    sed -i '/# Sandbox proxy/,/^$/d' "$BASHRC"
    cat /tmp/proxy-rc >> "$BASHRC"
fi
chown claude:claude "$BASHRC"
rm /tmp/proxy-rc

# Apt proxy
cat > /etc/apt/apt.conf.d/proxy.conf <<EOF
Acquire::http::Proxy "${PROXY_URL}";
Acquire::https::Proxy "${PROXY_URL}";
EOF

# Git proxy
git config --system http.proxy "${PROXY_URL}"
git config --system https.proxy "${PROXY_URL}"

# SSH setup
if [ ! -f /etc/ssh/ssh_host_ed25519_key ]; then
    log "Generating SSH host keys..."
    ssh-keygen -A
fi

SSH_AUTHORIZED_KEYS="${SSH_AUTHORIZED_KEYS:-}"
if [ -n "$SSH_AUTHORIZED_KEYS" ]; then
    mkdir -p /home/claude/.ssh
    echo -e "$SSH_AUTHORIZED_KEYS" > /home/claude/.ssh/authorized_keys
    chmod 700 /home/claude/.ssh
    chmod 600 /home/claude/.ssh/authorized_keys
    chown -R claude:claude /home/claude/.ssh

    log "Starting sshd..."
    /usr/sbin/sshd -D &
    SSHD_PID=$!
fi

# Signal handling
cleanup() {
    log "Shutting down..."
    [ -n "${SSHD_PID:-}" ] && kill "$SSHD_PID" 2>/dev/null || true
    wait
    exit 0
}
trap cleanup SIGTERM SIGINT

# PS1 prefix for agent
SANDBOX_LABEL="${SANDBOX_LABEL:-agent}"
sed -i '/# SANDBOX_PROMPT/d' /home/claude/.zshrc 2>/dev/null || true
echo "PROMPT='%F{cyan}[${SANDBOX_LABEL}]%f '\$PROMPT # SANDBOX_PROMPT" >> /home/claude/.zshrc
chown claude:claude /home/claude/.zshrc

log "Agent ready."
exec "$@"
