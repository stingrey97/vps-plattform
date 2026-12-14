# 0008: Backups mit restic nach AWS S3

Status: angenommen (10.12.2026)

## Kontext

Die Datenbank des Telegram-Bots ist produktiv. Auf dem alten Server gab es kein automatisches
Backup, nur zwei von Hand gezogene Dumps. Ein Backup, das auf demselben Server liegt, hilft bei
dessen Verlust nicht.

## Entscheidung

Ein Zeitplan auf dem Server sichert jede Nacht das Verzeichnis `/opt/stacks` mit restic in einen
S3-Bucket bei AWS in der Region Stockholm (`eu-north-1`).

- Geplant war Frankfurt. Ein neues AWS-Konto ist seit 2026 ein „Projekt“ mit fester Region, die
  AWS aus dem Land der Kontaktadresse ableitet; für Deutschland ist das Stockholm. Frankfurt
  ginge nur über die „erweiterten Funktionen“, die sich nicht zurücknehmen lassen und das
  Ausgabenlimit dauerhaft abschalten. Das Limit ist hier mehr wert als die Region: Stockholm
  liegt in der EU, und die Daten sind schon auf dem Server verschlüsselt.

- Gesichert wird das ganze Verzeichnis, nicht eine Liste einzelner Dienste. Ein neuer Dienst ist
  damit ohne Änderung am Backup dabei, solange seine Daten in seinem Ordner liegen.
- Datenbanken lassen sich im laufenden Betrieb nicht als Dateien kopieren. Ein Dienst mit
  Datenbank bringt ein Skript `backup-vorher` mit, das vor dem Sichern einen Dump in seinen
  Ordner schreibt. Scheitert ein Dump, endet das Backup mit einem Fehler.

- restic verschlüsselt vor dem Hochladen. Bei AWS liegen nur verschlüsselte Blöcke.
- Der Schlüssel auf dem Server gehört einem eigenen IAM-Benutzer und erreicht nur diesen Bucket.
- Der Bucket ist versioniert, und der Schlüssel vom Server darf keine älteren Versionen
  entfernen. Gelöschte oder überschriebene Dateien bleiben 30 Tage erhalten, auch wenn jemand
  den Server übernimmt. Object Lock war zunächst vorgesehen und entfällt: Es schützt zusätzlich
  vor dem AWS-Konto selbst, und das Zusammenspiel mit restic ist hier nicht erprobt.
- Aufbewahrt werden 7 tägliche, 4 wöchentliche und 6 monatliche Stände.
- Ein ausgefallenes Backup meldet sich: Das Backup-Skript meldet Beginn und Ergebnis an einen
  Wächter außerhalb des Servers (healthchecks.io). Der benachrichtigt bei einem Fehler und auch
  dann, wenn die Meldung ausbleibt.
- Der Restore ist in der Test-VM geprobt und Teil von `ansible/test/check.sh`.
- Das AWS-Konto hat eine harte Kostengrenze je Projekt. Backup und Experimente liegen in
  getrennten Projekten.

Betrachtete Alternativen:

- **OneDrive:** Der Zugang auf dem Server gälte für das gesamte Konto, nicht nur für den
  Backup-Ordner.
- **Backblaze B2, Cloudflare R2:** gleichwertig und bei dieser Datenmenge dauerhaft kostenlos.
  Die Schnittstelle ist dieselbe, ein Wechsel ändert nur Adresse und Schlüssel.

## Folgen

- Fällt der Server aus oder wird er übernommen, bleiben die Backups erhalten und unverändert.
- Die Daten bleiben in der EU.
- Geht das restic-Kennwort verloren, ist kein Restore möglich. Es liegt deshalb zusätzlich
  außerhalb des Servers.
- Es entstehen laufende Kosten, erwartet werden wenige Cent im Monat.
