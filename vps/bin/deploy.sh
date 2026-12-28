#!/usr/bin/env bash
# deploy.sh <servicio> <tag> — despliega una versión con health check y rollback automático.
set -euo pipefail
. /opt/jcrlabs/bin/lib.sh
cd "$ROOT"

svc=${1:-}; tag=${2:-}
var=$(svc_var "$svc")
[ -n "$var" ] || { echo "servicio no permitido: $svc"; exit 2; }
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "tag no válido: $tag"; exit 2; }

exec 9>/run/jcrlabs-deploy.lock
flock -w 600 9

prev=$(sed -n "s/^$var=//p" .env)
if [ "$prev" = "$tag" ]; then echo "$svc ya está en $tag"; exit 0; fi

healthy() {
  for _ in $(seq 1 30); do
    docker exec jcrlabs-caddy-1 wget -qO- -T 3 "http://$svc:$(svc_port "$svc")/health" >/dev/null 2>&1 && return 0
    sleep 2
  done
  return 1
}

log "deploy $svc $prev -> $tag"
if ! docker pull -q "ghcr.io/jcrlabs/$svc:$tag" >/dev/null; then
  log "deploy $svc: no se pudo descargar $tag"
  notify "Deploy fallido: $svc" "No se pudo descargar la imagen $tag. Sigue en $prev." high
  exit 1
fi

sed -i "s/^$var=.*/$var=$tag/" .env
docker compose up -d --no-deps "$svc" 2>&1 | grep -iv "^ container" || true

if healthy; then
  log "deploy $svc $tag OK"
  docker image prune -f >/dev/null 2>&1 || true
  exit 0
fi

log "deploy $svc $tag NO responde: rollback a $prev"
sed -i "s/^$var=.*/$var=$prev/" .env
docker compose up -d --no-deps "$svc" 2>&1 | grep -iv "^ container" || true
healthy && st="rollback OK, sigue en $prev" || st="ROLLBACK TAMBIÉN FALLA, revisar ya"
log "deploy $svc: $st"
notify "Deploy fallido: $svc $tag" "$tag no pasó el health check. $st." urgent
exit 1
