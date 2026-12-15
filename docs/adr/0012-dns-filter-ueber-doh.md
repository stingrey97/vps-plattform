# 0012: DNS-Filter für die eigenen Geräte, erreichbar nur als DNS over HTTPS

Status: angenommen (15.12.2026)

## Kontext

Die eigenen Geräte sollen auch unterwegs vor Werbung und Tracking geschützt sein. Der wirksamste
Hebel dafür ist die Namensauflösung: Ein Gerät, das die Adresse eines Werbeservers nicht erfährt,
lädt von dort nichts.

Zwei Vorgaben:

- Auf den Geräten soll kein VPN laufen.
- Der Server darf kein offener DNS-Dienst werden. Offene DNS-Server werden für Angriffe auf
  Dritte missbraucht und von Fremden mitbenutzt.

Betrieben werden ausschließlich Apple-Geräte.

## Entscheidung

[AdGuard Home](https://github.com/AdguardTeam/AdGuardHome) läuft als eigener Stack `dns` und ist
von außen nur als DNS over HTTPS (DoH) erreichbar, über Traefik unter `dns.terzenbach.com`.

- **Kein neuer Port.** DoH ist HTTPS auf Port 443. Die klassischen DNS-Ports 53 und 853 bleiben
  zu, die Firewall ändert sich nicht.
- **Jedes Gerät hat eine eigene, zufällige Kennung** (96 Bit) im Pfad seiner Adresse:
  `https://dns.terzenbach.com/dns-query/<kennung>`. Sie ist das Geheimnis des Geräts.
- **Zwei Sperren hintereinander.** Traefik leitet nur Pfade mit einer bekannten Kennung weiter,
  alles andere beantwortet es mit 404. AdGuard Home beantwortet seinerseits nur Abfragen mit
  einer bekannten Kennung und lehnt alle anderen ab, auch wenn sie aus dem Docker-Netz kommen.
- **Begrenzung in Traefik:** 50 Abfragen je Sekunde und Absender-Adresse, kurzzeitig bis 200.
  Eine Webseite löst leicht hundert Abfragen auf einmal aus, deshalb ist der Wert großzügig.
- **Die Verwaltungsoberfläche ist nicht öffentlich.** Sie ist nur auf dem Server selbst gebunden
  und über einen SSH-Tunnel erreichbar, wie das Dashboard von Traefik.
- **Die Konfiguration kommt vollständig aus dem Repository.** Die Oberfläche dient zum Nachsehen.
  Was dort geändert wird, überschreibt das nächste Einspielen einer geänderten Vorgabe.
- **Die Geräte bekommen ein Konfigurationsprofil,** das `scripts/adguard.sh` erzeugt. Es gilt in
  jedem Netz, auch im Mobilfunk.
- **Wenig aufbewahren.** Das Abfrageprotokoll bleibt einen Tag liegen, die Statistik sieben
  Tage, Absender-Adressen werden gekürzt gespeichert, und beides bleibt aus dem Backup heraus.
- **Weitergefragt wird verschlüsselt** bei Quad9, bei dessen Ausfall bei Cloudflare.
- **Der Container** läuft ohne root, mit schreibgeschütztem Dateisystem und nur einem Vorrecht,
  ohne das sich das Programm im Image nicht starten lässt.

## Folgen

- **Fällt der Server aus, lösen die Geräte keine Namen mehr auf** und sind damit praktisch
  offline, bis das Profil am Gerät abgeschaltet wird. Die Zustandsprüfung
  ([0011](0011-zustandspruefung-von-innen.md)) meldet einen Ausfall des Containers. Wie man das
  Profil abschaltet, steht im Runbook [DNS-Filter](../runbooks/dns-filter.md).
- Der Server sieht, welche Namen die Geräte aufrufen. Deshalb das kurze Protokoll. Quad9 sieht
  dieselben Namen, aber mit der Adresse des Servers statt der des Geräts.
- Die Kennung steht im Profil auf dem Gerät. Geht ein Gerät verloren, wird seine Kennung
  entfernt; die anderen Geräte sind nicht betroffen.
- Die Geräte müssen die quantensichere Schlüsselaushandlung beherrschen
  ([0010](0010-nur-quantensichere-tls-verbindungen.md)). Apple nennt sie ab iOS 26 und macOS 26.
- **Apple TV und HomePod bleiben außen vor.** Für sie gibt es kein DNS-Profil. Sie ließen sich
  nur über den Router zu Hause einbinden, und der kann DoH mit Kennung im Pfad in der Regel nicht.
- Kommt ein Gerät über IPv6, sieht Traefik als Absender die Adresse des Docker-Netzes, weil das
  Netz `proxy` kein IPv6 hat. Alle Geräte über IPv6 teilen sich deshalb eine Begrenzung. Für
  eine Handvoll eigener Geräte reicht das; Fremde ohne Kennung erreichen die Begrenzung gar nicht.
- Abfragen an den Filter stehen nicht im Zugriffsprotokoll von Traefik: Der Pfad enthält die
  Kennung, und jede aufgerufene Adresse wäre eine Zeile.
- Ein neuer Dienst, der immer laufen muss: `dns-adguard-1` steht in
  `zustand_erwartete_container`.

## Verworfene Alternativen

- **VPN** (WireGuard): schützt mehr, nämlich den ganzen Verkehr, braucht aber eine App, die
  dauernd läuft, und einen weiteren offenen Port.
- **DNS over TLS** auf Port 853: ein weiterer offener Port, und ein Geheimnis je Gerät ginge nur
  über einen eigenen Hostnamen samt Wildcard-Zertifikat.
- **Ein fertiger Dienst** (NextDNS, AdGuard DNS): kein Betrieb, aber ein Dritter sieht jede
  aufgerufene Adresse, dem Gerät zugeordnet.
- **DNS im Router zu Hause:** wirkt nur im eigenen WLAN, nicht unterwegs.
