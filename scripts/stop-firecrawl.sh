#!/bin/bash
# PostToolUse hook: agenda auto-stop do Firecrawl Docker apos 10 minutos de inatividade.
# Cada chamada cancela o timer anterior e agenda um novo.

COMPOSE_DIR="$(cd "$(dirname "$0")" && pwd)"
COMPOSE_FILE="$COMPOSE_DIR/docker-compose.yml"
STOP_PID_FILE="/tmp/firecrawl-autostop.pid"
STOP_DELAY=600 # 10 minutos

# Cancelar stop anterior
if [ -f "$STOP_PID_FILE" ]; then
  kill "$(cat "$STOP_PID_FILE")" 2>/dev/null || true
  rm -f "$STOP_PID_FILE"
fi

# Agendar novo stop (background, desvinculado do processo pai)
nohup bash -c "sleep $STOP_DELAY && docker compose -f '$COMPOSE_FILE' stop >/dev/null 2>&1 && rm -f '$STOP_PID_FILE'" >/dev/null 2>&1 &
echo $! > "$STOP_PID_FILE"

exit 0
