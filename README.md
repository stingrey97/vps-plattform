# VPS als Plattform

Ein kleiner Debian-Server, der als Plattform für Portfolio, Demos, Testumgebungen und einen
Telegram-Bot dient. Der gesamte Aufbau liegt als Code und Dokumentation in diesem Repository:
Der Server lässt sich daraus neu aufbauen, und jede Entscheidung ist begründet.

**Status:** im Aufbau. Phase 6 von 8 (Deployweg für CI/CD), siehe [Fahrplan](docs/fahrplan.md).

## Überblick

![Zielarchitektur](docs/architektur/zielarchitektur.svg)

- **Ein Einstiegspunkt:** Traefik veröffentlicht als einziger Container Ports, ausschließlich HTTPS.
- **Eine Firewall:** nftables auf dem Server, alles zu außer SSH, HTTP und HTTPS.
- **Ein Stack je Anwendung:** eigenes Netz, eigene Datenbank, kein veröffentlichter Port.
- **Kein Deployment von Hand:** Die Pipeline baut das Image und rollt es über einen
  eingeschränkten Benutzer aus.
- **Backups außerhalb des Servers:** jede Nacht verschlüsselt nach AWS S3.
- **Server-Setup als Code:** Ansible, Secrets verschlüsselt mit SOPS.

## Aufbau des Repositorys

| Ordner | Inhalt |
|---|---|
| [`docs/fahrplan.md`](docs/fahrplan.md) | Phasen des Aufbaus mit prüfbaren Ergebnissen |
| [`docs/architektur/`](docs/architektur/) | Deployment-Diagramm (PlantUML) |
| [`docs/adr/`](docs/adr/) | Architekturentscheidungen mit Begründung |
| [`docs/runbooks/`](docs/runbooks/) | Anleitungen für den Betrieb |
| `ansible/` | Setup des Servers als Code |
| `stacks/` | Compose-Dateien der Anwendungen |
| `vorlagen/` | Workflow für GitHub Actions und Anleitung, um eine Anwendung anzuschließen |
| `scripts/` | Werkzeuge, etwa Sicherung und Probe-Restore |

## Rahmenbedingungen

1 vCPU, 1 GB RAM, 8 GiB Swap, Debian 13. Ausgelegt auf ein bis zwei gleichzeitige Nutzer.
