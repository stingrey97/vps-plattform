# 0006: Deployment nur per CI/CD über einen eingeschränkten Benutzer

Status: angenommen (10.12.2026)

## Kontext

Anwendungen sollen nicht mehr von Hand ausgerollt werden. Der Server hat eine CPU und wenig
Arbeitsspeicher, ein Build auf dem Server würde laufende Dienste ausbremsen. Die Pipeline braucht
einen Zugang zum Server, und dieser Zugang liegt als Secret bei GitHub.

## Entscheidung

- GitHub Actions baut das Image und legt es in die Registry von GitHub (GHCR).
- Danach meldet sich die Pipeline per SSH als Benutzer `deploy` an.
- Dem Benutzer `deploy` ist auf dem Server ein einziger Befehl fest zugeordnet: ein Skript, das
  einen benannten Stack aktualisiert. Eine Shell oder Portweiterleitung gibt es nicht. sudo
  erlaubt ihm genau dieses eine Skript, ohne Argumente, und nichts sonst.
- Die Pipeline übergibt zwei Angaben: den Namen des Stacks und den Digest des Images. Das Skript
  lässt nur diese Form zu und prüft den Namen gegen eine Liste.
- Aus welchem Repository das Image kommt, legt der Server je Stack fest. Die Pipeline kann also
  nur eine Version dieses einen Images wählen, kein fremdes Image einschleusen.
- Zur Übersicht hängt das Skript den Versionsnamen an, den das Image in seinem Label
  `org.opencontainers.image.version` trägt. `docker ps` zeigt dadurch Name und Version statt
  des Digests. Gestartet wird weiter genau der übergebene Digest (ergänzt am 15.12.2026).
- Wird die neue Version nicht gesund, startet das Skript wieder die vorherige und meldet einen
  Fehler.
- Auf dem Server wird nie gebaut.

Betrachtete Alternative: **Der Server holt selbst ab** (Zeitplan oder Werkzeug wie Watchtower).
Dabei liegt kein Zugang bei GitHub. Dafür ist nicht erkennbar, wann eine Version ankommt, und die
Pipeline erfährt nicht, ob das Ausrollen geklappt hat.

## Folgen

- Ein Push genügt, um eine Anwendung auszurollen. Die Pipeline meldet Erfolg oder Fehler.
- Wird der Schlüssel bei GitHub gestohlen, kann der Angreifer freigegebene Stacks auf eine
  andere Version desselben Images setzen, aber keine Befehle auf dem Server ausführen. Wer
  zusätzlich in die Registry schreiben kann, bringt darüber eigenen Code in den Container.
- Das Skript läuft als root, weil es Docker steuert. Seine Eingabeprüfung ist damit die Stelle,
  an der die Sicherheit des Deploywegs hängt. Sie ist kurz gehalten und getestet.
- Der SSH-Port muss für GitHub erreichbar sein. Das ist er ohnehin, siehe
  [0003](0003-ssh-zugang.md).
- Die Compose-Dateien der Stacks liegen in diesem Repository und kommen über Ansible auf den
  Server. Die Pipeline einer Anwendung ändert nur, welche Version läuft.
