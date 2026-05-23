#!/usr/bin/env bash
set -euo pipefail

# Launch sequence:
# 1) Stop existing MCP remote servers
# 2) Start platforms_mcp_servers remote FastMCP servers

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLATFORMS_DIR_DEFAULT="$(cd "$SCRIPT_DIR/.." && pwd)"

PLATFORMS_DIR="${PLATFORMS_DIR:-$PLATFORMS_DIR_DEFAULT}"
PYTHON_BIN="${PYTHON_BIN:-$PLATFORMS_DIR/.venv/bin/python}"
MCP_ENABLE_TLS="${MCP_ENABLE_TLS:-true}"
MCP_SSL_CERTFILE="${MCP_SSL_CERTFILE:-$PLATFORMS_DIR/certs/mcp-selfsigned.crt}"
MCP_SSL_KEYFILE="${MCP_SSL_KEYFILE:-$PLATFORMS_DIR/certs/mcp-selfsigned.key}"
MCP_HOST="${MCP_HOST:-0.0.0.0}"
MCP_CATALYST_PORT="${MCP_CATALYST_PORT:-8000}"
MCP_MERAKI_PORT="${MCP_MERAKI_PORT:-8001}"

if [[ ! -d "$PLATFORMS_DIR" ]]; then
  echo "ERROR: PLATFORMS_DIR not found: $PLATFORMS_DIR"
  exit 1
fi
if [[ ! -x "$PYTHON_BIN" ]]; then
  echo "ERROR: Python executable not found: $PYTHON_BIN"
  exit 1
fi

kill_listener_on_port() {
  local port="$1"
  if command -v lsof >/dev/null 2>&1; then
    lsof -nP -iTCP:"$port" -sTCP:LISTEN -t | xargs -I{} kill -9 {} >/dev/null 2>&1 || true
  fi
}

echo "============================================================"
echo "Starting MCP remote servers at $(date)"
echo "============================================================"

echo "[0/1] Stopping existing MCP servers..."
# Stop remote MCP wrappers.
pkill -f "catalyst_center_remote.py" >/dev/null 2>&1 || true
pkill -f "meraki_remote.py" >/dev/null 2>&1 || true
# Stop legacy enhanced wrappers too, if present.
pkill -f "enhanced_catalyst_remote.py" >/dev/null 2>&1 || true
pkill -f "enhanced_meraki_remote.py" >/dev/null 2>&1 || true

# Force-clear known MCP listener ports (best effort).
kill_listener_on_port "$MCP_CATALYST_PORT"
kill_listener_on_port "$MCP_MERAKI_PORT"
sleep 1

echo "[1/1] Starting remote MCP servers..."
# TLS for MCP remotes is enabled by default (POC): generate self-signed cert if needed.
MCP_TLS_ARGS=()
if [[ "$MCP_ENABLE_TLS" == "true" ]]; then
  mkdir -p "$(dirname "$MCP_SSL_CERTFILE")"
  if [[ ! -f "$MCP_SSL_CERTFILE" || ! -f "$MCP_SSL_KEYFILE" ]]; then
    openssl req -x509 -newkey rsa:2048 -sha256 -days 365 -nodes \
      -keyout "$MCP_SSL_KEYFILE" \
      -out "$MCP_SSL_CERTFILE" \
      -subj "/CN=localhost" >/dev/null 2>&1
  fi
  MCP_TLS_ARGS=(--ssl-certfile "$MCP_SSL_CERTFILE" --ssl-keyfile "$MCP_SSL_KEYFILE")
  echo "  - MCP TLS enabled with cert: $MCP_SSL_CERTFILE"
fi

# Remote wrappers already write structured logs to:
#   $PLATFORMS_DIR/logs/catalyst_center_mcp.log
#   $PLATFORMS_DIR/logs/meraki_mcp.log
# so keep launcher stdout/stderr quiet to avoid timestamped remote logs.
nohup "$PYTHON_BIN" "$PLATFORMS_DIR/catalyst_center_remote.py" --host "$MCP_HOST" --port "$MCP_CATALYST_PORT" \
  "${MCP_TLS_ARGS[@]}" \
  >/dev/null 2>&1 &
CATALYST_PID=$!

nohup "$PYTHON_BIN" "$PLATFORMS_DIR/meraki_remote.py" --host "$MCP_HOST" --port "$MCP_MERAKI_PORT" \
  "${MCP_TLS_ARGS[@]}" \
  >/dev/null 2>&1 &
MERAKI_PID=$!

echo "  - catalyst_center_remote PID: $CATALYST_PID"
echo "  - meraki_remote PID: $MERAKI_PID"

echo "Waiting 5 seconds..."
sleep 5

if [[ "$MCP_ENABLE_TLS" == "true" ]]; then
  curl -k -fsS "https://127.0.0.1:${MCP_CATALYST_PORT}/health" >/dev/null || {
    echo "ERROR: Catalyst did not pass HTTPS health check"
    exit 1
  }
  curl -k -fsS "https://127.0.0.1:${MCP_MERAKI_PORT}/health" >/dev/null || {
    echo "ERROR: Meraki did not pass HTTPS health check"
    exit 1
  }
else
  curl -fsS "http://127.0.0.1:${MCP_CATALYST_PORT}/health" >/dev/null || {
    echo "ERROR: Catalyst did not pass HTTP health check"
    exit 1
  }
  curl -fsS "http://127.0.0.1:${MCP_MERAKI_PORT}/health" >/dev/null || {
    echo "ERROR: Meraki did not pass HTTP health check"
    exit 1
  }
fi

echo "============================================================"
echo "MCP startup launched in background."
echo "============================================================"

