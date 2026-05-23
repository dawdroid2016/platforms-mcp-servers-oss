.PHONY: help up down status mcp-up mcp-down mcp-status full-up

PLATFORMS_DIR ?= $(CURDIR)
ifneq (,$(wildcard $(PLATFORMS_DIR)/environment.env))
include $(PLATFORMS_DIR)/environment.env
export
endif
PYTHON_BIN ?= $(PLATFORMS_DIR)/.venv/bin/python
MCP_HOST ?= 0.0.0.0
MCP_CATALYST_PORT ?= 8000
MCP_MERAKI_PORT ?= 8001
MCP_ENABLE_TLS ?= true
MCP_SSL_CERTFILE ?= $(PLATFORMS_DIR)/certs/mcp-selfsigned.crt
MCP_SSL_KEYFILE ?= $(PLATFORMS_DIR)/certs/mcp-selfsigned.key
MCP_STARTUP_TIMEOUT ?= 90

help:
	@echo "Available targets:"
	@echo "  make up         Start MCP remotes only (default)"
	@echo "  make down       Stop MCP remotes only"
	@echo "  make status     Show MCP listener ports and health"
	@echo "  make full-up    Alias for MCP-only launcher script"
	@echo ""
	@echo "MCP TLS options (POC):"
	@echo "  make up                          # HTTPS enabled by default"
	@echo "  MCP_ENABLE_TLS=false make up     # disable TLS for local HTTP testing"
	@echo "  MCP_API_KEY=<key> make up               # required: enables /mcp X-API-Key auth"
	@echo "  MCP_HOST=0.0.0.0 in environment.env     # bind/listen only; clients must use real server IP/FQDN"
	@echo "  MCP_SSL_CERTFILE=certs/mcp-selfsigned.crt MCP_SSL_KEYFILE=certs/mcp-selfsigned.key MCP_ENABLE_TLS=true make up"
	@echo "  MCP_STARTUP_TIMEOUT=120 make up"

up: mcp-up

down: mcp-down

status: mcp-status

mcp-up:
	@cd "$(PLATFORMS_DIR)" && \
	if [ ! -x "$(PYTHON_BIN)" ]; then PYBIN=python3; else PYBIN="$(PYTHON_BIN)"; fi; \
	echo "Using Python: $$PYBIN"; \
	for p in $$(lsof -tiTCP:$(MCP_CATALYST_PORT) -sTCP:LISTEN 2>/dev/null || true); do kill "$$p" >/dev/null 2>&1 || true; done; \
	for p in $$(lsof -tiTCP:$(MCP_MERAKI_PORT) -sTCP:LISTEN 2>/dev/null || true); do kill "$$p" >/dev/null 2>&1 || true; done; \
	sleep 1; \
	TLS_ARGS=""; \
	if [ "$(MCP_ENABLE_TLS)" = "true" ]; then \
	  mkdir -p "$$(dirname "$(MCP_SSL_CERTFILE)")"; \
	  if [ ! -f "$(MCP_SSL_CERTFILE)" ] || [ ! -f "$(MCP_SSL_KEYFILE)" ]; then \
	    openssl req -x509 -newkey rsa:2048 -sha256 -days 365 -nodes \
	      -keyout "$(MCP_SSL_KEYFILE)" \
	      -out "$(MCP_SSL_CERTFILE)" \
	      -subj "/CN=localhost" >/dev/null 2>&1; \
	  fi; \
	  TLS_ARGS="--ssl-certfile \"$(MCP_SSL_CERTFILE)\" --ssl-keyfile \"$(MCP_SSL_KEYFILE)\""; \
	  echo "MCP TLS enabled"; \
	fi; \
	eval "nohup $$PYBIN catalyst_center_remote.py --host $(MCP_HOST) --port $(MCP_CATALYST_PORT) $$TLS_ARGS > logs/catalyst_center_mcp.log 2>&1 &"; \
	eval "nohup $$PYBIN meraki_remote.py --host $(MCP_HOST) --port $(MCP_MERAKI_PORT) $$TLS_ARGS > logs/meraki_mcp.log 2>&1 &"; \
	DEADLINE=$$(($$(date +%s) + $(MCP_STARTUP_TIMEOUT))); \
	while true; do \
	  C_PID="$$(lsof -tiTCP:$(MCP_CATALYST_PORT) -sTCP:LISTEN 2>/dev/null || true)"; \
	  M_PID="$$(lsof -tiTCP:$(MCP_MERAKI_PORT) -sTCP:LISTEN 2>/dev/null || true)"; \
	  if [ -n "$$C_PID" ] && [ -n "$$M_PID" ]; then \
	    break; \
	  fi; \
	  NOW=$$(date +%s); \
	  if [ "$$NOW" -ge "$$DEADLINE" ]; then \
	    echo "ERROR: MCP remotes did not become ready within $(MCP_STARTUP_TIMEOUT)s"; \
	    echo "Check logs: logs/catalyst_center_mcp.log and logs/meraki_mcp.log"; \
	    exit 1; \
	  fi; \
	  sleep 2; \
	done; \
	echo "MCP_ENABLE_TLS=$(MCP_ENABLE_TLS)"; \
	if [ "$(MCP_ENABLE_TLS)" = "true" ]; then \
	  curl -k -fsS "https://127.0.0.1:$(MCP_CATALYST_PORT)/health" >/dev/null || { echo "ERROR: Catalyst did not pass HTTPS health check"; exit 1; }; \
	  curl -k -fsS "https://127.0.0.1:$(MCP_MERAKI_PORT)/health" >/dev/null || { echo "ERROR: Meraki did not pass HTTPS health check"; exit 1; }; \
	else \
	  curl -fsS "http://127.0.0.1:$(MCP_CATALYST_PORT)/health" >/dev/null || { echo "ERROR: Catalyst did not pass HTTP health check"; exit 1; }; \
	  curl -fsS "http://127.0.0.1:$(MCP_MERAKI_PORT)/health" >/dev/null || { echo "ERROR: Meraki did not pass HTTP health check"; exit 1; }; \
	fi; \
	echo "Catalyst PID(s): $$(lsof -tiTCP:$(MCP_CATALYST_PORT) -sTCP:LISTEN | tr '\n' ' ' || true)"; \
	echo "Meraki PID(s):   $$(lsof -tiTCP:$(MCP_MERAKI_PORT) -sTCP:LISTEN | tr '\n' ' ' || true)"

