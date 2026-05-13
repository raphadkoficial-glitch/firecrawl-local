#!/bin/bash
# PreToolUse hook: garante que o Firecrawl Docker esta rodando antes de cada chamada MCP.
# Se ja estiver rodando, sai em <100ms. Se nao, sobe e espera (~5-15s).

COMPOSE_DIR="$(cd "$(dirname "$0")" && pwd)"
COMPOSE_FILE="$COMPOSE_DIR/docker-compose.yml"
STOP_PID_FILE="/tmp/firecrawl-autostop.pid"

# Cancelar qualquer auto-stop agendado
if [ -f "$STOP_PID_FILE" ]; then
  kill "$(cat "$STOP_PID_FILE")" 2>/dev/null || true
  rm -f "$STOP_PID_FILE"
fi

# Check rapido: API ja ta respondendo?
if curl -4sf --max-time 1 http://127.0.0.1:3002/ >/dev/null 2>&1; then
  exit 0
fi

# Garantir que OrbStack/Docker ta aberto
if ! docker info >/dev/null 2>&1; then
  open -a OrbStack 2>/dev/null || open -a Docker 2>/dev/null
  for i in $(seq 1 30); do
    docker info >/dev/null 2>&1 && break
    sleep 1
  done
fi

# Subir Firecrawl.
# Se o container api existe (parado), start e rapido (~3s).
# Se nao existe, precisa up -d pra criar (~15s).
API_EXISTS=$(docker compose -f "$COMPOSE_FILE" ps -a --format '{{.Name}}' 2>/dev/null | grep -c 'api' || true)
if [ "$API_EXISTS" -gt 0 ]; then
  docker compose -f "$COMPOSE_FILE" start 2>/dev/null || docker compose -f "$COMPOSE_FILE" up -d 2>/dev/null
else
  docker compose -f "$COMPOSE_FILE" up -d 2>/dev/null
fi

# Esperar API ficar pronta (max 90s)
for i in $(seq 1 90); do
  if curl -4sf --max-time 2 http://127.0.0.1:3002/ >/dev/null 2>&1; then
    exit 0
  fi
  sleep 1
done

# Timeout - deixar o tool call tentar mesmo assim
exit 0
