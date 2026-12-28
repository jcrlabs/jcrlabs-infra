#!/usr/bin/env bash
# Cada hora: dumps de Postgres (barber, inventory) + datos de MinIO, verificados.
# Retención local: 48 copias horarias + 1 diaria durante 30 días. El PC de casa se los trae por Tailscale.
set -uo pipefail
. /opt/jcrlabs/bin/lib.sh

DIR=/var/backups/jcrlabs
NOW=$(date +%Y%m%d-%H%M)
OUT="$DIR/hourly/$NOW"
mkdir -p "$OUT" "$DIR/daily"
chmod 700 "$DIR"
fail=""

dump() { # contenedor db
  docker exec "jcrlabs-$1-1" sh -c "pg_dump -U \"\$POSTGRES_USER\" -Fc $2" > "$OUT/$2.dump" \
    && [ "$(docker exec -i "jcrlabs-$1-1" pg_restore -l < "$OUT/$2.dump" | grep -c 'TABLE DATA')" -gt 0 ] \
    || fail="$fail $2"
}
dump barber-postgres barber
dump inventory-postgres inventory

docker run --rm -v jcrlabs_minio_data:/data:ro alpine tar czf - -C /data . > "$OUT/minio.tgz" \
  && tar tzf "$OUT/minio.tgz" >/dev/null || fail="$fail minio"

chmod 600 "$OUT"/*
if [ -n "$fail" ]; then
  log "backup $NOW FALLIDO:$fail"
  notify "Backup fallido" "Fallaron:$fail ($NOW)" urgent
  exit 1
fi

# Primera copia del día -> daily
[ -d "$DIR/daily/${NOW%-*}" ] || cp -a "$OUT" "$DIR/daily/${NOW%-*}"
ls -1d "$DIR"/hourly/* | head -n -48 | xargs -r rm -rf
ls -1d "$DIR"/daily/*  | head -n -30 | xargs -r rm -rf
ln -sfn "$OUT" "$DIR/latest"
log "backup $NOW OK ($(du -sh "$OUT" | cut -f1))"
