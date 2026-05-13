#!/bin/bash
# CLI para gerenciar o Firecrawl local.
# Uso: ./scripts/firecrawl.sh [start|stop|status|logs|test|reset|pull]

set -euo pipefail

COMPOSE_DIR="$(cd "$(dirname "$0")" && pwd)"
COMPOSE_FILE="$COMPOSE_DIR/docker-compose.yml"
STOP_PID_FILE="/tmp/firecrawl-autostop.pid"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m'

cancel_autostop() {
  if [ -f "$STOP_PID_FILE" ]; then
    kill "$(cat "$STOP_PID_FILE")" 2>/dev/null || true
    rm -f "$STOP_PID_FILE"
  fi
}

case "${1:-help}" in
  start)
    cancel_autostop
    echo -e "${BLUE}Subindo Firecrawl...${NC}"
    API_EXISTS=$(docker compose -f "$COMPOSE_FILE" ps -a --format '{{.Name}}' 2>/dev/null | grep -c 'api' || true)
    if [ "$API_EXISTS" -gt 0 ]; then
      docker compose -f "$COMPOSE_FILE" start 2>/dev/null || docker compose -f "$COMPOSE_FILE" up -d
    else
      docker compose -f "$COMPOSE_FILE" up -d
    fi
    echo -e "${YELLOW}Aguardando API...${NC}"
    for i in $(seq 1 90); do
      if curl -4sf --max-time 2 http://127.0.0.1:3002/ >/dev/null 2>&1; then
        echo -e "${GREEN}Firecrawl rodando em http://localhost:3002${NC}"
        exit 0
      fi
      sleep 1
    done
    echo -e "${RED}Timeout aguardando API${NC}"
    exit 1
    ;;

  stop)
    cancel_autostop
    echo -e "${BLUE}Parando Firecrawl...${NC}"
    docker compose -f "$COMPOSE_FILE" stop
    echo -e "${GREEN}Firecrawl parado. RAM liberada.${NC}"
    ;;

  status)
    if curl -4sf --max-time 1 http://127.0.0.1:3002/ >/dev/null 2>&1; then
      echo -e "${GREEN}Firecrawl: RODANDO${NC}"
      docker compose -f "$COMPOSE_FILE" ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}" 2>/dev/null
      echo ""
      echo -e "${BLUE}RAM em uso:${NC}"
      docker stats --no-stream --format "table {{.Name}}\t{{.MemUsage}}" $(docker compose -f "$COMPOSE_FILE" ps -q 2>/dev/null) 2>/dev/null
    else
      echo -e "${YELLOW}Firecrawl: PARADO${NC}"
    fi
    if [ -f "$STOP_PID_FILE" ]; then
      echo -e "${YELLOW}Auto-stop agendado (PID $(cat "$STOP_PID_FILE"))${NC}"
    fi
    ;;

  logs)
    docker compose -f "$COMPOSE_FILE" logs -f api --tail 50
    ;;

  test)
    echo -e "${BLUE}Testando /scrape em example.com...${NC}"
    RESULT=$(curl -s --max-time 20 \
      -X POST http://127.0.0.1:3002/v1/scrape \
      -H 'Content-Type: application/json' \
      -H 'Authorization: Bearer fc-local' \
      -d '{"url": "https://example.com", "formats": ["markdown"]}')
    SUCCESS=$(echo "$RESULT" | python3 -c "import json,sys; print(json.load(sys.stdin).get('success',''))" 2>/dev/null)
    if [ "$SUCCESS" = "True" ]; then
      CHARS=$(echo "$RESULT" | python3 -c "import json,sys; print(len(json.load(sys.stdin).get('data',{}).get('markdown','')))" 2>/dev/null)
      echo -e "${GREEN}OK - $CHARS chars de markdown${NC}"
    else
      echo -e "${RED}FALHOU${NC}"
      echo "$RESULT" | python3 -m json.tool 2>/dev/null || echo "$RESULT"
    fi
    ;;

  reset)
    cancel_autostop
    echo -e "${RED}Removendo tudo (containers + volumes)...${NC}"
    docker compose -f "$COMPOSE_FILE" down -v
    echo -e "${GREEN}Firecrawl resetado. Rode 'setup.sh' pra recriar.${NC}"
    ;;

  pull)
    echo -e "${BLUE}Atualizando imagens...${NC}"
    docker compose -f "$COMPOSE_FILE" pull
    echo -e "${GREEN}Imagens atualizadas.${NC}"
    ;;

  help|*)
    echo "Firecrawl Local - Gerenciador"
    echo ""
    echo "Uso: $(basename "$0") <comando>"
    echo ""
    echo "Comandos:"
    echo "  start   Sobe os containers"
    echo "  stop    Para os containers (libera RAM)"
    echo "  status  Mostra se ta rodando + RAM"
    echo "  logs    Logs do API (tail -f)"
    echo "  test    Testa scrape rapido"
    echo "  pull    Atualiza imagens Docker"
    echo "  reset   Remove tudo (containers + volumes)"
    echo ""
    echo "On-demand: os hooks do Claude Code sobem/param automaticamente."
    ;;
esac
