# 0010: Nur TLS 1.3 mit quantensicherer Schlüsselaushandlung

Status: angenommen (14.12.2026)

## Kontext

Traefik nahm bisher TLS 1.2 und 1.3 an, mit klassischer und mit hybrider, quantensicherer
Schlüsselaushandlung. Aktuelle Browser wählen von sich aus die hybride. Ein Client, der sie nicht
kennt, bekam eine klassische Verbindung. Deren Mitschnitt lässt sich aufbewahren und später
entschlüsseln, sobald ein ausreichend großer Quantenrechner existiert („harvest now, decrypt
later“). Seit Version 3.8.1 warnt Traefik beim Start davor.

## Entscheidung

Traefik nimmt nur noch TLS 1.3 an, und nur mit hybrider Schlüsselaushandlung: `X25519MLKEM768`,
`SecP256r1MLKEM768` oder `SecP384r1MLKEM1024`. Dasselbe gilt für Verbindungen von Traefik zu
einer Anwendung, falls diese selbst TLS spricht.

Sicherheit geht hier vor Reichweite: Der Server ist ein Vorzeigeprojekt mit wenigen Nutzern, kein
Dienst, der jedes Gerät erreichen muss.

## Folgen

- Clients ohne diese Verfahren werden beim Verbindungsaufbau abgewiesen. Das betrifft ältere
  Browser und Betriebssysteme, aber auch Werkzeuge: Das `curl` von macOS (LibreSSL) scheitert,
  ebenso manche Vorschau-Dienste für Links und Überwachungsdienste. Ein Verfügbarkeits-Check von
  außen muss die Verfahren beherrschen.
- Auch Proxys, die in Firmennetzen TLS aufbrechen, können scheitern. Die Seite kann dort
  unerreichbar sein, obwohl der Browser dahinter aktuell ist.
- Let's Encrypt stellt weiterhin Zertifikate aus. Geprüft am 14.12.2026 mit einem neuen
  Zertifikat für `www.terzenbach.com` über TLS-ALPN. Das Zertifikat bleibt im Speicher von
  Traefik und wird mit verlängert.
- `ansible/test/check.sh` prüft, dass die hybride Aushandlung gelingt und dass klassische
  Aushandlung und TLS 1.2 abgewiesen werden. Die HTTPS-Prüfungen laufen aus der Test-VM heraus,
  weil das `curl` von macOS die Verfahren nicht beherrscht.
- Zurück geht es mit zwei Zeilen: `minVersion` und `curvePreferences` in
  `ansible/roles/traefik/templates/allgemein.yml.j2`.

## Verworfene Alternative

- **Hybride Verfahren anbieten, klassische weiter zulassen** (Voreinstellung von Traefik):
  Erreicht jeden Client, schützt aber nur die, die das hybride Verfahren von sich aus wählen.
