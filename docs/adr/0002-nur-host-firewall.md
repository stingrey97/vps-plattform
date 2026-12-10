# 0002: Nur die Host-Firewall, keine Provider-Firewall

Status: angenommen (10.12.2026)

## Kontext

Der Anbieter stellt eine Firewall vor dem Server bereit. Zusätzlich lässt sich auf dem Server
selbst filtern. Zwei Firewalls bedeuten zwei Stellen, an denen jede Portfreigabe gepflegt werden
muss, und nur eine davon lässt sich als Code im Repository führen.

## Entscheidung

Gefiltert wird ausschließlich auf dem Server mit nftables. Die Firewall des Anbieters wird
abgeschaltet, sobald die Host-Firewall von außen geprüft ist.

Regeln der Host-Firewall:

- Eingehend ist alles verworfen, außer SSH (22, mit Rate-Limit), HTTP (80), HTTPS (443) und ICMP.
- Dieselben Regeln gelten für IPv4 und IPv6.
- Von Docker veröffentlichte Ports laufen nicht durch die normale Eingangsregel. Für sie gibt es
  eigene Regeln, damit nur bewusst freigegebene Ports erreichbar sind.

## Folgen

- Eine einzige Stelle für alle Regeln, versioniert und beim Neuaufbau automatisch gesetzt.
- Der Schutz zieht bei einem Wechsel des Anbieters mit um.
- Es gibt keine zweite Schicht. Ein Fehler in den Regeln wirkt sofort. Deshalb endet jede Änderung
  an Firewall oder Docker mit einem Portscan von außen.
- Während einer Neuinstallation bleibt die Firewall des Anbieters an, bis nftables steht. Ein
  frisch installierter Server wäre sonst ungeschützt erreichbar.
- Sperrt eine Regel SSH aus, bleibt die Konsole im Kundenbereich des Anbieters als Notfallzugang.
