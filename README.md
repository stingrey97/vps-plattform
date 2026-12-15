# VPS als Plattform

Ein kleiner Debian-Server, der als Plattform für Portfolio, Demos, Testumgebungen und einen
Telegram-Bot dient. Der gesamte Aufbau liegt als Code und Dokumentation in diesem Repository:
Der Server lässt sich daraus neu aufbauen, und jede Entscheidung ist begründet.

**Stand 15.12.2026:** Der Server läuft. Darauf sind der Einstiegspunkt Traefik, der Telegram-Bot
mit seiner Datenbank, ein DNS-Filter für die eigenen Geräte, das nächtliche Backup und eine
Zustandsprüfung. Portfolio und Demos kommen als Nächstes dazu, über den vorbereiteten Deployweg.

## Überblick

![Architektur](docs/architektur/zielarchitektur.svg)

Wie das Diagramm zu lesen ist, steht unter [docs/architektur](docs/architektur/README.md).

## Grundsätze

| Grundsatz | Umsetzung | Begründung |
|---|---|---|
| Der Server ist Code | Ansible beschreibt den gesamten Zustand; ein zweiter Lauf ändert nichts | [ADR 0001](docs/adr/0001-server-setup-mit-ansible.md) |
| Eine Firewall | nftables auf dem Server: alles zu außer SSH, HTTP und HTTPS, auch für Ports, die Docker veröffentlicht | [ADR 0002](docs/adr/0002-nur-host-firewall.md) |
| Zugang nur mit Schlüssel | kein Root-Login, keine Passwörter, Schlüsselaustausch nur quantensicher | [ADR 0003](docs/adr/0003-ssh-zugang.md) |
| Ein Einstiegspunkt | Traefik veröffentlicht als einziger Container Ports und sieht Docker nur lesend über einen Proxy | [ADR 0004](docs/adr/0004-traefik-als-edge-router.md) |
| Keine Secrets im Klartext | verschlüsselt im Repository mit SOPS und age, auf dem Server nur für root lesbar | [ADR 0005](docs/adr/0005-secrets-mit-sops-und-age.md) |
| Kein Deployment von Hand | Die Pipeline baut das Image; ein Benutzer, der genau einen Befehl ausführen kann, rollt es aus | [ADR 0006](docs/adr/0006-deployment-per-ci-cd.md) |
| Ein Stack je Anwendung | eigenes Netz, eigene Datenbank, kein veröffentlichter Port | [ADR 0007](docs/adr/0007-datenbank-je-anwendung.md) |
| Backups außerhalb des Servers | jede Nacht verschlüsselt nach AWS S3; ein Wächter meldet, wenn eines ausfällt | [ADR 0008](docs/adr/0008-backup-mit-restic-nach-s3.md) |
| Ausfälle fallen auf | alle fünf Minuten prüft der Server sich selbst und schickt ein Lebenszeichen nach außen; bleibt es aus, kommt eine E-Mail | [ADR 0011](docs/adr/0011-zustandspruefung-von-innen.md) |
| Ein Name je Anwendung | `<name>.terzenbach.com`, jeweils mit eigenem Zertifikat | [ADR 0009](docs/adr/0009-namensschema-und-dns.md) |
| Nur aktuelle Verschlüsselung | TLS 1.3 mit quantensicherer Schlüsselaushandlung; ältere Clients werden abgewiesen | [ADR 0010](docs/adr/0010-nur-quantensichere-tls-verbindungen.md) |
| Kein offener Dienst für Fremde | Der DNS-Filter antwortet nur über HTTPS und nur Geräten mit eigener Kennung; seine Oberfläche ist nicht öffentlich | [ADR 0012](docs/adr/0012-dns-filter-ueber-doh.md) |

## Wie geprüft wird

Der Aufbau ist in einer lokalen VM entstanden, die dem Server nachgebaut ist. Ein Skript prüft
sie von außen und innen gegen 73 Kriterien: von „root wird abgewiesen“ über „ein von Docker
veröffentlichter Port ist von außen nicht erreichbar“ bis „ein fehlgeschlagenes Backup wird
gemeldet“. Siehe [ansible/README.md](ansible/README.md) und [check.sh](ansible/test/check.sh).

Heute entscheidet das Risiko, wo eine Änderung zuerst läuft:

- **Zuerst in der VM:** alles an SSH und Firewall, weil ein Fehler dort aussperrt, und Umbauten
  an einer Datenbank, weil sie sich nicht einfach zurücknehmen lassen.
- **Direkt auf dem Server:** alles andere, etwa ein neuer Stack oder ein Update eines Images.
  Geprüft wird danach gezielt am laufenden System; zurück geht es über git und einen zweiten
  Lauf von Ansible.

Die Anleitungen nennen jeweils, was echt gelaufen ist und was nur geprobt wurde.

## Aufbau des Repositorys

| Ordner | Inhalt |
|---|---|
| [`docs/architektur/`](docs/architektur/) | Deployment-Diagramm (PlantUML) |
| [`docs/adr/`](docs/adr/) | Architekturentscheidungen mit Begründung und verworfenen Alternativen |
| [`docs/runbooks/`](docs/runbooks/) | Anleitungen: Server neu aufbauen, Anwendung anlegen, Backup und Restore, DNS-Filter, Alarme, Notfallzugang |
| [`docs/fahrplan.md`](docs/fahrplan.md) | Wie der Server entstanden ist: Phasen, Entscheidungen, Stand |
| [`ansible/`](ansible/) | Setup des Servers als Code, samt Test-VM und Prüfskript |
| [`stacks/`](stacks/) | Compose-Dateien der Anwendungen |
| [`vorlagen/`](vorlagen/) | Workflow für GitHub Actions, um eine Anwendung anzuschließen |
| [`scripts/`](scripts/) | Werkzeuge, etwa zum Eintragen von Zugängen und zum Anlegen der Geräte für den DNS-Filter |
| [`renovate.json`](renovate.json) | meldet neue Versionen der Container-Images als Pull Request |

## Was noch offen ist

- Der Deployweg ist auf der Serverseite geprüft, aber noch nicht mit einer echten Anwendung
  gegen GitHub gelaufen.
- Die Erreichbarkeit von außen wird nicht geprüft, nur der Zustand von innen. Die Prüfung von
  außen kommt mit der ersten Webseite.
- Der DNS-Filter ist auf einem iPhone und einem Mac erprobt. Die Rolle ist direkt auf dem Server entstanden
  und in der Test-VM nicht gelaufen; das Prüfskript kennt sie noch nicht.
- Über IPv6 ist der Server von außen nicht geprüft, nur von sich selbst aus: Der prüfende
  Rechner hat kein IPv6.
- MySQL läuft in Version 8.0 und wird mit der Überarbeitung des Bots angehoben.

## Rahmenbedingungen

1 vCPU, 1 GB RAM, 8 GiB Swap, Debian 13. Ausgelegt auf ein bis zwei gleichzeitige Nutzer.
