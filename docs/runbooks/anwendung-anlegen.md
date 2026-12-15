# Anwendung anlegen

Eine neue Anwendung unter `<name>.terzenbach.com` auf den Server bringen. Danach rollt jeder
Push auf `main` im Repository der Anwendung von selbst aus.

**Stand 14.12.2026:** Die Serverseite ist in der Test-VM geprüft, mit dem Minimal-Dienst
`whoami` als Anwendung. Gegen GitHub ist der Weg noch nicht gelaufen; die erste echte Anwendung
ist zugleich der erste Test der Pipeline.

## Was die Anwendung mitbringen muss

- Ein `Dockerfile`. Gebaut wird in der Pipeline, nie auf dem Server.
- Alles Weitere steht in den
  [Regeln für Anwendungen](../../vorlagen/regeln-fuer-anwendungen.md).
- Sie antwortet im Container per HTTP auf einem festen Port. HTTPS, Zertifikat und
  Sicherheits-Header übernimmt Traefik.

## Ablauf

### 1. Name im DNS eintragen

Beim Anbieter der Domain eine Subdomain `<name>` anlegen, die auf den Server zeigt, mit
A- und AAAA-Eintrag. Jede Anwendung braucht einen eigenen Eintrag, siehe
[ADR 0009](../adr/0009-namensschema-und-dns.md). Prüfen:

```bash
dig +short <name>.terzenbach.com A <name>.terzenbach.com AAAA
```

### 2. Stack beschreiben

`stacks/<name>/compose.yaml.j2` anlegen, nach dem Muster
[stacks/whoami](../../stacks/whoami/compose.yaml.j2). Anzupassen sind der Name des Stacks, der
Name des Routers in den Labels und der Port der Anwendung.

Regeln, die für jeden Stack gelten:

- kein `ports:`. Erreichbar ist die Anwendung nur über das Netz `proxy`.
- Eine Datenbank läuft im selben Stack in einem eigenen, internen Netz
  ([ADR 0007](../adr/0007-datenbank-je-anwendung.md)) und bringt ein Skript `backup-vorher` mit.
- Dateien, die bleiben sollen, liegen unter `/opt/stacks/<name>/data/`.

Die beiden letzten Punkte stehen ausführlich unter
[Vorlagen, Abschnitt „Daten und Backup“](../../vorlagen/README.md#daten-und-backup).

### 3. Stack freigeben

In [`ansible/inventory/production.yml`](../../ansible/inventory/production.yml) unter
`app_stacks` eintragen:

```yaml
app_stacks:
  - name: <name>
    image: ghcr.io/<konto>/<repository>
    host: <name>.terzenbach.com
```

`image` ist das Repository des Images ohne Version. Der Server holt Images für diesen Stack nur
von dort; welche Version läuft, bestimmt die Pipeline.

### 4. Schlüssel der Pipeline erzeugen

```bash
ssh-keygen -t ed25519 -N '' -C "deploy-<name>" -f ./deploy-<name>
```

Den Inhalt von `deploy-<name>.pub` in
[`ansible/inventory/group_vars/all/main.yml`](../../ansible/inventory/group_vars/all/main.yml)
unter `deploy_ssh_public_keys` eintragen. Der private Teil kommt in Schritt 6 zu GitHub und
wird danach auf dem Mac gelöscht.

### 5. Ausrollen

Im Ordner `ansible/`:

```bash
ansible-playbook -i inventory/production.yml site.yml --tags deploy
```

Der Server kennt den Stack jetzt, gestartet ist noch nichts: Das erste Image kommt mit dem
ersten Lauf der Pipeline.

### 6. Pipeline im Repository der Anwendung einrichten

Workflow, Secrets und Variablen:
[Vorlagen, Abschnitt „Eine neue Anwendung anschließen“](../../vorlagen/README.md#eine-neue-anwendung-anschließen).

### 7. Prüfen

Nach dem ersten Lauf der Pipeline:

```bash
ssh vps sudo docker compose --project-directory /opt/stacks/<name> ps
```

```bash
openssl s_client -connect <name>.terzenbach.com:443 -servername <name>.terzenbach.com </dev/null 2>&1 | grep -E "Negotiated|Verify return"
```

Im Browser `https://<name>.terzenbach.com` aufrufen. Das Zertifikat fordert Traefik an, sobald
der Stack läuft; das dauert einige Sekunden.

## Anwendung entfernen

1. Den Eintrag aus `app_stacks` nehmen und `site.yml --tags deploy` laufen lassen. Die Pipeline
   kann den Stack danach nicht mehr ausrollen.
2. Den Stack auf dem Server anhalten und sein Verzeichnis löschen. Das macht Ansible bewusst
   nicht von selbst, weil dort Daten liegen können:

   ```bash
   ssh vps sudo docker compose --project-directory /opt/stacks/<name> down
   ```

   Danach `/opt/stacks/<name>` von Hand entfernen. Im Backup bleibt der letzte Stand noch so
   lange, wie die Aufbewahrung reicht.
3. Den Schlüssel der Pipeline aus `deploy_ssh_public_keys` nehmen und den DNS-Eintrag löschen.

## Was dabei auffallen kann

- **Private Images:** Der Server holt Images ohne Anmeldung. Ein privates Paket bei GitHub
  schlägt deshalb fehl, bis der Server einen lesenden Zugang zur Registry bekommt. Das ist noch
  nicht gebaut.
- **Nicht jeder Client kommt durch:** Traefik nimmt nur TLS 1.3 mit quantensicherer
  Schlüsselaushandlung an ([ADR 0010](../adr/0010-nur-quantensichere-tls-verbindungen.md)).
  Das betrifft auch Dienste, die die Anwendung von außen aufrufen, etwa Webhooks.
