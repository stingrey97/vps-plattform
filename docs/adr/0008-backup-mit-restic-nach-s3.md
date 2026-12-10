# 0008: Backups mit restic nach AWS S3

Status: angenommen (10.12.2026)

## Kontext

Die Datenbank des Telegram-Bots ist produktiv. Auf dem alten Server gab es kein automatisches
Backup, nur zwei von Hand gezogene Dumps. Ein Backup, das auf demselben Server liegt, hilft bei
dessen Verlust nicht.

## Entscheidung

Ein Zeitplan auf dem Server sichert jede Nacht die Datenbanken, `/opt/stacks` und die Volumes mit
restic in einen S3-Bucket bei AWS in der Region Frankfurt.

- restic verschlüsselt vor dem Hochladen. Bei AWS liegen nur verschlüsselte Blöcke.
- Der Schlüssel auf dem Server gehört einem eigenen IAM-Benutzer und erreicht nur diesen Bucket.
- Versionierung und Object Lock verhindern, dass gespeicherte Stände innerhalb einer Frist
  gelöscht oder überschrieben werden, auch mit dem Schlüssel vom Server.
- Aufbewahrt werden 7 tägliche, 4 wöchentliche und 6 monatliche Stände.
- Ein ausgefallenes Backup meldet sich.
- Der Restore wird regelmäßig geprobt.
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
