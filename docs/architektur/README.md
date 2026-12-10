# Zielarchitektur

![Zielarchitektur](zielarchitektur.svg)

Das Diagramm ist ein UML-Deployment-Diagramm, geschrieben in [PlantUML](https://plantuml.com).
Es zeigt, was auf dem Server läuft und über welche Schnittstellen die Teile miteinander und mit
dem Internet sprechen. Die Quelle ist `zielarchitektur.puml`, neu rendern mit:

```bash
plantuml -tsvg docs/architektur/zielarchitektur.puml
```

## Lesehilfe

- **Von oben nach unten** läuft der eingehende Verkehr: Internet, Firewall, dann entweder sshd
  oder Traefik.
- **Jeder blaue Rahmen** ist ein Stack, also eine Compose-Datei unter `stacks/`.
- **Der Stack `<anwendung>`** steht als Muster für alles, was später über die Pipeline kommt:
  Portfolio, Demos und die Testumgebung.
- **Gestrichelte Linien** sind Verbindungen, die der Server selbst nach außen aufbaut.

## Warum es so aussieht

Die Begründungen stehen in den [Architekturentscheidungen](../adr/README.md).

## Annahme

Der Telegram-Bot holt Nachrichten per Long Polling ab und braucht deshalb keinen eingehenden
Port. Dafür spricht, dass es auf dem alten Server keine Traefik-Route zu ihm gab. Geprüft wird
das beim Rework des Bots.
