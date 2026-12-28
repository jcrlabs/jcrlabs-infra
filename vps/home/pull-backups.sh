#!/usr/bin/env bash
# PC de casa (cron horario): trae los backups del VPS por Tailscale. Conserva 90 días en local.
set -euo pipefail
DEST="$HOME/jcrlabs/backups/vps"
mkdir -p "$DEST" && chmod 700 "$DEST"
rsync -a --timeout=120 -e "ssh -i $HOME/.ssh/jcrlabs-vps -o BatchMode=yes -o ConnectTimeout=20" \
  root@100.120.24.26:/var/backups/jcrlabs/daily/ root@100.120.24.26:/var/backups/jcrlabs/hourly/ "$DEST/"
find "$DEST" -mindepth 1 -maxdepth 1 -type d -mtime +90 -exec rm -rf {} +
echo "$(date '+%F %T') ok $(ls "$DEST" | wc -l) copias, último: $(ls "$DEST" | sort | tail -1)" >> "$DEST/pull.log"
