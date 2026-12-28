# Funciones comunes de los scripts del VPS.
ROOT=/opt/jcrlabs
STATE=/var/lib/jcrlabs
mkdir -p "$STATE"

log() { echo "$(date '+%F %T') $*" | tee -a /var/log/jcrlabs.log; }

# Aviso al móvil vía ntfy (topic en secrets/ntfy.env). Nunca hace fallar al script que lo llama.
notify() { # titulo mensaje [prioridad]
  local topic
  topic=$(sed -n 's/^NTFY_TOPIC=//p' "$ROOT/secrets/ntfy.env" 2>/dev/null)
  [ -n "$topic" ] || return 0
  curl -fsS -m 10 -H "Title: $1" -H "Priority: ${3:-default}" -H "Tags: jcr-vps-1" \
    -d "$2" "https://ntfy.sh/$topic" >/dev/null 2>&1 || true
}

# servicio -> variable de tag en .env y puerto de /health
svc_var()  { case $1 in barber-back) echo BARBER_BACK_TAG;; barber-front) echo BARBER_FRONT_TAG;;
                        inventory-back) echo INVENTORY_BACK_TAG;; inventory-front) echo INVENTORY_FRONT_TAG;; esac; }
svc_port() { case $1 in inventory-front) echo 80;; *) echo 8080;; esac; }
SERVICES="barber-back barber-front inventory-back inventory-front"