mcp-down:
	@for p in $$(lsof -tiTCP:$(MCP_CATALYST_PORT) -sTCP:LISTEN 2>/dev/null || true); do kill "$$p" >/dev/null 2>&1 || true; done
	@for p in $$(lsof -tiTCP:$(MCP_MERAKI_PORT) -sTCP:LISTEN 2>/dev/null || true); do kill "$$p" >/dev/null 2>&1 || true; done
	@echo "MCP stop signals sent."

mcp-status:
	@echo "Port $(MCP_CATALYST_PORT) (Catalyst Center MCP):"
	@lsof -nP -iTCP:$(MCP_CATALYST_PORT) -sTCP:LISTEN || true
	@echo ""
	@echo "Port $(MCP_MERAKI_PORT) (Meraki MCP):"
	@lsof -nP -iTCP:$(MCP_MERAKI_PORT) -sTCP:LISTEN || true
	@echo ""
	@if [ "$(MCP_ENABLE_TLS)" = "true" ]; then \
	  echo "Catalyst health (HTTPS):"; \
	  curl -k -fsS https://127.0.0.1:$(MCP_CATALYST_PORT)/health || true; \
	  echo ""; \
	  echo "Meraki health (HTTPS):"; \
	  curl -k -fsS https://127.0.0.1:$(MCP_MERAKI_PORT)/health || true; \
	  echo ""; \
	else \
	  echo "Catalyst health (HTTP):"; \
	  curl -fsS http://127.0.0.1:$(MCP_CATALYST_PORT)/health || true; \
	  echo ""; \
	  echo "Meraki health (HTTP):"; \
	  curl -fsS http://127.0.0.1:$(MCP_MERAKI_PORT)/health || true; \
	  echo ""; \
	fi

full-up:
	@PLATFORMS_DIR="$(PLATFORMS_DIR)" \
	MCP_HOST="$(MCP_HOST)" \
	MCP_CATALYST_PORT="$(MCP_CATALYST_PORT)" \
	MCP_MERAKI_PORT="$(MCP_MERAKI_PORT)" \
	MCP_API_KEY="$(MCP_API_KEY)" \
	MCP_ENABLE_TLS="$(MCP_ENABLE_TLS)" \
	MCP_SSL_CERTFILE="$(MCP_SSL_CERTFILE)" \
	MCP_SSL_KEYFILE="$(MCP_SSL_KEYFILE)" \
	./scripts/start_network_ai_stack.sh
