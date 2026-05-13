#!/bin/bash
# Firecrawl Local - Instalador completo
# Verifica dependencias, baixa imagens, testa e configura tudo.
# Compativel com macOS (OrbStack ou Docker Desktop).

set -euo pipefail

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPTS_DIR="$PROJECT_DIR/scripts"
COMPOSE_FILE="$SCRIPTS_DIR/docker-compose.yml"

echo -e "${BOLD}${BLUE}"
echo "  _____ _                              _   "
echo " |  ___(_)_ __ ___  ___ _ __ __ ___  _| |  "
echo " | |_  | | '__/ _ \/ __| '__/ _\` \ \/ / |  "
echo " |  _| | | | |  __/ (__| | | (_| |>  <| |  "
echo " |_|   |_|_|  \___|\___|_|  \__,_/_/\_\_|  "
echo "                                 LOCAL      "
echo -e "${NC}"
echo -e "${BOLD}Firecrawl self-hosted via Docker — zero config, on-demand${NC}"
echo ""

ERRORS=0

# ─── 1. Verificar macOS ───────────────────────────────────────────────
echo -e "${BLUE}[1/7] Verificando sistema operacional...${NC}"
if [[ "$(uname)" != "Darwin" ]]; then
  echo -e "${RED}  Este projeto foi feito para macOS. Detectado: $(uname)${NC}"
  echo -e "${YELLOW}  Pode funcionar em Linux, mas os comandos 'open -a' nao existem.${NC}"
  echo -e "${YELLOW}  Continuando mesmo assim...${NC}"
else
  echo -e "${GREEN}  macOS detectado${NC}"
fi

# ─── 2. Verificar Docker runtime (OrbStack ou Docker Desktop) ────────
echo -e "${BLUE}[2/7] Verificando Docker runtime...${NC}"
HAS_ORBSTACK=false
HAS_DOCKER_DESKTOP=false

if [ -d "/Applications/OrbStack.app" ]; then
  HAS_ORBSTACK=true
fi
if [ -d "/Applications/Docker.app" ]; then
  HAS_DOCKER_DESKTOP=true
fi

if $HAS_ORBSTACK; then
  echo -e "${GREEN}  OrbStack encontrado${NC}"
elif $HAS_DOCKER_DESKTOP; then
  echo -e "${GREEN}  Docker Desktop encontrado${NC}"
else
  echo -e "${RED}  Nenhum Docker runtime encontrado!${NC}"
  echo ""
  echo -e "  Instale um dos dois:"
  echo -e "    ${BOLD}OrbStack (recomendado, mais leve):${NC} https://orbstack.dev"
  echo -e "    ${BOLD}Docker Desktop:${NC} https://docker.com/products/docker-desktop"
  echo ""
  echo -e "  Apos instalar, rode este script novamente."
  exit 1
fi

# ─── 3. Verificar se Docker esta rodando ─────────────────────────────
echo -e "${BLUE}[3/7] Verificando se Docker esta ativo...${NC}"
if ! docker info >/dev/null 2>&1; then
  echo -e "${YELLOW}  Docker nao esta rodando. Tentando abrir...${NC}"
  if $HAS_ORBSTACK; then
    open -a OrbStack
  elif $HAS_DOCKER_DESKTOP; then
    open -a Docker
  fi
  echo -e "${YELLOW}  Aguardando Docker iniciar (max 60s)...${NC}"
  for i in $(seq 1 60); do
    if docker info >/dev/null 2>&1; then
      break
    fi
    sleep 1
    if [ "$i" -eq 60 ]; then
      echo -e "${RED}  Timeout. Abra o Docker manualmente e rode o script de novo.${NC}"
      exit 1
    fi
  done
fi
echo -e "${GREEN}  Docker ativo${NC}"

# ─── 4. Verificar docker compose ─────────────────────────────────────
echo -e "${BLUE}[4/7] Verificando docker compose...${NC}"
if docker compose version >/dev/null 2>&1; then
  COMPOSE_VERSION=$(docker compose version --short 2>/dev/null || echo "unknown")
  echo -e "${GREEN}  docker compose v${COMPOSE_VERSION}${NC}"
else
  echo -e "${RED}  'docker compose' nao encontrado.${NC}"
  echo -e "${RED}  Atualize o Docker ou instale o plugin compose.${NC}"
  exit 1
fi

# ─── 5. Verificar dependencias extras ────────────────────────────────
echo -e "${BLUE}[5/7] Verificando dependencias...${NC}"

if command -v curl &>/dev/null; then
  echo -e "${GREEN}  curl OK${NC}"
else
  echo -e "${RED}  curl nao encontrado${NC}"
  ERRORS=$((ERRORS + 1))
fi

if command -v node &>/dev/null; then
  NODE_VERSION=$(node -v 2>/dev/null)
  echo -e "${GREEN}  Node.js ${NODE_VERSION}${NC}"
