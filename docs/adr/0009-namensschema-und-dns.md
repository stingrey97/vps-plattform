# 0009: Namensschema der Dienste und Wildcard im DNS

Status: angenommen (10.12.2026)

## Kontext

Mehrere Anwendungen sollen unter der Domain `terzenbach.com` laufen. Bisher wurde jeder Name von
Hand im DNS eingetragen.

## Entscheidung

| Name | Zweck |
|---|---|
| `terzenbach.com`, `www.terzenbach.com` | Portfolio |
| `<name>.terzenbach.com` | je eine Anwendung oder Demo |
| `test.terzenbach.com` | wechselnde Testumgebungen, standardmäßig mit Zugangsschutz |

Im DNS zeigt ein Wildcard-Eintrag `*.terzenbach.com` auf den Server. Ein CAA-Eintrag erlaubt nur
Let's Encrypt, Zertifikate für die Domain auszustellen.

## Folgen

- Eine neue Anwendung braucht keinen Schritt im DNS.
- Jeder Name bekommt ein eigenes Zertifikat. Die Namen sind damit in den öffentlichen
  Zertifikatslisten sichtbar.
- Auch vertippte Namen landen auf dem Server. Traefik beantwortet unbekannte Namen mit 404.
- Die Mail-Einträge der Domain bleiben unberührt.
