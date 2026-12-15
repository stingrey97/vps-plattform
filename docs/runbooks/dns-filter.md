# DNS-Filter

Der Server filtert für die eigenen Geräte Werbung und Tracking aus der Namensauflösung, auch
unterwegs. Begründung und Aufbau: [ADR 0012](../adr/0012-dns-filter-ueber-doh.md).

**Stand 15.12.2026:** Der Filter läuft auf dem Server. Vom Internet aus geprüft: Abfragen mit
Kennung werden beantwortet, Werbe- und Tracking-Adressen gesperrt, alles ohne gültige Kennung
und die Oberfläche liefern 404, die Begrenzung greift. Am selben Tag auf einem iPhone und einem
Mac (macOS 26.6) erprobt: Das Profil lässt sich installieren, die Abfragen kommen über die
quantensichere Verbindung an, und eine Werbe-Adresse wird gesperrt. Noch offen: In der Test-VM
ist die Rolle nicht gelaufen.

## Gerät anlegen

Auf dem Mac, im Repository:

```bash
scripts/adguard.sh anlegen iphone-vincent
```

```bash
cd ansible && ansible-playbook -i inventory/production.yml site.yml --tags adguard
```

Der erste Befehl erzeugt die Kennung des Geräts, trägt sie verschlüsselt in
`ansible/secrets.sops.yaml` ein und schreibt das Profil nach `profile/<name>.mobileconfig`. Der
zweite macht die Kennung auf dem Server bekannt. Das Einspielen startet den Filter neu, die
Namensauflösung der anderen Geräte stockt dabei für einige Sekunden.

Das Profil enthält die Kennung. Der Ordner `profile/` ist deshalb von git ausgenommen, und die
Datei gehört nicht in eine Cloud oder eine Nachricht. Sie lässt sich jederzeit neu schreiben mit
`scripts/adguard.sh profil <name>`.

## Profil auf das Gerät bringen

**iPhone und iPad:**

1. Die Datei per AirDrop vom Mac an das Gerät schicken.
2. Auf dem Gerät: Einstellungen, oben „Profil geladen“, dann „Installieren“ und den Code des
   Geräts eingeben. Die Warnung „nicht signiert“ ist richtig: Das Profil ist selbst erzeugt.

**Mac:**

1. Doppelklick auf die Datei.
2. Systemeinstellungen, „Geräteverwaltung“ (über die Suche zu finden), Doppelklick auf das
   Profil, installieren und mit dem Kennwort des Macs bestätigen. Das Profil gilt für das ganze
   Gerät, also für alle Benutzer.

Ab da gilt der Filter in jedem Netz, auch im Mobilfunk.

## Prüfen, ob der Filter wirkt

- Eine gewöhnliche Seite lädt.
- `https://doubleclick.net` lädt nicht. Safari meldet, die Adresse der Seite sei ungültig: Der
  Filter beantwortet gesperrte Namen mit der Adresse `0.0.0.0`. Meldet Safari stattdessen eine
  Inhaltssperre, war eine Erweiterung des Browsers schneller; „Ohne Inhaltsblocker erneut
  öffnen“ zeigt dann den Filter.
- Auf dem Mac im Terminal: `dscacheutil -q host -a name doubleclick.net` nennt `0.0.0.0`.
- In der Oberfläche erscheint das Gerät unter seinem Namen im Abfrageprotokoll.

## Das Abfrageprotokoll lesen

Ein Gerät fragt weit mehr ab, als man erwartet. Das ist normal:

- Zu jedem Namen kommen bis zu drei Abfragen: nach der IPv4-Adresse (`A`), nach der
  IPv6-Adresse (`AAAA`) und danach, welche Protokolle der Server spricht (`HTTPS`).
- Das Profil gilt für das ganze Gerät. Im Protokoll stehen deshalb auch App Store, Updates,
  Siri-Vorschläge und jede App, die im Hintergrund etwas nachlädt.
- Eine einzelne Webseite lädt von einem Dutzend fremder Adressen und mehr.

Ob eine Abfrage gesperrt wurde, sagt allein die Spalte „Status“.

## Filter am Gerät abschalten

Nötig, wenn der Server ausfällt: Dann löst das Gerät keine Namen mehr auf.

- **iPhone und iPad:** Einstellungen, Allgemein, „VPN, DNS und Geräteverwaltung“, DNS, dort
  „Automatisch“ wählen. Das Profil bleibt installiert und lässt sich an derselben Stelle wieder
  einschalten.
- **Mac:** Systemeinstellungen, Netzwerk, Filter (oder „VPN und Filter“), den DNS-Eintrag
  abschalten.

Die Namen der Menüpunkte weichen je nach Version leicht ab.

## Gerät entfernen oder sperren

Bei Verlust oder Verkauf:

```bash
scripts/adguard.sh entfernen iphone-vincent
```

Danach einspielen wie oben. Gesperrt ist die Kennung erst nach dem Einspielen. Bekommt das
Gerät später wieder Zugang, legt `anlegen` eine neue Kennung an.

