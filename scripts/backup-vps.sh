#!/usr/bin/env bash
#
# Vollsicherung des VPS nach backups/<Zeitstempel>/
#
#   scripts/backup-vps.sh              alles, inklusive Docker-Images (~1 GB)
#   scripts/backup-vps.sh --no-images  ohne Images (wenige Sekunden)
#
# Der SSH-Host kommt aus ~/.ssh/config ("vps"), abweichend: VPS_HOST=name scripts/backup-vps.sh
#
# MySQL wird im laufenden Betrieb per mysqldump (--single-transaction) gesichert und
# nicht angehalten. Das stillgelegte InfluCRM-Volume wird mitgesichert, solange es
# auf dem Server noch existiert; läuft der Container, wird er dafür kurz gestoppt.
#
# Das Backup enthält Secrets im Klartext (API-Key, DB-Passwörter, SSH-Host-Keys,
# acme.json). Der Ordner backups/ gehört deshalb nicht in ein Git-Repository.

set -euo pipefail

HOST="${VPS_HOST:-vps}"
WITH_IMAGES=1
[[ "${1:-}" == "--no-images" ]] && WITH_IMAGES=0

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/backups/$(date +%Y-%m-%d_%H%M)"
umask 077

remote() { ssh -o BatchMode=yes "$HOST" "$@"; }
log()    { printf '\n==> %s\n' "$*"; }

mkdir -p "$DEST"/{00-systeminfo,10-system,20-docker-config,30-datenbanken/mysql,30-datenbanken/h2,40-images,50-logs}
chmod 700 "$ROOT/backups"

# ---------------------------------------------------------------------------
log "Systeminformationen"
remote 'bash -s' <<'EOF' | tar -xzf - -C "$DEST/00-systeminfo"
set -u
d=$(mktemp -d); cd "$d"
run() { local f=$1; shift; "$@" >"$f" 2>&1 || true; }

run os-release.txt        cat /etc/os-release
run hostnamectl.txt       hostnamectl
run uname.txt             uname -a
run timedatectl.txt       timedatectl
run hardware.txt          bash -c 'nproc; echo; free -h; echo; lsblk; echo; df -hT'
run swap.txt              bash -c 'swapon --show; echo; sysctl vm.swappiness vm.vfs_cache_pressure; echo; ls -la /swapfile'
run fstab.txt             cat /etc/fstab
run sysctl-all.txt        sysctl -a
run netz-adressen.txt     ip addr
run netz-routen.txt       bash -c 'ip route; echo; ip -6 route'
run netz-dns.txt          resolvectl status
run netz-lauschende-ports.txt ss -tulnp
run firewall-nft.txt      nft list ruleset
run firewall-iptables.txt iptables-save
run firewall-ip6tables.txt ip6tables-save
run pakete-dpkg.txt       dpkg -l
run pakete-selections.txt dpkg --get-selections
run pakete-manuell.txt    apt-mark showmanual
run systemd-enabled.txt   systemctl list-unit-files --state=enabled --no-pager
run systemd-timer.txt     systemctl list-timers --all --no-pager
run systemd-running.txt   systemctl list-units --type=service --state=running --no-pager
run sshd-effektiv.txt     sshd -T
run crontab-root.txt      crontab -l

run docker-version.txt    docker version
run docker-info.txt       docker info
run docker-ps.txt         docker ps -a --no-trunc
run docker-images.txt     docker images --digests --no-trunc
run docker-netze.txt      docker network ls
run docker-volumes.txt    docker volume ls
run docker-compose-ls.txt docker compose ls -a
run docker-df.txt         docker system df -v
run docker-inspect-container.json bash -c 'docker inspect $(docker ps -aq)'
run docker-inspect-netze.json     bash -c 'docker network inspect $(docker network ls -q)'
run docker-inspect-volumes.json   bash -c 'docker volume inspect $(docker volume ls -q)'
run docker-inspect-images.json    bash -c 'docker image inspect $(docker images -q)'

tar -czf - .
cd /; rm -rf "$d"
EOF

# ---------------------------------------------------------------------------
log "Docker-Konfiguration (/etc/docker/container, ohne mysql_data)"
remote 'tar -C /etc/docker --numeric-owner --exclude=container/telegram-bot/mysql_data -czf - container' \
  > "$DEST/20-docker-config/container.tar.gz"
# zusätzlich ausgepackt, zum direkten Nachlesen
tar -xzf "$DEST/20-docker-config/container.tar.gz" -C "$DEST/20-docker-config"

# ---------------------------------------------------------------------------
log "MySQL: logischer Dump aller Datenbanken"
remote 'docker exec -i mysql-db sh -s' <<'EOF' | gzip > "$DEST/30-datenbanken/mysql/alle-datenbanken.sql.gz"
export MYSQL_PWD="$(cat /run/secrets/root_db_password)"
exec mysqldump -uroot --all-databases --single-transaction --routines --triggers --events --hex-blob --set-gtid-purged=OFF
EOF

