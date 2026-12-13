# 0004: Traefik als einziger Einstiegspunkt, nur HTTPS

Status: angenommen (10.12.2026)

## Kontext

Auf einem Server mit einer IP-Adresse sollen mehrere Anwendungen unter eigenen Namen erreichbar
sein. Jede braucht ein Zertifikat, und neue Anwendungen sollen ohne Umbau am Server dazukommen.

## Entscheidung

Traefik ist der einzige Container, der Ports nach außen veröffentlicht (80 und 443).

- Port 80 leitet ausnahmslos auf HTTPS um.
- Zertifikate kommen automatisch von Let's Encrypt.
- Anwendungen melden sich über Labels an ihrem Container an. Ohne ausdrückliches Label wird
  nichts veröffentlicht.
- TLS, Zertifikat, Sicherheits-Header und HSTS hängen am Einstiegspunkt. Sie gelten für jede
  Anwendung, ohne dass diese etwas einbinden muss, und lassen sich nicht vergessen.
- Traefik liest die Docker-API nicht direkt, sondern über einen Socket-Proxy, der nur lesende
  Aufrufe durchlässt und in einem Netz ohne Internetzugang steht.
- Das Dashboard ist nicht öffentlich. Sein Port ist nur auf dem Server selbst gebunden und über
  einen SSH-Tunnel erreichbar.
- Die Version von Traefik ist fest eingetragen und wird bewusst angehoben.

## Folgen

- Der Socket-Proxy bindet nicht die Socket-Datei von Docker ein, sondern ein eigenes Verzeichnis,
  in dem der Socket zusätzlich liegt. Bei einem Update von Docker legt systemd den Socket neu an,
  und eine eingebundene Datei würde dann ins Leere zeigen.
- Eine neue Anwendung braucht drei Labels (einschalten, Hostname, Port), keine Änderung an
  Traefik selbst.
- Wer Traefik übernimmt, hat keinen schreibenden Zugriff auf Docker und damit nicht auf den Host.
- Der Socket-Proxy ist ein zusätzlicher Container, der mitgepflegt werden muss.
- Fällt Traefik aus, ist jede Web-Anwendung nicht erreichbar. Dienste ohne Web-Oberfläche, etwa
  der Telegram-Bot, laufen weiter.