## Oberfläche öffnen

```bash
ssh -L 3000:127.0.0.1:3000 vps
```

Dann `http://localhost:3000` im Browser, Benutzer `admin`. Das Kennwort legt dieser Befehl in
die Zwischenablage:

```bash
scripts/adguard.sh kennwort-kopieren
```

Die Oberfläche ist zum Nachsehen da: Abfrageprotokoll, Statistik, Stand der Filterlisten.
Einstellungen gehören ins Repository, siehe unten.

## Eine Seite funktioniert nicht

Der Filter sperrt gelegentlich zu viel, etwa den Anmeldedienst einer App.

1. In der Oberfläche im Abfrageprotokoll nach dem Gerät und der Uhrzeit suchen. Gesperrte
   Adressen sind markiert.
2. Die Adresse als Ausnahme eintragen, in `ansible/inventory/group_vars/all/main.yml`:

   ```yaml
   adguard_user_rules:
     - "@@||beispiel.de^"
   ```

3. Einspielen wie oben.

Zum Ausprobieren lässt sich eine Adresse auch in der Oberfläche freigeben. Dauerhaft wird die
Ausnahme erst im Repository.

## Filterlisten

Welche Listen der Filter benutzt, steht in `ansible/inventory/group_vars/all/main.yml`:
`adguard_filters` sperrt, `adguard_whitelist_filters` gibt frei.

| Liste | Regeln | Wofür |
|---|---|---|
| AdGuard DNS filter | 205.000 | Werbung und Tracking, Hauptliste |
| HaGeZi Pro | 238.000 | Werbung und Tracking, Hauptliste |
| HaGeZi Apple Tracker | 100 | Diagnose- und Messdienste von Apple |
| Dandelion Sprout Anti Push Notifications | 500 | Adressen für aufdringliche Push-Benachrichtigungen |
| HaGeZi Threat Intelligence Feeds, mittlere Ausgabe | 289.000 | Schadsoftware und Phishing |
| HaGeZi Allowlist Referral (Ausnahmen) | 1.000 | gibt Weiterleitungen frei, damit Links in Newslettern und Suchergebnissen funktionieren |

Die Auswahl ist am 15.12.2026 gemessen, gegen alle 48 nicht regionalen Listen aus dem
Verzeichnis von AdGuard:

- **AdGuard Home hält jede Liste vollständig im Speicher,** rund 130 Byte je Regel. Eine Regel,
  die in zwei Listen steht, kostet doppelt. Eine weitere Liste lohnt deshalb nur, wenn sie viel
  Neues bringt.
- **Die beiden Hauptlisten ergänzen sich:** Rund 117.000 Regeln stehen nur in der einen, rund
  149.000 nur in der anderen, und in Stichproben existieren 90 % dieser Adressen noch.
- **Weitere große Listen** (OISD, 1Hosts, Steven Black, HaGeZi Pro++ und Ultimate) brächten je
  27.000 bis 105.000 neue Regeln, aber auch mehr Seiten, die nicht mehr funktionieren.
- **Die Sicherheitsliste gibt es in drei Größen:** 847.000, 289.000 und 127.000 Regeln. Die
  volle Ausgabe kostete im Probe-Container rund 110 MB. Quad9, an das der Filter weiterfragt,
  sperrt selbst Schadadressen, fing in einer Stichprobe aber nur ein Viertel der Adressen der
  vollen Ausgabe ab.
- **Gemessener Verbrauch:** Mit dieser Auswahl belegt der Filter wenige Minuten nach dem Start
  rund 160 MB, beim Laden der Listen kurz bis 350 MB. Nur mit den beiden Hauptlisten waren es
  rund 90 MB.
- **Nicht aufgenommen,** weil zu über 95 % schon abgedeckt: AdGuard Popup Hosts, AWAvenue,
  HaGeZi Normal, OISD Small und die Tracker-Listen anderer Hersteller.

Eine neue Liste unten an `adguard_filters` anhängen, nicht einsortieren: Die Reihenfolge bestimmt
die Nummer, unter der AdGuard Home die Liste ablegt. Eine Liste, die nur in der Oberfläche
hinzugefügt wird, verschwindet beim nächsten Einspielen.

## Einstellungen ändern

Alle Einstellungen stehen in `ansible/inventory/group_vars/all/main.yml` unter „AdGuard Home“:
Filterlisten, Begrenzung, Aufbewahrung des Protokolls, an wen weitergefragt wird. Nach einer
Änderung einspielen.

## Kennwort der Oberfläche erneuern

```bash
scripts/adguard.sh kennwort
```

Danach einspielen. Das Kennwort liegt verschlüsselt in `ansible/secrets.sops.yaml`.

## Nach einem Neuaufbau des Servers

`site.yml` bringt den Filter mit allen Geräten zurück. Die Profile auf den Geräten bleiben
gültig, weil die Kennungen im Repository liegen.
