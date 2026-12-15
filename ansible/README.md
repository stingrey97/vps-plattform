# Server-Setup mit Ansible

Der vollständige Zustand des Servers als Code. Begründung: [ADR 0001](../docs/adr/0001-server-setup-mit-ansible.md).

## Aufbau

| Datei | Zweck |
|---|---|
| `bootstrap.yml` | einmalig auf einem frischen Server: legt als root den Admin-Benutzer an |
| `site.yml` | der gesamte Zustand, beliebig oft wiederholbar |
| `bot-restore.yml` | einmalig: spielt die Datenbank des Telegram-Bots aus einer Sicherung ein |
| `inventory/production.yml` | der echte Server |
| `inventory/test.yml` | die lokale Test-VM |
| `inventory/group_vars/all/main.yml` | alle Einstellungen |
| `secrets.sops.yaml` | Secrets, verschlüsselt mit SOPS und age |
| `roles/` | `base` (System, SSH), `firewall` (nftables), `docker`, `telegram_bot`, `traefik` (Stack edge), `deploy` (Deployweg und Anwendungs-Stacks), `adguard` (DNS-Filter, Stack dns), `backup` (nächtliches Backup nach S3), `zustand` (Selbstprüfung mit Meldung nach außen) |
| `test/vm.sh` | lokale Test-VM anlegen und löschen |
| `test/check.sh` | prüft die Test-VM von außen und innen, 72 Kriterien |

## Voraussetzungen auf dem Mac

```bash
brew install ansible sops age lima gitleaks
```

Der age-Schlüssel zum Entschlüsseln liegt unter
`~/Library/Application Support/sops/age/keys.txt`. Ohne ihn läuft `site.yml` nicht.

Nach dem Klonen einmalig den Commit-Hook einschalten. Er bricht einen Commit ab, in dem ein
Secret im Klartext steht:

```bash
git config core.hooksPath .githooks
```

## Neuaufbau des Servers

Alle Befehle im Ordner `ansible/`. Es gibt bewusst kein Standard-Inventar: Das Ziel steht bei
jedem Lauf dabei.
Der ganze Ablauf mit Vorbereitung und Prüfung steht im Runbook
[Server neu aufbauen](../docs/runbooks/server-neu-aufbauen.md).

```bash
ansible-playbook -i inventory/production.yml bootstrap.yml
```

```bash
ansible-playbook -i inventory/production.yml site.yml
```

```bash
ansible-playbook -i inventory/production.yml bot-restore.yml -e backup_dir=../backups/<Zeitstempel>
```

`bootstrap.yml` läuft nur einmal: `site.yml` sperrt danach die Anmeldung als root.

## Proben in der Test-VM

```bash
test/vm.sh up
```

Danach dieselben drei Befehle mit `-i inventory/test.yml`, zum Schluss die Prüfung:

```bash
test/check.sh
```
 In der VM startet nur die Datenbank
des Bots, nicht der Bot selbst: Zwei Instanzen mit demselben Telegram-Token würden sich
gegenseitig die Nachrichten wegnehmen.

```bash
test/vm.sh down
```

## Dashboard von Traefik

```bash
ssh -L 8080:127.0.0.1:8080 vps
```

Danach im Browser `http://localhost:8080/dashboard/`.

## Secrets bearbeiten

```bash
sops secrets.sops.yaml
```

Der Befehl öffnet die entschlüsselte Datei im Editor und verschlüsselt beim Speichern wieder.
