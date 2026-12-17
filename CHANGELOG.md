# Changelog

All notable changes to this project will be documented in this file.

## [2026-12-17] - Cisco Meraki MCP Server (`mcp` 2.x Migration)

### Changed
- **Meraki Core (`meraki_core.py`)**: Migrated from legacy `mcp.server.fastmcp.FastMCP` (MCP Python SDK 1.x) to `mcp.server.mcpserver.MCPServer` (MCP Python SDK 2.x).
- **Meraki Stdio Wrapper (`meraki_stdio.py`)**: Updated entrypoint runner to use the `MCPServer` `stdio` execution interface.
- **Legacy Handler Cleanup (`meraki_core.py`)**: Bypassed deprecated `mcp` 1.x low-level `Server` decorator registration (`_setup()`) in `MerakiMcpServer.__init__` since all tools register directly onto `MCPServer` in `build_meraki_fastmcp()`.

### Verified
- Confirmed `build_meraki_fastmcp()` instantiates `MCPServer` cleanly and registers all **17 tools** (`4` semantic OpenAPI explorer tools and `13` declarative Meraki organization, network, device, client, configuration, and health alert tools).
- Verified `meraki_remote.py` (`streamable_http_app()`) and `requirements.txt` remain compatible with `mcp` 2.x without breaking changes.
