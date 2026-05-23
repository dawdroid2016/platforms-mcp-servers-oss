# Scripts

This folder contains local helper scripts for starting and managing the stack.

## `start_network_ai_stack.sh`

Starts MCP remote servers in sequence:

1. `catalyst_center_remote.py` (port `8000`)
2. `meraki_remote.py` (port `8001`)

### Prerequisites

- Python virtual environment exists at:
  - `<repo-root>/.venv`
- By default, this script resolves:
  - `PLATFORMS_DIR`: parent of this script (`<repo-root>`)
- `MCP_API_KEY` is required for remote MCP startup and is enforced as `X-API-Key` on `/mcp`.

### Usage

From repository root:

```bash
./scripts/start_network_ai_stack.sh
```

Or via Make:

```bash
make up
```

Optional path override:

```bash
PLATFORMS_DIR=/opt/platforms_mcp_servers make up
```

Optional Python override:

```bash
PYTHON_BIN=/opt/platforms_mcp_servers/.venv/bin/python ./scripts/start_network_ai_stack.sh
```

### Notes

- The script is intended for local development on this machine.
- It uses `nohup` and runs services in the background.
- It performs a best-effort pre-start cleanup for existing MCP remote processes.
- MCP remote service logs are written by the services themselves under `logs/`.
- See `Makefile` for convenience targets: `make up`, `make down`, `make status`.

### Quick Verify

After `make up`:

```bash
make status
curl -k -i https://127.0.0.1:8000/health
curl -k -i https://127.0.0.1:8001/health
curl -k -i -H "X-API-Key: $MCP_API_KEY" -H "Accept: application/json, text/event-stream" https://127.0.0.1:8000/mcp
```

For HTTP-only local testing:

```bash
MCP_ENABLE_TLS=false make up
curl -i http://127.0.0.1:8000/health
curl -i http://127.0.0.1:8001/health
```
