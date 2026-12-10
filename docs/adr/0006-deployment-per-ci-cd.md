# 0006: Deployment nur per CI/CD über einen eingeschränkten Benutzer

Status: angenommen (10.12.2026)

## Kontext

Anwendungen sollen nicht mehr von Hand ausgerollt werden. Der Server hat eine CPU und wenig
Arbeitsspeicher, ein Build auf dem Server würde laufende Dienste ausbremsen. Die Pipeline braucht
einen Zugang zum Server, und dieser Zugang liegt als Secret bei GitHub.

## Entscheidung

- GitHub Actions baut das Image und legt es in die Registry von GitHub (GHCR).
- Danach meldet sich die Pipeline per SSH als Benutzer `deploy` an.
- Dem Schlüssel von `deploy` ist auf dem Server ein einziger Befehl fest zugeordnet: ein Skript,
  das einen benannten Stack aktualisiert. Eine Shell, Portweiterleitung oder sudo gibt es nicht.
- Das Skript prüft den Namen des Stacks gegen eine Liste, holt das neue Image und startet den
  Stack neu.
- Auf dem Server wird nie gebaut.

Betrachtete Alternative: **Der Server holt selbst ab** (Zeitplan oder Werkzeug wie Watchtower).
Dabei liegt kein Zugang bei GitHub. Dafür ist nicht erkennbar, wann eine Version ankommt, und die
Pipeline erfährt nicht, ob das Ausrollen geklappt hat.

## Folgen

- Ein Push genügt, um eine Anwendung auszurollen. Die Pipeline meldet Erfolg oder Fehler.
- Wird der Schlüssel bei GitHub gestohlen, kann der Angreifer nur bereits bekannte Stacks neu
  starten, aber keine Befehle auf dem Server ausführen.
- Der SSH-Port muss für GitHub erreichbar sein. Das ist er ohnehin, siehe
  [0003](0003-ssh-zugang.md).
- Die Compose-Dateien der Stacks liegen in diesem Repository und kommen über Ansible auf den
  Server. Die Pipeline einer Anwendung ändert nur, welche Version läuft.
