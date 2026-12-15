# Server neu aufbauen

Vom leeren Server zum laufenden Betrieb. Gebraucht wird die Anleitung, wenn der Server verloren
ist, wenn der Anbieter wechselt oder wenn ein Zustand nicht mehr vertrauenswürdig ist.

**Stand 14.12.2026:** Der Weg ist einmal echt gelaufen, am 13.12.2026, damals mit der Datenbank
aus der Sicherung des alten Servers. Das Zurückholen aus dem S3-Bucket in eine leere Datenbank
ist am 15.12.2026 in der Test-VM geprobt, siehe [Backup und Restore](backup-und-restore.md).

## Was nicht im Repository steht

Das Repository beschreibt den Server vollständig. Fünf Dinge liegen bewusst außerhalb:

| Was | Wo | Wofür |
|---|---|---|
| age-Schlüssel | Mac, `~/Library/Application Support/sops/age/keys.txt`, dazu eine Sicherungskopie | entschlüsselt `ansible/secrets.sops.yaml` |
| SSH-Schlüssel des Admins | Mac, `~/.ssh/id_ed25519_vps_2026`, Passphrase im Schlüsselbund | Anmeldung am Server |
| Root-Passwort | Passwort-Manager | Konsole des Anbieters, siehe [Notfallzugang](notfallzugang.md) |
| Kennwort des Backups | Passwort-Manager, zusätzlich verschlüsselt im Repository | Restore, falls der age-Schlüssel fehlt |
| Daten der Anwendungen | S3-Bucket, jede Nacht neu | Datenbank des Bots |

Ebenfalls außerhalb, aber von einem Neuaufbau nicht betroffen: die DNS-Einträge beim Anbieter,
Bucket und Zugang bei AWS, der Wächter bei healthchecks.io.

## Voraussetzungen auf dem Mac

```bash
brew install ansible sops age
```

In `~/.ssh/config` gibt es einen Eintrag `Host vps` mit Adresse, Benutzer `vterzenbach` und dem
Schlüssel. Die Adresse des Servers steht nur dort, nicht im Repository.

## Ablauf

Alle Befehle auf dem Mac im Ordner `ansible/`.

### 1. Server neu installieren

Im Kundenbereich des Anbieters Debian 13 installieren. Dabei den öffentlichen Teil des
SSH-Schlüssels hinterlegen und ein Root-Passwort vergeben, das sofort in den Passwort-Manager
kommt.

### 2. Host-Key prüfen

Der Server hat nach der Installation einen neuen Host-Key. Den alten Eintrag entfernen:

```bash
ssh-keygen -R "$(ssh -G vps | awk '/^hostname /{print $2}')"
```

An der Konsole des Anbieters als root anmelden und den Fingerabdruck anzeigen:

```bash
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

Dann vom Mac verbinden und den angezeigten Fingerabdruck damit vergleichen, bevor die Frage mit
`yes` beantwortet wird:

```bash
ssh root@vps true
```

### 3. Admin-Benutzer anlegen

```bash
ansible-playbook -i inventory/production.yml bootstrap.yml
```

Das läuft einmalig als root. Danach meldet sich nur noch `vterzenbach` an.

### 4. Server einrichten, noch ohne Bot

```bash
ansible-playbook -i inventory/production.yml site.yml -e '{"telegram_bot_enabled": false}'
```

Der Schalter hält den Bot zurück, solange seine Datenbank leer ist. Die Datenbank selbst startet.
Ab hier ist root per SSH ausgesperrt, die Firewall steht, Traefik holt Zertifikate.

### 5. Daten zurückholen

Die Datenbank des Bots kommt aus dem nächtlichen Backup:
[Backup und Restore, Abschnitt „Datenbank des Bots zurückspielen“](backup-und-restore.md#datenbank-des-bots-zurückspielen).

Dabei nicht `latest` verwenden, wenn seit Schritt 4 eine Nacht vergangen ist: Der neue Server
hat dann bereits ein Backup der leeren Datenbank geschrieben. In dem Fall die ID des letzten
Stands vor dem Verlust aus `stack-restic snapshots` einsetzen.

### 6. Bot starten

```bash
ansible-playbook -i inventory/production.yml site.yml
```

### 7. Prüfen

| Prüfung | Erwartung |
|---|---|
| Nachricht an den Bot | er antwortet, die bisherigen Daten sind da |
| `ssh vps sudo docker ps` | alle Container laufen, Traefik und MySQL sind `healthy` |
| `ssh root@vps` | wird abgewiesen |
| Portscan von außen | offen sind nur 22, 80 und 443 |
| zweiter Lauf von `site.yml` | `changed=0` |
| `ssh vps sudo stack-backup` | endet mit „Backup vollständig.“, der Wächter zeigt den Lauf |

HTTPS von außen prüft `openssl`, nicht das `curl` von macOS, siehe
[ADR 0010](../adr/0010-nur-quantensichere-tls-verbindungen.md):

```bash
openssl s_client -connect test.terzenbach.com:443 -servername test.terzenbach.com </dev/null 2>&1 | grep -E "Negotiated|Verify return"
```

### 8. Pipelines nachziehen

Der Host-Key ist neu. Jede Anwendung, die per Pipeline ausrollt, braucht ihn in ihrem
Repository neu als Secret `DEPLOY_KNOWN_HOSTS`, siehe [Vorlagen](../../vorlagen/README.md).
Die Anwendungen selbst kommen mit dem nächsten Lauf ihrer Pipeline zurück.

## Vorher proben

Derselbe Ablauf läuft in einer lokalen VM, ohne den echten Server zu berühren:
[Server-Setup mit Ansible, Abschnitt „Proben in der Test-VM“](../../ansible/README.md#proben-in-der-test-vm).

## Was dabei auffallen kann

- **Zertifikate:** Traefik fordert alle Zertifikate neu an. Let's Encrypt stellt dasselbe
  Zertifikat nur wenige Male je Woche aus. Wer mehrfach hintereinander neu aufbaut, läuft in
  diese Grenze.
- **Firewall des Anbieters:** Sie ist aus, es gilt allein die Firewall auf dem Server
  ([ADR 0002](../adr/0002-nur-host-firewall.md)). Bis Schritt 4 gilt außerdem die
  sshd-Einstellung des Anbieters, nicht die gehärtete. Die Schritte 1 bis 4 deshalb an einem
  Stück erledigen und ein langes, zufälliges Root-Passwort vergeben.
- **Fehlt der age-Schlüssel,** bricht Schritt 4 beim Entschlüsseln ab. Dann zuerst die
  Sicherungskopie einspielen. Gibt es keine mehr, sind alle Secrets neu zu erzeugen; die Daten
  im Backup bleiben mit dem Kennwort aus dem Passwort-Manager lesbar.