log "MySQL: Dump nur tape_bot_db"
remote 'docker exec -i mysql-db sh -s' <<'EOF' | gzip > "$DEST/30-datenbanken/mysql/tape_bot_db.sql.gz"
export MYSQL_PWD="$(cat /run/secrets/root_db_password)"
exec mysqldump -uroot --databases tape_bot_db --single-transaction --routines --triggers --events --hex-blob --set-gtid-purged=OFF
EOF

log "MySQL: Zeilenzahlen, Benutzer, Version (zur Kontrolle nach einem Restore)"
remote 'docker exec -i mysql-db sh -s' <<'EOF' > "$DEST/30-datenbanken/mysql/kontrolle.txt"
export MYSQL_PWD="$(cat /run/secrets/root_db_password)"
echo "# Version"; mysql -uroot -N -e "select version()"
echo; echo "# Zeilen je Tabelle in tape_bot_db"
for t in $(mysql -uroot -N -e "select table_name from information_schema.tables where table_schema='tape_bot_db' order by 1"); do
  printf '%s\t' "$t"; mysql -uroot -N -e "select count(*) from tape_bot_db.\`$t\`"
done
echo; echo "# Prüfsummen (CHECKSUM TABLE)"
for t in $(mysql -uroot -N -e "select table_name from information_schema.tables where table_schema='tape_bot_db' order by 1"); do
  mysql -uroot -N -e "checksum table tape_bot_db.\`$t\`"
done
echo; echo "# Benutzer"; mysql -uroot -e "select user, host, plugin from mysql.user order by 1,2"
echo; echo "# Grants tape_bot_user"; mysql -uroot -N -e "show grants for 'tape_bot_user'@'%'"
EOF

# ---------------------------------------------------------------------------
if remote "docker volume inspect influcrm-test_daten" >/dev/null 2>&1; then
  log "H2 (InfluCRM, stillgelegt): Volume kopieren"
  remote 'bash -s' > "$DEST/30-datenbanken/h2/influcrm-test_daten.tar.gz" <<'EOF'
set -u
lief=$(docker ps -q -f name='^influcrm-test$')
[ -n "$lief" ] && docker stop -t 30 influcrm-test >/dev/null
tar -C /var/lib/docker/volumes/influcrm-test_daten/_data --numeric-owner -czf - .
rc=$?
[ -n "$lief" ] && docker start influcrm-test >/dev/null
exit $rc
EOF
else
  log "H2 (InfluCRM): Volume existiert nicht mehr, übersprungen"
  rmdir "$DEST/30-datenbanken/h2"
fi

# ---------------------------------------------------------------------------
log "System: /etc, /root, /usr/local"
remote 'tar -C / --numeric-owner --exclude=etc/docker/container -czf - etc'  > "$DEST/10-system/etc.tar.gz"
remote 'tar -C / --numeric-owner --exclude=root/.cache -czf - root'          > "$DEST/10-system/root-home.tar.gz"
remote 'tar -C / --numeric-owner -czf - usr/local'                           > "$DEST/10-system/usr-local.tar.gz"

# ---------------------------------------------------------------------------
log "Container-Logs"
for c in $(remote "docker ps -a --format '{{.Names}}'"); do
  remote "docker logs --timestamps '$c' 2>&1 | gzip" < /dev/null > "$DEST/50-logs/$c.log.gz"
done

# ---------------------------------------------------------------------------
if (( WITH_IMAGES )); then
  for img in $(remote "docker images --format '{{.Repository}}:{{.Tag}}'"); do
    log "Image $img"
    f="$(printf '%s' "$img" | tr '/:' '__').tar.gz"
    remote "set -o pipefail; docker save '$img' | gzip -3" < /dev/null > "$DEST/40-images/$f"
  done
else
  log "Images übersprungen (--no-images)"
  rmdir "$DEST/40-images"
fi

# ---------------------------------------------------------------------------
log "Prüfung"
find "$DEST" -name '*.gz' -not -path '*/20-docker-config/container/*' -print0 | while IFS= read -r -d '' f; do
  gzip -t "$f" || { echo "FEHLER: beschädigt: $f" >&2; exit 1; }
done
for f in alle-datenbanken tape_bot_db; do
  gzip -dc "$DEST/30-datenbanken/mysql/$f.sql.gz" | tail -n 1 | grep -q 'Dump completed' \
    || { echo "FEHLER: Dump $f unvollständig" >&2; exit 1; }
done
if [[ -f "$DEST/30-datenbanken/h2/influcrm-test_daten.tar.gz" ]]; then
  tar -tzf "$DEST/30-datenbanken/h2/influcrm-test_daten.tar.gz" | grep -q 'influcrm.mv.db' \
    || { echo "FEHLER: H2-Datei fehlt im Archiv" >&2; exit 1; }
fi

( cd "$DEST" && find . -type f ! -name MANIFEST.sha256 -print0 | sort -z | xargs -0 shasum -a 256 > MANIFEST.sha256 )

log "Fertig: $DEST"
du -sh "$DEST"/* | sed "s|$DEST/||"
