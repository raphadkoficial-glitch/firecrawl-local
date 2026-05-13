#!/bin/bash
# Wrapper MCP para Codex: reproduz o comportamento on-demand do Claude.
# Garante start antes das chamadas MCP e rearma o auto-stop por inatividade.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

exec node "$SCRIPT_DIR/codex-firecrawl-mcp.cjs"
