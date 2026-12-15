# Alarme

Der Server meldet an zwei Checks bei [healthchecks.io](https://healthchecks.io). Schickt einer
davon eine E-Mail, steht hier, was sie bedeutet und was zuerst zu tun ist. Begründung:
[ADR 0011](../adr/0011-zustandspruefung-von-innen.md).

| Check | Meldet | Alarm, wenn |
|---|---|---|
| VPS-Backup | das nächtliche Backup, Beginn und Ergebnis | das Backup scheitert oder einen Tag lang ausbleibt |
| VPS-Zustand | die Zustandsprüfung, alle fünf Minuten | sie einen Mangel findet oder zehn Minuten lang ausbleibt |

Eine zweite E-Mail kommt, sobald der Check wieder in Ordnung ist.

Meldet die Zustandsprüfung den Container `dns-adguard-1`, lösen die eigenen Geräte keine Namen
mehr auf. Wie man den Filter am Gerät abschaltet, steht unter [DNS-Filter](dns-filter.md).

## Alarm von „VPS-Zustand“

Zuerst nachsehen, ob der Server erreichbar ist:

```bash
ssh vps sudo stack-zustand
```

**Der Befehl antwortet und nennt Mängel.** Dieselben Zeilen stehen bei healthchecks.io am
letzten Ereignis des Checks. Was sie bedeuten:

| Meldung | Erster Schritt |
|---|---|
| Container … läuft nicht / fehlt | `ssh vps sudo docker ps --all`, dann das Protokoll: `ssh vps sudo docker logs --tail 50 <name>`. Der saubere Zustand kommt mit `site.yml` zurück |
| Container … meldet sich als nicht gesund | Protokoll des Containers ansehen wie oben |
| Traefik beantwortet HTTPS nicht | `ssh vps sudo docker logs --tail 50 edge-traefik-1` |
| Die Platte ist zu … % belegt | `ssh vps sudo docker system df` zeigt, was Docker belegt; alte Images räumt `ssh vps sudo docker image prune` |
| Das Zertifikat für … läuft … ab | Traefik hat nicht verlängert. Im Protokoll von Traefik nach `acme` suchen. Gehört der Name zu keiner Anwendung mehr, ist der Alarm harmlos |
| Der Dienst … ist fehlgeschlagen | `ssh vps sudo systemctl status <dienst>` |
| Docker antwortet nicht | `ssh vps sudo systemctl status docker` |

**Der Befehl antwortet mit „Alles in Ordnung.“** Dann war es eine vorübergehende Störung, oder
das Lebenszeichen kam nicht beim Wächter an. Das Protokoll der letzten Läufe:

```bash
ssh vps sudo journalctl -u stack-zustand.service -n 30
```

**SSH antwortet nicht.** Der Server ist aus oder ohne Netz:
[Notfallzugang](notfallzugang.md).

## Alarm von „VPS-Backup“

Siehe [Backup und Restore, Abschnitt „Meldung, wenn das Backup ausfällt“](backup-und-restore.md#meldung-wenn-das-backup-ausfällt).

## Geplante Arbeiten

Ein Neustart des Servers oder einzelner Container löst keinen Alarm aus, solange er kürzer als
zehn Minuten dauert. Bei längeren Arbeiten den Check bei healthchecks.io vorher pausieren
(„Pause“ auf der Seite des Checks); das nächste Lebenszeichen schaltet ihn wieder ein.

## Adressen der Checks

Jeder Check hat eine eigene Adresse, an die der Server meldet. Sie stehen verschlüsselt in
`ansible/secrets.sops.yaml` und werden so eingetragen:

```bash
scripts/waechter-eintragen.sh zustand
```

```bash
scripts/waechter-eintragen.sh backup
```

Danach `site.yml` mit `--tags zustand` oder `--tags backup` laufen lassen.

Einstellungen bei healthchecks.io:

| Check | Schedule | Period | Grace Time |
|---|---|---|---|
| VPS-Backup | Simple | 1 day | 3 hours |
| VPS-Zustand | Simple | 5 minutes | 5 minutes |
