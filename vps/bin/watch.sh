#!/usr/bin/env bash
# Cada 5 min: avisa de lo que autoheal/restart no arreglan solos. Un aviso por problema (no repite hasta que se resuelve).
set -uo pipefail
. /opt/jcrlabs/bin/lib.sh
cd "$ROOT"

check() { # clave condición_de_fallo(0/1) titulo mensaje
  if [ "$2" = 1 ]; then
    [ -f "$STATE/alert-$1" ] && return 0
    touch "$STATE/alert-$1"; log "ALERTA $3: $4"; notify "$3" "$4" high
  elif [ -f "$STATE/alert-$1" ]; then
    rm -f "$STATE/alert-$1"; log "RESUELTO $3"; notify "Resuelto: $3" "Todo vuelve a estar bien." low
  fi
  return 0
}
is() { "$@" && echo 1 || echo 0; }

disk=$(df --output=pcent / | tail -1 | tr -dc 0-9)
check disk "$(is [ "$disk" -ge 85 ])" "Disco al $disk%" "El VPS se está quedando sin disco."

bad=$(docker compose ps -a --format '{{.Service}} {{.State}} {{.Health}}' | awk '$2!="running" || $3=="unhealthy"')
check containers "$(is [ -n "$bad" ])" "Contenedores con problemas" "$bad"

age=$(( $(date +%s) - $(stat -L -c %Y /var/backups/jcrlabs/latest 2>/dev/null || echo 0) ))
check backup "$(is [ "$age" -gt 7200 ])" "Backups parados" "No hay backup en las últimas 2 horas."

check reboot "$(is [ -f /var/run/reboot-required ])" "Reinicio pendiente" \
  "Actualizaciones que necesitan reinicio (~1 min sin servicio). En hora valle: ssh root@217.154.26.198 reboot"
