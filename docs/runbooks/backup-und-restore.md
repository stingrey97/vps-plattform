# Backup und Restore

Jede Nacht um 02:30 Uhr (UTC) sichert der Server das Verzeichnis `/opt/stacks` verschlüsselt mit
restic in einen S3-Bucket in Stockholm (`eu-north-1`). Begründung: [ADR 0008](../adr/0008-backup-mit-restic-nach-s3.md).

## Was gesichert wird

Alles unter `/opt/stacks`: je Dienst die Compose-Datei, die Secrets und seine Daten.

- **Dateien eines Dienstes** gehören nach `/opt/stacks/<dienst>/data/`. Dann sind sie ohne
  weiteres Zutun im Backup.
- **Datenbanken** lassen sich im laufenden Betrieb nicht als Dateien kopieren. Ein Dienst mit
  Datenbank bringt deshalb ein Skript `/opt/stacks/<dienst>/backup-vorher` mit. Es läuft vor dem
  Sichern und schreibt einen Dump in den Ordner des Dienstes. Muster:
  [backup-vorher des Bots](../../ansible/roles/telegram_bot/templates/backup-vorher.sh.j2).
- **Nicht gesichert** werden Docker-Volumes außerhalb von `/opt/stacks`: die rohen Dateien der
  Datenbank (dafür gibt es den Dump) und die Zertifikate von Traefik (Let's Encrypt stellt sie
  neu aus). Ein Ordner mit einer Datei `.nobackup` wird ebenfalls ausgelassen.

Aufbewahrt werden 7 tägliche, 4 wöchentliche und 6 monatliche Stände.

## Nachsehen, ob das Backup läuft

```bash
ssh vps sudo stack-restic snapshots
```

```bash
ssh vps systemctl status stack-backup.service
```

Ein Backup sofort auslösen:

```bash
ssh vps sudo stack-backup
```

## Meldung, wenn das Backup ausfällt

