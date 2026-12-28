# VPS jcr-vps-1

Servimos **edgarbarber** y **electroteca** desde un VPS (IONOS, UE) con Docker Compose + Caddy, fuera del clúster de casa.
DNS directo (registros A sin proxy de Cloudflare) para que no les afecten los bloqueos de IPs de Cloudflare.

| Host | Servicio |
|---|---|
| edgarbarber.jcrlabs.net | barber-front (y `/api/*` → barber-back) |
| electroteca.jcrlabs.net | inventory-front |
| invent-back.jcrlabs.net | inventory-back |
| minio.jcrlabs.net | minio |

- IP pública `217.154.26.198`, Tailscale `100.120.24.26`. Todo en `/opt/jcrlabs`.
- Secretos en `/opt/jcrlabs/secrets/*.env` (solo en el VPS, ver `.env.example`).

## Automatización

- **Despliegue**: el CD de cada app, tras publicar la imagen y actualizar `values-prod.yaml`, ejecuta `ssh root@VPS "<servicio> <tag>"` con una clave cuyo comando forzado es `bin/deploy-ssh` → `bin/deploy.sh` (health check y rollback automático).
- **Reconcile** (cada minuto, `bin/reconcile.sh`): si `values-prod.yaml` de una app pide otro tag, lo despliega; si cambian `vps/compose.yml` o `vps/Caddyfile` en `main`, los valida y aplica.
- **Backups** (cada hora, `bin/backup.sh`): dumps de Postgres + MinIO en `/var/backups/jcrlabs` (48 horarios + 30 diarios). El PC de casa los trae cada hora con `home/pull-backups.sh` (cron) a `~/jcrlabs/backups/vps`.
- **Alertas** por ntfy: `bin/watch.sh` (disco, contenedores, backups, reinicio pendiente), y dos vigilantes externos cada 5 min: `.github/workflows/uptime.yaml` y `home/uptime-check.sh` (cron del PC de casa; topic en `~/.secrets/ntfy-topic`).
- **autoheal** reinicia contenedores `unhealthy`; `restart: unless-stopped` cubre caídas y reinicios del VPS.

## Operación

```bash
ssh -i ~/.ssh/jcrlabs-vps root@217.154.26.198
cd /opt/jcrlabs && docker compose ps
tail -f /var/log/jcrlabs.log
bin/deploy.sh inventory-back v0.3.0      # despliegue manual
```

Restaurar un backup de Postgres:

```bash
docker exec -i jcrlabs-inventory-postgres-1 sh -c 'pg_restore -U "$POSTGRES_USER" -d inventory --clean --if-exists --no-owner' \
  < /var/backups/jcrlabs/latest/inventory.dump
```

Cambios en `compose.yml` o `Caddyfile`: commit a `main` y el reconcile los aplica en ≤1 min. Cambios en `bin/` o `systemd/`: copiarlos a mano (`scp`) — no se autoactualizan.

MinIO ya no publica imágenes comunitarias: la imagen se guarda en `/opt/jcrlabs/images/minio.tar` (`docker load -i`).
