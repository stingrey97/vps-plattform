#!/usr/bin/env bash
#
# Probe-Restore der Bot-Datenbank aus einer Sicherung, lokal in einem Wegwerf-Container.
#
#   scripts/restore-test.sh                       neueste Sicherung
#   scripts/restore-test.sh backups/<Zeitstempel> bestimmte Sicherung
#
# Ablauf, genau wie in docs/runbooks/alten-server-wiederherstellen.md:
#   1. MySQL-Image aus der Sicherung laden (prüft nebenbei das Image-Backup)
#   2. leere Datenbank mit den gesicherten Secrets initialisieren
#   3. tape_bot_db.sql.gz einspielen
#   4. Struktur, Zeilenzahlen und Prüfsummen jeder Tabelle mit dem Live-Server vergleichen
#   5. Anmeldung als tape_bot_user testen (so verbindet sich der Bot)
#
# Braucht lokal ein laufendes Docker. Der Container veröffentlicht keinen Port und wird
# am Ende samt Daten gelöscht. Auf dem Server wird nur gelesen.

set -euo pipefail

HOST="${VPS_HOST:-vps}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
B="${1:-$(ls -d "$ROOT"/backups/*/ | tail -n 1)}"; B="$(cd "$B" && pwd)"
SECRETS="$B/20-docker-config/container/telegram-bot/secrets"
NAME="restore-test-$$"
DB=tape_bot_db

log() { printf '\n==> %s\n' "$*"; }
cleanup() { docker rm -fv "$NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT

local_sql() { docker exec -i "$NAME" sh -c 'MYSQL_PWD="$(cat /run/secrets/root_db_password)" exec mysql -uroot -h127.0.0.1 -N --default-character-set=utf8mb4'; }
live_sql()  { ssh -o BatchMode=yes "$HOST" 'docker exec -i mysql-db sh -c '\''MYSQL_PWD="$(cat /run/secrets/root_db_password)" exec mysql -uroot -N --default-character-set=utf8mb4'\'''; }

log "Sicherung: $B"
(cd "$B" && shasum -a 256 -c MANIFEST.sha256 | grep -v ': OK$' && { echo "FEHLER: Prüfsummen stimmen nicht" >&2; exit 1; } || echo "Prüfsummen in Ordnung")

log "MySQL-Image aus der Sicherung laden"
# Sicherungen mit --no-images enthalten kein Image, dann gilt das der neuesten Sicherung mit Images.
IMAGE="$B/40-images/mysql_8.0.tar.gz"
[[ -f "$IMAGE" ]] || IMAGE="$(ls "$ROOT"/backups/*/40-images/mysql_8.0.tar.gz 2>/dev/null | tail -n 1)"
[[ -n "$IMAGE" ]] || { echo "FEHLER: kein gesichertes MySQL-Image gefunden" >&2; exit 1; }
echo "Image: $IMAGE"
gzip -dc "$IMAGE" | docker load

log "Leere Datenbank mit den gesicherten Secrets starten"
docker run -d --name "$NAME" --platform linux/amd64 \
  -v "$SECRETS:/run/secrets:ro" \
  -e MYSQL_DATABASE="$DB" -e MYSQL_USER=tape_bot_user \
  -e MYSQL_PASSWORD_FILE=/run/secrets/db_password \
  -e MYSQL_ROOT_PASSWORD_FILE=/run/secrets/root_db_password \
  mysql:8.0 >/dev/null

n=0
until echo 'select 1' | local_sql >/dev/null 2>&1; do
  n=$((n+1)); (( n > 120 )) && { docker logs "$NAME" 2>&1 | tail -n 20; echo "FEHLER: MySQL startet nicht" >&2; exit 1; }
  sleep 2
done
echo "MySQL läuft: $(echo 'select version()' | local_sql)"

log "Dump einspielen"
gzip -dc "$B/30-datenbanken/mysql/$DB.sql.gz" | local_sql
echo "eingespielt"

log "Vergleich mit dem Live-Server"
TABLES="$(echo "select table_name from information_schema.tables where table_schema='$DB' order by 1" | local_sql)"
SQL="select 'tabellen', count(*) from information_schema.tables where table_schema='$DB';
select 'routinen', count(*) from information_schema.routines where routine_schema='$DB';
select 'trigger',  count(*) from information_schema.triggers where trigger_schema='$DB';
select 'events',   count(*) from information_schema.events   where event_schema='$DB';
select 'zeichensatz', default_character_set_name, default_collation_name from information_schema.schemata where schema_name='$DB';"
for t in $TABLES; do
  SQL+="
select 'zeilen', '$t', count(*) from $DB.\`$t\`;
checksum table $DB.\`$t\`;
show create table $DB.\`$t\`;"
done

echo "$SQL" | live_sql  > "/tmp/$NAME.live"
echo "$SQL" | local_sql > "/tmp/$NAME.restore"
grep -E "^(tabellen|routinen|trigger|events|zeichensatz|zeilen|$DB\.)" "/tmp/$NAME.restore"

RC=0
if diff "/tmp/$NAME.live" "/tmp/$NAME.restore" > "/tmp/$NAME.diff"; then
  echo; echo "IDENTISCH: Struktur, Zeilenzahlen und Prüfsummen aller Tabellen stimmen mit dem Live-Server überein."
else
  echo; echo "ABWEICHUNG zwischen Live-Server (<) und Restore (>):"
  cat "/tmp/$NAME.diff"
  echo "Hinweis: Hat der Bot seit der Sicherung geschrieben, ist eine Abweichung in Zeilenzahl und Prüfsumme normal."
  RC=2
fi
rm -f "/tmp/$NAME.live" "/tmp/$NAME.restore" "/tmp/$NAME.diff"

log "Anmeldung als tape_bot_user (wie der Bot)"
docker exec "$NAME" sh -c 'MYSQL_PWD="$(cat /run/secrets/db_password)" exec mysql -utape_bot_user -h127.0.0.1 -N -e "select concat(count(*), \" Zeilen in tapes lesbar\") from tape_bot_db.tapes"'

exit $RC