Das Backup meldet Beginn und Ergebnis an einen Wächter außerhalb des Servers
([healthchecks.io](https://healthchecks.io)). Der Wächter benachrichtigt per E-Mail, wenn

- das Backup einen Fehler meldet, oder
- die Meldung ausbleibt, etwa weil der Zeitplan nicht läuft oder der Server aus ist.

Die Adresse, an die gemeldet wird, steht verschlüsselt in `ansible/secrets.sops.yaml`
(`backup_ping_url`); eintragen mit
[scripts/waechter-eintragen.sh](../../scripts/waechter-eintragen.sh) (Aufruf mit `backup`). Ist der
Wächter nicht erreichbar, läuft das Backup trotzdem durch.

Nach einem Alarm zuerst ins Protokoll sehen:

```bash
ssh vps sudo journalctl -u stack-backup.service -n 50
```

## Datenbank des Bots zurückspielen

**Geprobt am 15.12.2026:** Der Dump des Backups vom selben Tag kam aus dem echten Bucket und
wurde in der Test-VM in eine vollständig leere Datenbank eingespielt, mit genau den Befehlen
unten und dem Test-Inventar. Alle drei Tabellen stimmten mit den Prüfsummen aus dem Backup
überein, 365 Tapes, die Anmeldung als Benutzer des Bots funktionierte.

Alle Befehle auf dem Mac, im Ordner `ansible/`.

1. Den Dump aus dem letzten Backup auf dem Server auspacken und auf den Mac holen:

   ```bash
   ssh vps 'T=$(sudo mktemp -d /root/restore.XXXXXX) && sudo stack-restic restore latest --target "$T" --include /opt/stacks/telegram-bot/backup >&2 && sudo tar -C "$T/opt/stacks/telegram-bot/backup" -cf - .; sudo find "$T" -delete' | (mkdir -p ../backups/restore && tar -xf - -C ../backups/restore)
   ```

   Die ausgepackte Kopie auf dem Server entfernt der Befehl am Ende wieder. Der Ordner
   `backups/` auf dem Mac bleibt außerhalb von git.

2. Einspielen. Das Playbook hält den Bot an, lädt den Dump, vergleicht die Prüfsummen jeder
   Tabelle mit denen aus dem Backup und startet den Bot wieder:

   ```bash
   ansible-playbook -i inventory/production.yml bot-restore.yml -e backup_dir=../backups/restore -e force=true
   ```

   `force=true` überschreibt die vorhandene Datenbank. Ohne den Schalter bricht das Playbook ab,
   sobald die Datenbank Tabellen enthält.

Ein älterer Stand: in Schritt 1 statt `latest` die ID aus `stack-restic snapshots` einsetzen.

## Nach einem Verlust des Servers

Der ganze Ablauf steht unter [Server neu aufbauen](server-neu-aufbauen.md). In Kürze:

1. Server neu aufbauen: `bootstrap.yml`, dann `site.yml`. Der Bot startet dabei nicht, solange
   `-e '{"telegram_bot_enabled": false}'` gesetzt ist.
2. Die Datenbank wie oben zurückspielen.
3. `site.yml` ohne den Schalter laufen lassen.

Die Compose-Dateien und Secrets kommen aus diesem Repository, nicht aus dem Backup. Das Backup
braucht man nur für die Daten.

## Was man dafür braucht

- **Kennwort des Repositorys:** steht verschlüsselt in `ansible/secrets.sops.yaml` und zusätzlich
  im Passwort-Manager. Ohne das Kennwort ist kein Restore möglich.
- **Zugang zum Bucket:** steht ebenfalls in `ansible/secrets.sops.yaml`. Er lässt sich bei AWS
  jederzeit neu ausstellen.

## Einrichtung des Ziels bei AWS

Einmalig, in der AWS-Konsole. Angelegt am 13.12.2026:

| Was | Wo | Einstellung |
|---|---|---|
| Bucket `vps-backup-s3-bucket` | S3, Region Stockholm | öffentlicher Zugriff blockiert, Versioning aktiviert |
| Lebenszyklusregel `alte-versionen-entfernen` | Bucket, Reiter Verwaltung | ältere Versionen nach 30 Tagen löschen, abgelaufene Löschmarkierungen entfernen, abgebrochene Uploads nach 7 Tagen |
| Benutzer `vps-backup` | IAM | kein Zugang zur Konsole |
| Richtlinie `nur-backup-bucket` | am Benutzer, inline | auflisten, lesen, schreiben und löschen nur in diesem Bucket; kein `s3:DeleteObjectVersion` |
| Zugriffsschlüssel | am Benutzer | Anwendungsfall „Anwendung wird außerhalb von AWS ausgeführt“ |

Bucket-Name und Zugriffsschlüssel trägt
[scripts/backup-zugang-eintragen.sh](../../scripts/backup-zugang-eintragen.sh) verschlüsselt ein.
Danach `site.yml` mit `--tags telegram_bot,backup` laufen lassen.

Dasselbe als Skript für die AWS CloudShell:
[scripts/aws-backup-einrichten.sh](../../scripts/aws-backup-einrichten.sh). Es ist nicht gegen
AWS gelaufen.

Einen neuen Zugriffsschlüssel ausstellen: IAM, Benutzer `vps-backup`, Reiter
Sicherheitsanmeldeinformationen; den alten dort löschen, den neuen mit dem Skript eintragen und
`site.yml --tags backup` laufen lassen.

## Offen

- Das Ausgabenlimit bei AWS ist noch nicht gesetzt; es setzt den bezahlten Tarif voraus. Die
  Umstellung ist auf Mai 2027 verschoben. Sie muss vor Juni 2027 geschehen: Dann endet das
  Gratis-Konto, und AWS löscht die Daten 90 Tage später. Wird die Frist verpasst, scheitert
  das Backup, und der Wächter meldet es; laut AWS bringt die Umstellung innerhalb der 90 Tage
  den Zugriff zurück. Danach ein Backup von Hand anstoßen und prüfen.
