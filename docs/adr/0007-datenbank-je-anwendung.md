# 0007: Eine Datenbank je Anwendung im eigenen Stack

Status: angenommen (10.12.2026)

## Kontext

Der Telegram-Bot braucht eine MySQL-Datenbank, weitere Anwendungen mit eigener Datenhaltung
werden folgen. Zur Wahl standen eine zentrale Datenbank für alle oder eine Datenbank je Anwendung.

## Entscheidung

Jede Anwendung bringt ihre Datenbank im eigenen Stack mit.

- Die Datenbank hängt nur an einem internen Netz des Stacks, ohne Internetzugang und ohne
  veröffentlichten Port.
- Zugangsdaten gelten für genau diese eine Datenbank.

## Folgen

- Version, Upgrade, Backup und Restore betreffen immer nur eine Anwendung.
- Ein Stack lässt sich vollständig entfernen, ohne Reste an anderer Stelle.
- Der Aufbau entspricht dem Grundsatz „eine Datenbank je Dienst“.
- Jede Datenbank-Instanz belegt eigenen Arbeitsspeicher. Mit mehreren Instanzen wird diese
  Entscheidung neu geprüft.
