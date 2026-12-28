#!/usr/bin/env bash
# Cada minuto: alinea el VPS con GitHub (red de seguridad por si el despliegue del CI no llegó).
#  - tag de cada app = deploy/helm/values-prod.yaml en main de su repo
#  - compose.yml y Caddyfile = vps/ en main de jcrlabs-infra
# git ls-remote + raw por SHA: sin límite de API y sin caché obsoleta.
set -uo pipefail
. /opt/jcrlabs/bin/lib.sh
cd "$ROOT"

head_sha() { git ls-remote "https://github.com/jcrlabs/$1.git" refs/heads/main 2>/dev/null | cut -f1; }
raw() { curl -fsS -m 20 "https://raw.githubusercontent.com/jcrlabs/$1/$2/$3"; }

# --- apps ---
for svc in $SERVICES; do
  sha=$(head_sha "$svc"); [ -n "$sha" ] || continue
  [ "$sha" = "$(cat "$STATE/sha-$svc" 2>/dev/null)" ] && continue
  tag=$(raw "$svc" "$sha" deploy/helm/values-prod.yaml | sed -nE 's/^\s*tag:\s*"?(v[0-9]+\.[0-9]+\.[0-9]+)"?.*/\1/p' | head -1)
  if [ -n "$tag" ] && [ "$tag" != "$(sed -n "s/^$(svc_var "$svc")=//p" .env)" ]; then
    log "reconcile: $svc pide $tag"
    "$ROOT/bin/deploy.sh" "$svc" "$tag" || true
  fi
  echo "$sha" > "$STATE/sha-$svc"
done

# --- infraestructura del stack ---
sha=$(head_sha jcrlabs-infra)
if [ -n "$sha" ] && [ "$sha" != "$(cat "$STATE/sha-infra" 2>/dev/null)" ]; then
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
  if raw jcrlabs-infra "$sha" vps/compose.yml > "$tmp/compose.yml" && raw jcrlabs-infra "$sha" vps/Caddyfile > "$tmp/Caddyfile"; then
    changed=0
    if ! cmp -s "$tmp/compose.yml" compose.yml; then
      ln -s "$ROOT/secrets" "$tmp/secrets"; cp .env "$tmp/.env"; ln -s "$ROOT/caddy" "$tmp/caddy"
      if docker compose --project-directory "$tmp" -f "$tmp/compose.yml" config -q 2>/dev/null; then
        cp compose.yml "$STATE/compose.yml.prev"; cp "$tmp/compose.yml" compose.yml; changed=1
        log "reconcile: compose.yml actualizado ($sha)"
      else
        log "reconcile: compose.yml de $sha NO válido, ignorado"; notify "compose.yml no válido" "Commit $sha de jcrlabs-infra ignorado." high
      fi
    fi
    if ! cmp -s "$tmp/Caddyfile" Caddyfile; then
      # Se valida dentro del Caddy en marcha (ya tiene el token cargado por compose).
      if docker cp "$tmp/Caddyfile" jcrlabs-caddy-1:/tmp/Caddyfile.check >/dev/null 2>&1 \
         && docker exec jcrlabs-caddy-1 caddy validate --config /tmp/Caddyfile.check >/dev/null 2>&1; then
        cat "$tmp/Caddyfile" > Caddyfile   # escritura in situ: el bind mount sigue el mismo inodo
        docker exec jcrlabs-caddy-1 caddy reload --config /etc/caddy/Caddyfile >/dev/null 2>&1 \
          && log "reconcile: Caddyfile recargado ($sha)" || notify "Caddy reload falló" "Revisar Caddyfile ($sha)." high
      else
        log "reconcile: Caddyfile de $sha NO válido, ignorado"; notify "Caddyfile no válido" "Commit $sha de jcrlabs-infra ignorado." high
      fi
    fi
    [ "$changed" = 1 ] && docker compose up -d 2>&1 | grep -iv "^ container" | grep -v "Running" || true
    echo "$sha" > "$STATE/sha-infra"
  fi
fi
