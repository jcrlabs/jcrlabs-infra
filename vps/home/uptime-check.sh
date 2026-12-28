#!/usr/bin/env bash
# PC de casa (cron cada 5 min): segundo vigilante externo de las apps del VPS, además de
# .github/workflows/uptime.yaml (los cron de GitHub Actions se retrasan o se saltan a veces).
# Avisa por ntfy solo al cambiar de estado. Topic en ~/.secrets/ntfy-topic.
set -uo pipefail
STATE="$HOME/.cache/jcrlabs-uptime-state"
TOPIC=$(cat "$HOME/.secrets/ntfy-topic" 2>/dev/null) || exit 0

# Sin internet en casa no podemos juzgar al VPS.
curl -s -o /dev/null --max-time 10 https://1.1.1.1 || exit 0

fail=""
for u in https://edgarbarber.jcrlabs.net/ \
         https://edgarbarber.jcrlabs.net/api/v1/health \
         https://electroteca.jcrlabs.net/ \
         https://invent-back.jcrlabs.net/health \
         https://minio.jcrlabs.net/minio/health/live; do
  ok=0
  for _ in 1 2 3; do
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 "$u" || true)
    [ "$code" = 200 ] && { ok=1; break; }
    sleep 10
  done
  [ $ok = 1 ] || fail="$fail\n$u ($code)"
done

now=$([ -n "$fail" ] && echo down || echo up)
prev=$(cat "$STATE" 2>/dev/null || echo up)
echo "$now" > "$STATE"
[ "$now" = "$prev" ] && exit 0
if [ "$now" = down ]; then
  curl -fsS -H "Title: CAIDA: apps del VPS (vigilante de casa)" -H "Priority: urgent" -H "Tags: rotating_light" \
    -d "$(printf 'No responden:%b' "$fail")" "https://ntfy.sh/$TOPIC" >/dev/null
else
  curl -fsS -H "Title: Recuperado: apps del VPS (vigilante de casa)" -H "Tags: white_check_mark" \
    -d "Todas las apps responden otra vez." "https://ntfy.sh/$TOPIC" >/dev/null
fi
