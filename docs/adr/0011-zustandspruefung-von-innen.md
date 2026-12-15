# 0011: Der Server prüft sich selbst und meldet nach außen

Status: angenommen (15.12.2026)

## Kontext

Bisher fiel nur ein ausgefallenes Backup auf, und das einmal am Tag
([0008](0008-backup-mit-restic-nach-s3.md)). Ein abgestürzter Bot oder ein Server ohne Netz
blieb unbemerkt, bis es jemand zufällig merkte.

Der übliche Weg ist ein Dienst, der die Seite von außen aufruft. Hier passt er schlecht:

- Der Telegram-Bot ist der wichtigste Dienst und hat keinen Eingang von außen, den man aufrufen
  könnte.
- Traefik nimmt nur quantensichere TLS-Verbindungen an
  ([0010](0010-nur-quantensichere-tls-verbindungen.md)). Ob ein Überwachungsdienst die
  beherrscht, ist offen.

## Entscheidung

Der Server prüft sich alle fünf Minuten selbst (`stack-zustand`) und schickt danach ein
Lebenszeichen an denselben Wächter, an den das Backup meldet (healthchecks.io), an einen eigenen
Check.

Geprüft wird:

- Die Container, die immer laufen müssen, laufen. Kein weiterer Container ist gestoppt oder
  meldet sich als nicht gesund.
- Traefik beantwortet HTTPS.
- Die Platte ist zu weniger als 90 % belegt.
- Kein Zertifikat läuft in weniger als 14 Tagen ab. Traefik verlängert 30 Tage vorher.
- Kein Dienst des Systems ist fehlgeschlagen.

Der Wächter benachrichtigt in zwei Fällen:

- **Das Lebenszeichen bleibt aus,** länger als zehn Minuten: Der Server ist aus, hat kein Netz,
  oder die Prüfung selbst läuft nicht mehr.
- **Die Prüfung meldet einen Mangel.** Sie wartet vorher zweimal eine Minute und prüft erneut,
  damit ein Container, der gerade neu startet, keinen Alarm auslöst. Der Befund geht als Text
  mit.

## Folgen

- Fällt der Server ganz aus, kommt die Nachricht trotzdem, weil sie vom Wächter ausgeht und
  nicht vom Server.
- **Nicht erkannt wird,** wenn der Server läuft, aber von außen nicht erreichbar ist, etwa nach
  einem Fehler im DNS oder in der Firewall für eingehende Verbindungen. Die Prüfung von außen
  kommt dazu, sobald eine Webseite online ist, die Besucher erreichen sollen.
- Ein Container, der ganz verschwindet, fällt nur auf, wenn er in `zustand_erwartete_container`
  steht. Ein neuer Dienst, der immer laufen soll, gehört dort eingetragen.
- Die Adresse des Checks ist ein Secret: Wer sie kennt, kann einen gesunden Server vortäuschen.
  Sie liegt verschlüsselt in `ansible/secrets.sops.yaml`.
- Was bei einer Nachricht zu tun ist, steht im Runbook [Alarme](../runbooks/alarme.md).

## Verworfene Alternativen

- **Prüfung von außen** (UptimeRobot und ähnliche): sieht den Bot nicht, siehe oben. Als
  Ergänzung später sinnvoll.
- **Eigene Überwachung auf dem Server** (Prometheus, Uptime Kuma): Fällt der Server aus, fällt
  die Überwachung mit aus. Für einen einzelnen kleinen Server außerdem zu viel Betrieb.