else
  echo -e "${YELLOW}  Node.js nao encontrado (necessario para MCP com Claude Code/Codex)${NC}"
  echo -e "${YELLOW}  O Firecrawl funciona sem Node, mas o MCP server nao.${NC}"
  echo -e "${YELLOW}  Instale: https://nodejs.org ou 'brew install node'${NC}"
fi

if command -v npx &>/dev/null; then
  echo -e "${GREEN}  npx OK${NC}"
else
  echo -e "${YELLOW}  npx nao encontrado (vem com Node.js)${NC}"
fi

if command -v python3 &>/dev/null; then
  echo -e "${GREEN}  python3 OK${NC}"
else
  echo -e "${YELLOW}  python3 nao encontrado (usado apenas no comando 'test')${NC}"
fi

if [ "$ERRORS" -gt 0 ]; then
  echo -e "${RED}  Erros criticos encontrados. Corrija e rode novamente.${NC}"
  exit 1
fi

# ─── 6. Tornar scripts executaveis ───────────────────────────────────
echo -e "${BLUE}[6/7] Preparando scripts...${NC}"
chmod +x "$SCRIPTS_DIR"/*.sh
echo -e "${GREEN}  Scripts marcados como executaveis${NC}"

# ─── 7. Pull + criar + testar + parar ───────────────────────────────
echo ""
echo -e "${BOLD}${BLUE}Baixando imagens Docker (~2-3 GB na primeira vez)...${NC}"
docker compose -f "$COMPOSE_FILE" pull

echo ""
echo -e "${BOLD}${BLUE}Criando containers...${NC}"
docker compose -f "$COMPOSE_FILE" up -d

echo -e "${YELLOW}Aguardando API ficar pronta (max 90s)...${NC}"
API_READY=false
for i in $(seq 1 90); do
  if curl -4sf --max-time 2 http://127.0.0.1:3002/ >/dev/null 2>&1; then
    API_READY=true
    echo -e "${GREEN}API pronta!${NC}"
    break
  fi
  sleep 1
done

if ! $API_READY; then
  echo -e "${RED}Timeout esperando a API. Verifique os logs:${NC}"
  echo -e "  docker compose -f $COMPOSE_FILE logs api"
  exit 1
fi

echo ""
echo -e "${BOLD}${BLUE}Testando scrape...${NC}"
RESULT=$(curl -s --max-time 30 \
  -X POST http://127.0.0.1:3002/v1/scrape \
  -H 'Content-Type: application/json' \
  -H 'Authorization: Bearer fc-local' \
  -d '{"url": "https://example.com", "formats": ["markdown"]}')
SUCCESS=$(echo "$RESULT" | python3 -c "import json,sys; print(json.load(sys.stdin).get('success',''))" 2>/dev/null || echo "")
if [ "$SUCCESS" = "True" ]; then
  CHARS=$(echo "$RESULT" | python3 -c "import json,sys; print(len(json.load(sys.stdin).get('data',{}).get('markdown','')))" 2>/dev/null)
  echo -e "${GREEN}Scrape OK! ($CHARS chars de markdown)${NC}"
else
  echo -e "${RED}Scrape falhou. Verifique os logs:${NC}"
  echo -e "  docker compose -f $COMPOSE_FILE logs api"
  echo -e "${YELLOW}Continuando instalacao...${NC}"
fi

echo ""
echo -e "${BOLD}${BLUE}Parando containers (modo on-demand)...${NC}"
docker compose -f "$COMPOSE_FILE" stop
echo -e "${GREEN}Containers parados. Vao subir automaticamente quando necessario.${NC}"

# ─── Resultado final ─────────────────────────────────────────────────
echo ""
echo -e "${BOLD}${GREEN}============================================${NC}"
echo -e "${BOLD}${GREEN}  Firecrawl Local instalado com sucesso!    ${NC}"
echo -e "${BOLD}${GREEN}============================================${NC}"
echo ""
echo -e "API: ${BOLD}http://localhost:3002${NC}"
echo -e "Key: ${BOLD}fc-local${NC}"
echo ""
echo -e "${BOLD}Comandos:${NC}"
echo -e "  ${BLUE}./scripts/firecrawl.sh start${NC}   — Sobe os containers"
echo -e "  ${BLUE}./scripts/firecrawl.sh stop${NC}    — Para (libera RAM)"
echo -e "  ${BLUE}./scripts/firecrawl.sh status${NC}  — Mostra se ta rodando"
echo -e "  ${BLUE}./scripts/firecrawl.sh test${NC}    — Testa scrape rapido"
echo -e "  ${BLUE}./scripts/firecrawl.sh logs${NC}    — Logs do API"
echo -e "  ${BLUE}./scripts/firecrawl.sh pull${NC}    — Atualiza imagens"
echo -e "  ${BLUE}./scripts/firecrawl.sh reset${NC}   — Remove tudo"
echo ""
echo -e "${BOLD}Proximo passo:${NC} configure a integracao com sua ferramenta."
echo -e "Veja o README.md para instrucoes de Claude Code, Codex, ou uso direto via curl."
