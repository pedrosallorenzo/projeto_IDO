#!/usr/bin/env bash
# Gera tráfego realista na API de reservas para alimentar métricas e logs (live demo).

set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:8000}"
ROUNDS="${ROUNDS:-20}"
PAUSE="${PAUSE:-0.5}"
RUN_ID="$(date +%s)"

c201=0; c200=0; c400=0; c404=0; c409=0; c5xx=0; outros=0

contar() {
  case "$1" in
    200) c200=$((c200 + 1)) ;;
    201) c201=$((c201 + 1)) ;;
    400) c400=$((c400 + 1)) ;;
    404) c404=$((c404 + 1)) ;;
    409) c409=$((c409 + 1)) ;;
    5??) c5xx=$((c5xx + 1)) ;;
    *)   outros=$((outros + 1)) ;;
  esac
}

# Faz uma requisição no shell atual (sem subshell, para os contadores valerem).
# Resultado em: STATUS e CORPO
STATUS=""; CORPO=""
req() {
  local metodo="$1" rota="$2" dados="${3:-}"
  local resposta
  if [ -n "$dados" ]; then
    resposta="$(curl -s -w '\n%{http_code}' -X "$metodo" "$BASE_URL$rota" \
      -H 'Content-Type: application/json' -d "$dados")"
  else
    resposta="$(curl -s -w '\n%{http_code}' -X "$metodo" "$BASE_URL$rota")"
  fi
  STATUS="$(printf '%s' "$resposta" | tail -n 1)"
  CORPO="$(printf '%s' "$resposta" | sed '$d')"
  contar "$STATUS"
}

id_do_corpo() {
  printf '%s' "$CORPO" | python3 -c 'import sys,json; print(json.load(sys.stdin)["id"])'
}

# Data/hora futura portátil (macOS e Linux): dia N de jan/2027, hora H
horario() {
  printf '2027-01-%02dT%02d:00:00' "$1" "$2"
}

echo "==> Verificando API em $BASE_URL"
if ! curl -sf "$BASE_URL/" > /dev/null; then
  echo "ERRO: API não responde em $BASE_URL (rode: docker compose up -d)" >&2
  exit 1
fi

echo "==> Criando dados base da execução $RUN_ID"
req POST /usuarios "{\"nome\":\"Demo $RUN_ID\",\"email\":\"demo$RUN_ID@ido.dev\"}"
USUARIO_ID="$(id_do_corpo)"
req POST /salas "{\"nome\":\"Sala A $RUN_ID\",\"capacidade\":20,\"localizacao\":\"Bloco A\"}"
SALA_A="$(id_do_corpo)"
req POST /salas "{\"nome\":\"Sala B $RUN_ID\",\"capacidade\":8,\"localizacao\":\"Bloco B\"}"
SALA_B="$(id_do_corpo)"
echo "    usuario=$USUARIO_ID  salas=$SALA_A,$SALA_B"

echo "==> Gerando tráfego: $ROUNDS rodadas (pausa ${PAUSE}s)"
for rodada in $(seq 1 "$ROUNDS"); do
  dia=$(( (rodada - 1) / 10 + 1 ))
  hora=$(( (rodada - 1) % 10 + 8 ))
  inicio="$(horario "$dia" "$hora")"
  fim="$(horario "$dia" "$((hora + 1))")"
  if [ $((rodada % 2)) -eq 0 ]; then sala="$SALA_B"; else sala="$SALA_A"; fi

  reserva="{\"titulo\":\"Demo $rodada\",\"inicio\":\"$inicio\",\"fim\":\"$fim\",\"usuario_id\":$USUARIO_ID,\"sala_id\":$sala}"

  # 1) reserva válida -> 201
  req POST /reservas "$reserva"
  criada_status="$STATUS"; reserva_id=""
  if [ "$criada_status" = "201" ]; then reserva_id="$(id_do_corpo)"; fi
  # 2) mesma sala e horário -> 409 (conflito)
  req POST /reservas "$reserva"
  # 3) fim antes do início -> 400
  req POST /reservas "{\"titulo\":\"Invalida\",\"inicio\":\"$fim\",\"fim\":\"$inicio\",\"usuario_id\":$USUARIO_ID,\"sala_id\":$sala}"
  # 4) sala inexistente -> 404
  req POST /reservas "{\"titulo\":\"Sem sala\",\"inicio\":\"$inicio\",\"fim\":\"$fim\",\"usuario_id\":$USUARIO_ID,\"sala_id\":999999}"
  # 5) leituras -> 200
  req GET /reservas
  req GET /salas
  # 6) a cada 3 rodadas, cancela a reserva criada -> 200
  if [ $((rodada % 3)) -eq 0 ] && [ -n "$reserva_id" ]; then
    req DELETE "/reservas/$reserva_id"
  fi

  printf '\r    rodada %d/%d' "$rodada" "$ROUNDS"
  sleep "$PAUSE"
done

# cancelamento de reserva inexistente -> 404
req DELETE /reservas/999999

echo
echo "==> Resumo por status HTTP"
echo "    200 OK ........... $c200"
echo "    201 Created ...... $c201"
echo "    400 Bad Request .. $c400"
echo "    404 Not Found .... $c404"
echo "    409 Conflict ..... $c409"
echo "    5xx .............. $c5xx"
echo "    outros ........... $outros"

if [ "$c5xx" -gt 0 ]; then
  echo "ATENÇÃO: houve erros 5xx — verifique os logs no Grafana (Loki)." >&2
  exit 2
fi