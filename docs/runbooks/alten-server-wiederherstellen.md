# Wiederherstellung des alten Serverzustands

Diese Anleitung stellt den Zustand aus einer Sicherung unter `backups/<Zeitstempel>/` wieder her.
Die Sicherung erzeugt `scripts/backup-vps.sh`.

**Stand 08.12.2026:** Die Bot-Datenbank wurde aus der Sicherung `2026-12-08_1345` probeweise
wiederhergestellt (Schritt 4, lokal in einem Wegwerf-Container). Struktur, Zeilenzahlen und
Prüfsummen aller drei Tabellen waren mit dem Live-Server identisch, die Anmeldung als
`tape_bot_user` funktionierte. Der Test lässt sich jederzeit wiederholen:

```bash
scripts/restore-test.sh
```

Nicht geprobt sind die Schritte 1 bis 3 und 6 auf einem frischen Server.

InfluCRM ist seit dem 08.12.2026 stillgelegt. Schritt 5 ist nur nötig, falls die Testinstanz
doch noch einmal gebraucht wird.

## Was liegt wo

| Ordner | Inhalt | Wofür |
|---|---|---|
| `00-systeminfo/` | 35 Textdateien: Pakete, Netz, Firewall, sshd, `docker inspect` | Nachschlagen, wie es war |
| `10-system/` | `/etc` (ohne Docker-Stacks), `/root`, `/usr/local` als tar | SSH-Host-Keys, `authorized_keys`, Systemkonfiguration |
| `20-docker-config/` | `/etc/docker/container` als tar und ausgepackt: Compose-Dateien, Traefik, `acme.json`, Secrets, `influcrm.jar` | Stacks wieder aufbauen |
| `30-datenbanken/mysql/` | `tape_bot_db.sql.gz`, `alle-datenbanken.sql.gz`, `kontrolle.txt` | Datenbank des Telegram-Bots |
| `30-datenbanken/h2/` | Volume `influcrm-test_daten` (bei gestopptem Container kopiert) | Daten von InfluCRM |
| `40-images/` | alle vier Images per `docker save` | exakt dieselben Images, unabhängig von Docker Hub |
| `50-logs/` | Container-Logs | Fehlersuche |
| `MANIFEST.sha256` | Prüfsummen aller Dateien | Integrität |

Bewusst nicht gesichert: das rohe Verzeichnis `mysql_data` (der logische Dump ersetzt es) und das
Swapfile (wird neu angelegt).

## Ablauf

Im Folgenden ist `B` der Sicherungsordner, zum Beispiel `B=backups/2026-12-08_1345`.

### 0. Sicherung prüfen

```bash
(cd "$B" && shasum -a 256 -c MANIFEST.sha256 | grep -v ': OK$')
```

Keine Ausgabe heißt: alles in Ordnung.

### 1. Grundsystem

Debian 13 installieren, Docker Engine samt Compose-Plugin installieren (vorher: Docker 29.10.1,
Compose v5.8.1), SSH-Zugang als `vps` in `~/.ssh/config` eintragen. Danach das Swapfile anlegen:

```bash
ssh vps 'fallocate -l 3G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile && echo "/swapfile none swap sw 0 0" >> /etc/fstab'
```

### 2. Systemkonfiguration (gezielt, nicht pauschal)

`etc.tar.gz` nicht komplett über ein frisches System entpacken. Einzelne Dateien herausholen,
etwa die SSH-Host-Keys, damit der Server denselben Fingerabdruck behält:

```bash
ssh vps 'tar -C / -xzf - --wildcards "etc/ssh/ssh_host_*" etc/ssh/sshd_config && systemctl restart ssh' < "$B/10-system/etc.tar.gz"
```

### 3. Docker-Stacks und Images

```bash
ssh vps 'mkdir -p /etc/docker && tar -C /etc/docker --numeric-owner -xzf -' < "$B/20-docker-config/container.tar.gz"
```

```bash
for f in "$B"/40-images/*.tar.gz; do gzip -dc "$f" | ssh vps 'docker load'; done
```

```bash
ssh vps 'docker network create proxy'
```

### 4. MySQL

Zuerst nur die Datenbank starten. Sie legt mit den Secrets aus Schritt 3 Benutzer und leere
Datenbank neu an. Danach den Dump einspielen und erst dann den Bot starten.

```bash
ssh vps 'cd /etc/docker/container/telegram-bot && docker compose up -d --wait mysql'
```

```bash
gzip -dc "$B/30-datenbanken/mysql/tape_bot_db.sql.gz" | ssh vps 'docker exec -i mysql-db sh -c "MYSQL_PWD=\$(cat /run/secrets/root_db_password) mysql -uroot"'
```

```bash
ssh vps 'cd /etc/docker/container/telegram-bot && docker compose up -d'
```

Kontrolle: Die Zeilenzahlen müssen zu `kontrolle.txt` passen (08.12.2026: tapes 359,
user_states 9, users 10).

`alle-datenbanken.sql.gz` enthält zusätzlich das Systemschema `mysql` mit Benutzern und Rechten.
Es wird nur gebraucht, wenn der Weg über die Secrets nicht funktioniert.

### 5. InfluCRM (H2)

Container und Volume anlegen, ohne zu starten, dann die Daten ins Volume legen:

```bash
ssh vps 'cd /etc/docker/container/influcrm-test && docker compose create --no-build'
```

```bash
ssh vps 'tar -C /var/lib/docker/volumes/influcrm-test_daten/_data --numeric-owner -xzf -' < "$B/30-datenbanken/h2/influcrm-test_daten.tar.gz"
```

```bash
ssh vps 'cd /etc/docker/container/influcrm-test && docker compose up -d --no-build'
```

### 6. Traefik

`acme.json` mit den vorhandenen Zertifikaten liegt nach Schritt 3 bereits an ihrem Platz
(Rechte 600). Das Zertifikat für test.terzenbach.com gilt bis 26.02.2027.

```bash
ssh vps 'cd /etc/docker/container/traefik && docker compose up -d'
```

### 7. Abschlusskontrolle

```bash
ssh vps 'docker ps --format "{{.Names}}: {{.Status}}"'
```

Erwartet: `traefik`, `influcrm-test`, `telegram-bot`, `mysql-db (healthy)`. Danach
https://test.terzenbach.com im Browser öffnen und dem Bot eine Nachricht schicken.

## Vor der Neuinstallation

Die Sicherung altert. Unmittelbar vor dem Löschen des Servers erneut ausführen:

```bash
scripts/backup-vps.sh
```
