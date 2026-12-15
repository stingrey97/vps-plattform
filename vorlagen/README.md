# Vorlagen für Anwendungen

Wie eine Anwendung auf den Server kommt, ohne dass sich jemand anmeldet.
Begründung: [ADR 0006](../docs/adr/0006-deployment-per-ci-cd.md).

## Ablauf

1. Ein Push auf `main` startet den Workflow im Repository der Anwendung.
2. Der Workflow baut das Image und legt es in die Registry von GitHub (GHCR).
3. Er meldet sich per SSH als `deploy` an und übergibt Stack und Digest des Images.
4. Der Server holt genau dieses Image, startet den Stack und meldet das Ergebnis zurück.
   Wird die neue Version nicht gesund, läuft danach wieder die vorherige, und der Workflow
   schlägt fehl.

Was eine Anwendung dafür mitbringen muss, vom Healthcheck bis zum Umgang mit der Datenbank,
steht in den [Regeln für Anwendungen](regeln-fuer-anwendungen.md). Die Datei ist so geschrieben,
dass sie sich ins Repository der Anwendung mitgeben lässt.

Die Pipeline bestimmt nur, **welche Version** läuft. Aus welchem Repository das Image kommt und
wie der Stack aussieht, steht in diesem Repository und kommt über Ansible auf den Server.

## Eine neue Anwendung anschließen

In diesem Repository:

1. `stacks/<name>/compose.yaml.j2` anlegen. Muster: [stacks/whoami](../stacks/whoami/compose.yaml.j2).
2. Den Stack in `app_stacks` eintragen
   ([Einstellungen](../ansible/inventory/group_vars/all/main.yml)), mit Name, Image-Repository
   und Hostname.
3. `site.yml` mit `--tags deploy` laufen lassen.

Im Repository der Anwendung:

1. [deploy.yml](deploy.yml) nach `.github/workflows/deploy.yml` kopieren, `STACK` anpassen.
2. Ein Environment `production` anlegen mit:

   | Art | Name | Inhalt |
   |---|---|---|
   | Secret | `DEPLOY_SSH_KEY` | privater Schlüssel der Pipeline |
   | Secret | `DEPLOY_KNOWN_HOSTS` | Host-Key des Servers, Ausgabe von `ssh-keyscan -t ed25519 <host>`, mit der Konsole des Anbieters verglichen |
   | Variable | `DEPLOY_HOST` | Hostname des Servers |

3. Den öffentlichen Teil des Schlüssels in `deploy_ssh_public_keys` eintragen und `site.yml`
   mit `--tags deploy` laufen lassen.

Der Schlüssel der Pipeline wird eigens dafür erzeugt und hat keine Passphrase. Das ist
vertretbar, weil er auf dem Server nichts kann außer dem einen Befehl.

## Daten und Backup

Das nächtliche Backup sichert ganz `/opt/stacks`, ein neuer Stack ist also von selbst dabei.
Zwei Regeln dazu:

- Dateien, die erhalten bleiben sollen, liegen in `/opt/stacks/<name>/data/` und werden von dort
  in den Container eingebunden, nicht in einem Docker-Volume.
- Hat der Stack eine Datenbank, bringt er ein Skript `backup-vorher` mit, das vor dem Backup
  einen Dump schreibt. Siehe [Backup und Restore](../docs/runbooks/backup-und-restore.md).

## Rückweg

Im Reiter „Actions“ den Workflow von Hand starten und den Digest der früheren Version eintragen.
Er steht im Protokoll des damaligen Laufs und in der Paketliste des Repositorys.

## Offen

- Der Workflow selbst ist noch nicht gegen GitHub gelaufen. Die Serverseite ist in der Test-VM
  geprüft (`ansible/test/check.sh`).
- Private Images: Der Server braucht dann einen lesenden Zugang zur Registry. Öffentliche Images
  holt er ohne Anmeldung.
- Die Actions sind auf Hauptversionen festgelegt, nicht auf Commits.
- Der Versionsname aus Datum und Commit ist mit der Serverseite nur an einem fremden Image
  geprüft (`traefik/whoami`), noch nicht an einem Image aus diesem Workflow.
