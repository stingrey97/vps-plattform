# 0003: SSH nur mit Schlüssel, eigener Admin-Benutzer, Port 22

Status: angenommen (10.12.2026)

## Kontext

SSH ist der einzige Verwaltungszugang und muss aus dem Internet erreichbar bleiben, weil es keine
feste IP-Adresse gibt, auf die er sich beschränken ließe. Auf dem alten Server meldete sich root
direkt an.

## Entscheidung

- Anmeldung nur mit Public Key. Passwörter sind abgeschaltet.
- root kann sich nicht per SSH anmelden. Verwaltet wird als Benutzer `vterzenbach` mit sudo.
- Angemeldet werden dürfen nur ausdrücklich genannte Benutzer.
- Der private Schlüssel ist mit einer Passphrase geschützt, die im macOS-Schlüsselbund liegt.
- SSH bleibt auf Port 22. Die Firewall begrenzt die Zahl neuer Verbindungen je Absender.
- Der Schlüssel ist vom Typ Ed25519. Einen Schlüsseltyp, der auch einem Quantencomputer
  standhält, bietet OpenSSH noch nicht an. Für die Anmeldung ist das unkritisch: Ein Schlüssel
  lässt sich tauschen, sobald es so weit ist.
- Der Schlüsselaustausch ist dagegen schon heute auf quantensichere Hybridverfahren beschränkt.
  Er schützt den Inhalt der Verbindung, und mitgeschnittener Verkehr ließe sich sonst später
  entschlüsseln.
- `vterzenbach` nutzt sudo ohne Passwort. Nur so kann Ansible den Server einrichten, ohne dass
  ein Passwort auf dem Mac hinterlegt oder bei jedem Lauf getippt wird.
- `vterzenbach` hat zusätzlich ein Passwort, das ausschließlich an der Konsole des Anbieters
  gilt. Per SSH sind Passwörter abgeschaltet. Im Repository liegt nur der verschlüsselte Hash.

Betrachtete Alternativen:

- **Anderer Port:** bringt keine Sicherheit, nur weniger Einträge im Log, und muss an jeder Stelle
  mitgepflegt werden.
- **fail2ban:** bei reinem Schlüssel-Login ohne Nutzen, den das Rate-Limit nicht schon bringt.
- **VPN vor SSH:** sinnvoll bei mehr Diensten, für diesen Server ein zusätzlicher Ausfallpunkt.

## Folgen

- Ein erratenes oder gestohlenes Passwort reicht nicht für den Zugang.
- Geht der Schlüssel verloren, führt nur die Konsole des Anbieters zurück auf den Server.
- Wer das Konto `vterzenbach` übernimmt, ist root. Der Schutz liegt allein beim SSH-Schlüssel
  und seiner Passphrase.
- Für das Deployment gibt es einen zweiten, stark eingeschränkten Benutzer, siehe
  [0006](0006-deployment-per-ci-cd.md).
