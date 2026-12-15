#!/usr/bin/env bash
#
# Prüft die Test-VM nach bootstrap.yml, site.yml und bot-restore.yml gegen die
# "Fertig, wenn"-Kriterien der Phasen 2 bis 6 aus docs/fahrplan.md, soweit sie sich
# ohne Internet-Erreichbarkeit prüfen lassen.
#
#   ansible/test/check.sh
#
# Legt für die Firewall-Prüfung kurz einen Testcontainer an (Port 8081) und rollt
# über den Deployweg den Stack whoami aus. Ende mit Status 0, wenn alle Prüfungen bestehen.

set -uo pipefail

KEY="$HOME/.lima/_config/user"
ADMIN=vterzenbach
VM_IP="$(limactl shell --workdir / vps-test ip -4 -o addr show lima0 | awk '{print $4}' | cut -d/ -f1)"
# Jede Prüfung mit "remote" nutzt dieselbe SSH-Verbindung: Die Firewall drosselt neue
# Verbindungen je Absender, und alle Prüfungen kommen vom selben.
SSH_NEU=(ssh -p 60022 -i "$KEY" -o IdentitiesOnly=yes -o UserKnownHostsFile=/dev/null
         -o StrictHostKeyChecking=no -o LogLevel=ERROR -o BatchMode=yes -o ConnectTimeout=8)
SSH=("${SSH_NEU[@]}" -o ControlMaster=auto -o ControlPersist=120 -o "ControlPath=$HOME/.lima/vps-test/check-%C")
trap '"${SSH[@]}" -O exit "$ADMIN@127.0.0.1" 2>/dev/null' EXIT

[[ -n "$VM_IP" ]] || { echo "Die Adresse der VM lässt sich nicht ermitteln. Läuft sie? (ansible/test/vm.sh up)" >&2; exit 2; }
echo "Test-VM: $VM_IP"

# Deployweg: Wegwerf-Schlüssel und Testdaten
DEPLOY=("${SSH_NEU[@]}" -i "$(cd "$(dirname "$0")" && pwd)/.deploy-key" deploy@127.0.0.1)
APP=whoami.test.internal
WHOAMI_ALT=sha256:200689790a0a0ea48ca45992e0450bc26ccab5307375b41c84dfc4f2475937ab   # v1.11.0
WHOAMI_NEU=sha256:c4717a8d1f0134a7444e24f881160e033991f23027c6c5a9a3f8fd22e70d1d44   # v1.12.0
GIBT_ES_NICHT=sha256:$(printf '0%.0s' {1..64})

fehler=0
ok()   { printf '  ok      %s\n' "$1"; }
bad()  { printf '  FEHLER  %s\n' "$1"; fehler=$((fehler + 1)); }
check() { if eval "$2" >/dev/null 2>&1; then ok "$1"; else bad "$1"; fi; }
remote() { "${SSH[@]}" "$ADMIN@127.0.0.1" sudo bash -c "$(printf '%q' "$1")"; }
offen() { nc -z -G 3 "$VM_IP" "$1" >/dev/null 2>&1; }
# HTTP-Status einer Anfrage an die VM; der Hostname wird auf ihre Adresse umgebogen.
# Die Anfrage geht von der VM selbst aus: Traefik nimmt nur quantensichere Schlüsselaushandlung
# an, und das curl von macOS beherrscht sie nicht.
status() { remote "curl -sk -m 8 -o /dev/null -w '%{http_code}' --resolve $APP:443:$VM_IP --resolve $APP:80:$VM_IP $1"; }
# Wartet, bis die Anwendung über HTTPS antwortet: Nach einem Neustart des Containers
# braucht Traefik ein paar Sekunden, bis es ihn wieder kennt.
antwortet() { local i; for i in {1..15}; do [[ "$(status "https://$APP/")" == 200 ]] && return 0; sleep 1; done; return 1; }
# Führt den Deployweg mit dem angegebenen Aufruf aus und liefert dessen Exit-Status.
deploy() { "${DEPLOY[@]}" "$@" >/dev/null 2>&1; echo $?; }

echo "SSH-Zugang"
check "Anmeldung als $ADMIN mit Schlüssel, sudo ohne Passwort" '[[ "$(remote "id -un")" == root ]]'
check "Anmeldung als root wird abgewiesen"                      '! "${SSH_NEU[@]}" root@127.0.0.1 true'
check "Anmeldung mit Passwort wird abgewiesen"                  '! "${SSH_NEU[@]}" -o PubkeyAuthentication=no -o PreferredAuthentications=password,keyboard-interactive "$ADMIN@127.0.0.1" true'
check "sshd: PermitRootLogin no"                                'remote "sshd -T" | grep -qx "permitrootlogin no"'
check "sshd: PasswordAuthentication no"                         'remote "sshd -T" | grep -qx "passwordauthentication no"'
# cloud-init legt die Datei bei jedem Start einer neuen VM-Instanz leer wieder an. Entscheidend
# ist, dass kein Schlüssel darin steht. Die Anmeldung als root verhindert ohnehin sshd.
check "Schlüsselaustausch ohne quantensicheres Verfahren wird abgewiesen" '! "${SSH_NEU[@]}" -o KexAlgorithms=curve25519-sha256 "$ADMIN@127.0.0.1" true'
check "Schlüsselaustausch älterer Clients (sntrup761) funktioniert" '"${SSH_NEU[@]}" -o KexAlgorithms=sntrup761x25519-sha512@openssh.com "$ADMIN@127.0.0.1" true'
check "root hat keinen Schlüssel"                               '! remote "test -s /root/.ssh/authorized_keys"'

echo "System"
check "Swapfile ist aktiv"                                      'remote "swapon --show=NAME --noheadings" | grep -qx /swapfile'
check "Swapfile steht in der fstab"                             'remote "grep -q ^/swapfile /etc/fstab"'
check "Automatische Sicherheitsupdates sind an"                 'remote "apt-config dump" | grep -q "APT::Periodic::Unattended-Upgrade \"1\""'
check "LLMNR ist abgeschaltet (Port 5355 lauscht nicht)"        '! remote "ss -tulnH" | grep -q ":5355 "'
check "Zeitabgleich läuft"                                      'remote "systemctl is-active systemd-timesyncd"'

echo "Firewall"
check "Eigene Tabelle hostfw ist geladen"                       'remote "nft list table inet hostfw"'
check "Regeln von Docker sind vorhanden"                        'remote "nft list tables" | grep -q "ip nat"'
remote "docker rm -f fw8081; docker run -d --name fw8081 -p 8081:80 traefik/whoami@$WHOAMI_NEU" >/dev/null 2>&1
check "Von außen: Port 22 ist offen"                            'offen 22'
check "Von außen: Ports 80 und 443 (Traefik) sind erreichbar"   'offen 80 && offen 443'
check "Testcontainer auf Port 8081 läuft und antwortet lokal"   'remote "curl -s -o /dev/null -m 5 http://127.0.0.1:8081/"'
check "Von außen: veröffentlichter Port 8081 ist NICHT erreichbar" '! offen 8081'
check "Von außen: MySQL 3306 ist nicht erreichbar"              '! offen 3306'
check "Firewall neu laden lässt Docker-Regeln stehen"           'remote "systemctl reload nftables && nft list tables" | grep -q "ip nat" && offen 80'
check "Firewall neu starten lässt Docker-Regeln stehen"         'remote "systemctl restart nftables && nft list tables" | grep -q "ip nat" && offen 80 && ! offen 8081'
remote "docker rm -f fw8081" >/dev/null 2>&1

echo "Docker und Bot-Stack"
check "Docker läuft"                                            'remote "systemctl is-active docker"'
check "Netz proxy existiert"                                    'remote "docker network inspect proxy"'
check "MySQL läuft und ist gesund"                              'remote "docker ps --filter name=telegram-bot-mysql --format {{.Status}}" | grep -q healthy'
check "MySQL veröffentlicht keinen Port"                        '[[ -z "$(remote "docker port telegram-bot-mysql-1")" ]]'
check "Netz bot-db hat keinen Weg ins Internet"                 '[[ "$(remote "docker network inspect bot-db --format {{.Internal}}")" == true ]]'
check "Secrets sind nur für root lesbar"                        '[[ "$(remote "stat -c %a%U /opt/stacks/telegram-bot/secrets/api_key")" == 600root ]]'
check "tape_bot_user kann sich anmelden und lesen"              'remote "cd /opt/stacks/telegram-bot && docker compose exec -T mysql sh -c '\''MYSQL_PWD=\$(cat /run/secrets/db_password) mysql -utape_bot_user -h127.0.0.1 -N -e \"select count(*) from tape_bot_db.tapes\"'\''" | grep -Eq "^[1-9][0-9]*$"'

echo "Traefik"
check "Traefik läuft und ist gesund"                            'remote "docker ps --filter name=edge-traefik --format {{.Status}}" | grep -q healthy'
check "HTTP leitet auf HTTPS um"                                '[[ "$(curl -s -m 8 -o /dev/null -w "%{http_code} %{redirect_url}" --resolve "$APP:80:$VM_IP" "http://$APP/pfad")" =~ ^30[18]\ https://$APP/pfad$ ]]'
check "Unbekannter Hostname liefert 404"                        '[[ "$(status "https://$VM_IP/")" == 404 ]]'
# Aus der VM heraus. Die Ablehnung soll nachweislich vom Server kommen, deshalb wird jeweils
# auf dessen Alarm geprüft.
tls() { remote "openssl s_client -connect 127.0.0.1:443 $1 </dev/null 2>&1"; }
check "TLS 1.3 mit quantensicherer Schlüsselaushandlung gelingt" '[[ "$(tls "-tls1_3 -groups X25519MLKEM768")" == *"Negotiated TLS1.3 group: X25519MLKEM768"*"New, TLSv1.3"* ]]'
check "Klassische Schlüsselaushandlung lehnt der Server ab"     '[[ "$(tls "-tls1_3 -groups X25519:P-256:P-384")" == *"alert handshake failure"* ]]'
check "TLS 1.2 lehnt der Server ab"                             '[[ "$(tls "-tls1_2")" == *"alert protocol version"* ]]'
check "Dashboard ist von außen nicht erreichbar"                '! offen 8080'
check "Dashboard antwortet auf dem Server (für den SSH-Tunnel)" '[[ "$(remote "curl -s -o /dev/null -m 5 -w %{http_code} http://127.0.0.1:8080/dashboard/")" == 200 ]]'
check "Socket-Proxy lässt Traefik lesen"                        'remote "docker exec edge-traefik-1 wget -q -O /dev/null http://socket-proxy:2375/containers/json"'
# Ein Update von Docker startet Socket und Daemon neu, der Socket ist danach eine neue Datei.
check "Socket-Proxy erreicht Docker auch nach einem Neustart von Docker" 'remote "systemctl restart docker.socket docker.service" && remote "docker exec edge-traefik-1 wget -q -O /dev/null http://socket-proxy:2375/containers/json"'
check "Socket-Proxy lässt Traefik nicht schreiben"              '! remote "docker exec edge-traefik-1 wget -q -O /dev/null --post-data=x http://socket-proxy:2375/containers/create"'
check "Netz des Socket-Proxys hat keinen Weg ins Internet"      '[[ "$(remote "docker network inspect edge-socket --format {{.Internal}}")" == true ]]'

echo "Deployweg"
check "deploy bekommt keine Shell (Befehl wird abgewiesen)"     '[[ "$(deploy id)" == 64 ]]'
check "deploy bekommt keine interaktive Sitzung"                '[[ "$("${DEPLOY[@]}" </dev/null >/dev/null 2>&1; echo $?)" == 64 ]]'
check "Angehängte Befehle werden abgewiesen"                    '[[ "$(deploy "whoami $WHOAMI_NEU; id")" == 64 ]]'
check "Nicht freigegebener Stack (edge) wird abgewiesen"        '[[ "$(deploy "edge $WHOAMI_NEU")" == 65 ]]'
check "sshd: fester Befehl, keine Weiterleitung, kein Terminal" '[[ "$(remote "sshd -T -C user=deploy,host=x,addr=127.0.0.1" | grep -cxE "forcecommand /usr/bin/sudo /usr/local/sbin/stack-deploy|allowtcpforwarding no|permittty no")" == 3 ]]'
check "Der feste Befehl gilt nicht für den Admin"               'remote "sshd -T -C user=$ADMIN,host=x,addr=127.0.0.1" | grep -qx "forcecommand none"'
check "sudo erlaubt deploy nichts außer dem Deploy-Skript"      '! remote "sudo -n -u deploy sudo -n /usr/bin/id" && remote "sudo -n -l -U deploy" | grep -q "NOPASSWD: /usr/local/sbin/stack-deploy \"\"$"'
check "Deployment einer Version gelingt"                        '[[ "$(deploy "whoami $WHOAMI_ALT")" == 0 ]]'
check "Anwendung antwortet über HTTPS unter ihrem Hostnamen"    'antwortet'
check "Antwort trägt die Sicherheits-Header"                    'remote "curl -skI -m 8 --resolve $APP:443:$VM_IP https://$APP/" | grep -qi "^strict-transport-security: max-age=31536000"'
check "Deployment der nächsten Version gelingt"                 '[[ "$(deploy "whoami $WHOAMI_NEU")" == 0 ]] && remote "docker inspect whoami-app-1 --format {{.Config.Image}}" | grep -q "$WHOAMI_NEU"'
check "Die Übersicht zeigt Name und Version statt des Digests"   'remote "docker ps --filter name=whoami-app-1 --format {{.Image}}" | grep -qxE "traefik/whoami:[A-Za-z0-9_.-]+"'
check "Unbekanntes Image wird abgewiesen, die Anwendung läuft weiter" '[[ "$(deploy "whoami $GIBT_ES_NICHT")" == 69 ]] && antwortet && remote "docker inspect whoami-app-1 --format {{.Config.Image}}" | grep -q "$WHOAMI_NEU"'
check "Rückweg: die vorherige Version lässt sich wieder ausrollen" '[[ "$(deploy "whoami $WHOAMI_ALT")" == 0 ]] && antwortet && remote "docker inspect whoami-app-1 --format {{.Config.Image}}" | grep -q "$WHOAMI_ALT"'
# Eine Version, die nicht gesund wird: Die Compose-Datei bekommt in der VM vorübergehend
# einen Healthcheck, der nie besteht.
remote 'cd /opt/stacks/whoami && cp -p compose.yaml /root/compose.sicher && sed -i "s|^    read_only: true|&\n    healthcheck: {test: [CMD, /gibt-es-nicht], interval: 2s, retries: 2}|" compose.yaml'
check "Wird die neue Version nicht gesund, gilt wieder die vorherige" '[[ "$(deploy "whoami $WHOAMI_NEU")" == 70 ]] && remote "cat /opt/stacks/whoami/.env" | grep -q "$WHOAMI_ALT"'
remote 'cd /opt/stacks/whoami && cp -p /root/compose.sicher compose.yaml && rm /root/compose.sicher && docker compose up --detach --wait' >/dev/null 2>&1
check "Die vorherige Version antwortet danach wieder"           'antwortet && remote "docker inspect whoami-app-1 --format {{.Config.Image}}" | grep -q "$WHOAMI_ALT"'
check "Alte Images werden aufgeräumt"                           '[[ "$(remote "docker images --quiet traefik/whoami" | sort -u | wc -l)" -le 1 ]]'

check "Automatische Updates erfassen auch Docker"                '[[ "$(remote "unattended-upgrade --dry-run --debug 2>&1 | grep -c \"Checking: docker-ce \\|Allowed origins are:.*origin=Docker,label=Docker CE\"")" -ge 1 ]]'

echo "Backup"
check "Zeitplan für das Backup läuft"                           'remote "systemctl is-active stack-backup.timer" | grep -qx active'
check "Zugang zum Backup-Ziel ist nur für root lesbar"          '[[ "$(remote "stat -c %a%U /etc/stack-backup/umgebung /etc/stack-backup/kennwort" | tr -d "\n")" == 600root600root ]]'
check "Die Test-VM meldet nicht an den echten Wächter"           'remote "grep -qx http://127.0.0.1:8099/probe /etc/stack-backup/melde-adresse"'
# Statt des Wächters lauscht in der VM ein kleiner Empfänger und notiert die Meldungen.
"${SSH[@]}" "$ADMIN@127.0.0.1" 'sudo tee /run/ping-probe.py >/dev/null' < "$(dirname "$0")/ping-probe.py"
remote 'truncate -s 0 /run/ping-probe.log 2>/dev/null; systemctl reset-failed ping-probe 2>/dev/null; systemd-run --quiet --unit ping-probe python3 /run/ping-probe.py && sleep 1'
check "Backup läuft durch"                                      'remote "stack-backup"'
check "Das Backup enthält Compose-Datei, Secrets und Dump"      '[[ "$(remote "stack-restic ls latest /opt/stacks/telegram-bot --recursive" | grep -cE "/(compose.yaml|secrets/api_key|backup/tape_bot_db.sql.gz|backup/kontrolle.txt)$")" == 4 ]]'
check "Der Dump aus dem Backup ist vollständig"                 'remote "stack-restic dump latest /opt/stacks/telegram-bot/backup/tape_bot_db.sql.gz | gzip -dc | tail -n 1" | grep -q "Dump completed"'
# Ein Stack, dessen Dump scheitert: Das Backup muss das melden, statt still weiterzulaufen.
remote 'mkdir -p /opt/stacks/kaputt && printf "#!/bin/sh\nexit 1\n" > /opt/stacks/kaputt/backup-vorher && chmod 750 /opt/stacks/kaputt/backup-vorher'
check "Scheitert ein Dump, meldet das Backup einen Fehler"      '! remote "stack-backup"'
remote 'rm /opt/stacks/kaputt/backup-vorher && rmdir /opt/stacks/kaputt'
check "Das Backup meldet Beginn und Erfolg an den Wächter"      '[[ "$(remote "head -n 2 /run/ping-probe.log" | tr "\n" " ")" == "/probe/start /probe/0 " ]]'
check "Ein gescheitertes Backup meldet den Fehler"              '[[ "$(remote "tail -n 2 /run/ping-probe.log" | tr "\n" " ")" == "/probe/start /probe/1 " ]]'

echo "Zustandsprüfung"
check "Zeitplan für die Zustandsprüfung läuft"                  'remote "systemctl is-active stack-zustand.timer" | grep -qx active'
check "Die Test-VM meldet den Zustand nicht an den echten Wächter" 'remote "grep -qx http://127.0.0.1:8099/zustand /etc/stack-zustand/melde-adresse"'
remote 'truncate -s 0 /run/ping-probe.log'
check "Ist alles in Ordnung, geht ein Lebenszeichen an den Wächter" 'remote "stack-zustand" && [[ "$(remote "tail -n 1 /run/ping-probe.log")" == /zustand ]]'
# Ein Container, der nicht läuft: Die Prüfung muss das als Fehler melden.
remote 'docker create --name zustand-probe "$(docker inspect edge-traefik-1 --format "{{.Config.Image}}")" >/dev/null'
check "Ein Container, der nicht läuft, wird als Fehler gemeldet" '! remote "STACK_ZUSTAND_PAUSE=1 stack-zustand" && [[ "$(remote "tail -n 1 /run/ping-probe.log")" == /zustand/fail ]]'
remote 'docker rm zustand-probe >/dev/null'
check "Danach ist wieder alles in Ordnung"                      'remote "stack-zustand"'
remote 'systemctl stop ping-probe'

echo
if (( fehler == 0 )); then echo "Alle Prüfungen bestanden."; else echo "$fehler Prüfung(en) fehlgeschlagen."; fi
exit $(( fehler > 0 ))
