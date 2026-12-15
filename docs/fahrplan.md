# Fahrplan: Neuaufbau des VPS

Stand: 15.12.2026 · Status: Phasen 0 bis 5 abgeschlossen, Phase 6 serverseitig fertig, Phase 7 (Betrieb) fertig bis auf die Prüfung der Erreichbarkeit von außen, Phase 8 abgeschlossen, das Repository ist öffentlich

## Ziel

Ein frisch installierter, minimal und sicher konfigurierter Debian-Server als Plattform:
Traefik routet alles über HTTPS, und Anwendungen kommen ausschließlich per CI/CD auf den Server.
Der Aufbau ist als Code und Dokumentation nachvollziehbar.

## Umfang

**Teil dieses Plans:** Betriebssystem, SSH, Firewall, Docker, Traefik, der Deployweg für CI/CD,
Backup der Plattform, Dokumentation.

**Nicht Teil dieses Plans:** die Anwendungen selbst. Portfolio, Demos, Testumgebungen und der
überarbeitete Telegram-Bot kommen später über die Pipeline.

**Vom alten Server wird keine Konfiguration übernommen.** Einzige Ausnahme sind die Daten des
Telegram-Bots: Er wird benutzt und kommt deshalb gleich nach Docker zurück, in einem neu
geschriebenen Stack, mit der Datenbank aus der Sicherung. Updates des Bots laufen danach nur noch
über die Pipeline.

## Rahmenbedingungen

- 1 vCPU, 1 GB RAM, dazu **8 GiB Swap**. Ausgelegt auf ein bis zwei gleichzeitige Nutzer.
- Nur die Host-Firewall (nftables). Die Strato-Firewall wird abgeschaltet, aber erst, wenn die
  Host-Firewall von außen geprüft ist.
- Nur HTTPS nach außen, Port 80 leitet um.
- Kein manuelles Deployment: Anwendungen werden von der Pipeline ausgerollt.

## Ist-Stand

- **Server:** Debian 13, Docker 29, drei Container (Traefik, Telegram-Bot, MySQL). Keine
  Host-Firewall, Login als root.
- **Sicherung:** `backups/2026-12-08_1345` (vollständig, mit Images). Probe-Restore der
  Bot-Datenbank bestanden. Bisher nur eine Kopie auf dem Mac.
- **DNS** (bei Strato): `terzenbach.com`, `www` und `test` zeigen auf den VPS. Kein Wildcard,
  kein CAA-Eintrag. Mail (MX) läuft bei Strato und ist nicht betroffen.
- **SSH auf dem Mac:** ein Schlüssel `~/.ssh/id_ed25519_vps`, ein Eintrag `vps` (User root),
  drei Zeilen in `known_hosts`, der Schlüssel liegt im Agent.

## Entscheidungen

Die Empfehlung gilt, solange du nichts anderes sagst.

| Nr. | Frage | Empfehlung |
|---|---|---|
| E1 | Server-Setup als Code: Ansible oder Shell-Skript? | **Ansible.** Läuft vom Mac, auf dem Server ist nichts zu installieren, ein Neuaufbau ist ein Befehl. |
| E2 | Repository öffentlich auf GitHub? | **Ja**, ohne Backups, Secrets nur verschlüsselt. Erst veröffentlichen, wenn der Server steht. |
| E3 | Secrets im Repository? | **Verschlüsselt mit SOPS und age.** Der Schlüssel liegt nur auf dem Mac. |
| E4 | Deployweg | **GitHub Actions baut das Image, legt es in die GitHub-Registry, und meldet sich per SSH als eigener Benutzer `deploy` an.** Dieser Benutzer darf genau einen Befehl ausführen: einen Stack aktualisieren. Auf dem Server wird nie gebaut. |
| E5 | Namensschema | `terzenbach.com` und `www` fürs Portfolio, `<name>.terzenbach.com` je Anwendung, `test.terzenbach.com` für Testumgebungen. Je Anwendung eine eigene Subdomain im DNS: Die Domainverwaltung von Strato nimmt `*` als Subdomain nicht an (13.12.2026). Ein Wildcard ginge nur mit einem anderen DNS-Anbieter. |
| E6 | Name des Admin-Benutzers | **Entschieden:** `vterzenbach`. |
| E7 | Zweite Kopie der Sicherung und späterer Backups | **Entschieden:** tägliche Backups automatisch vom Server nach **AWS S3** (Stockholm), verschlüsselt mit restic, mit harter Kostengrenze von 20 Dollar je Projekt. Details siehe unten. Die Archiv-Sicherung des alten Servers geht in Phase 1 verschlüsselt nach iCloud Drive. |
| E8 | Telegram-Bot bis zum Rework | **Entschieden:** läuft übergangsweise weiter und kommt so schnell wie möglich zurück (Phase 4). |
| E9 | Datenbank des Bots: im Stack oder zentral? | **Im Stack.** Begründung siehe unten. |

### E7: Tägliche Backups nach AWS S3

Ein Zeitplan auf dem Server sichert jede Nacht die Bot-Datenbank, `/opt/stacks` und die Volumes.

- **Ziel:** ein S3-Bucket in der Region Stockholm (`eu-north-1`). Die Bot-Datenbank enthält
  Daten von Telegram-Nutzern, deshalb bleibt der Speicherort in der EU. Frankfurt war geplant;
  ein AWS-Projekt ist aber an die Region gebunden, die AWS ihm zuweist (siehe ADR 0008).
- **Verschlüsselung:** restic verschlüsselt auf dem Server. Bei AWS liegen nur verschlüsselte
  Blöcke. Das Kennwort liegt auf dem Server (nur für root lesbar) und zusätzlich bei dir, sonst
  ist kein Restore möglich.
- **Zugang:** ein eigener IAM-Benutzer, dessen Schlüssel nur diesen einen Bucket erreicht.
- **Schutz vor Löschen:** Versionierung; der Schlüssel vom Server darf keine älteren Versionen
  entfernen (siehe ADR 0008, ursprünglich war Object Lock vorgesehen).
- **Aufbewahrung:** 7 tägliche, 4 wöchentliche und 6 monatliche Stände.
- **Fehlschläge:** Ein Backup, das ausfällt oder gar nicht läuft, meldet ein Wächter außerhalb
  des Servers (healthchecks.io).

**Kosten und Kostengrenze** (Stand 10.12.2026):

- Erwartete Kosten für das Backup: unter 10 Cent im Monat (Schätzung bei unter 1 GB).
- Das Startguthaben von 100 bis 200 Dollar deckt das im ersten Jahr ab.
- Harte Grenze über ein Spend Limit: Mindestbetrag 20 Dollar je Projekt, vor Steuern. Sie gibt es
  nur im bezahlten Konto.
- **Zwei Projekte:** eines nur für das Backup, eines zum Ausprobieren, jedes mit eigener Grenze.
  Wird die Grenze erreicht, pausiert AWS das Projekt und löscht dessen Daten nach 90 Tagen. Ein
  Versehen beim Ausprobieren darf deshalb das Backup-Projekt nicht treffen.
- Das Konto wird vor dem ersten produktiven Backup auf den bezahlten Plan umgestellt. Das
  Gratis-Konto würde sonst nach sechs Monaten geschlossen, und das Backup-Ziel wäre weg.

Geprüft am 15.12.2026: Das Startguthaben bleibt nach der Umstellung erhalten und wird mit
künftigen Rechnungen verrechnet. Was eine Pause für S3-Buckets bedeutet, sagt die Dokumentation
von AWS weiterhin nicht.

**Verschoben (15.12.2026):** Die Umstellung auf den bezahlten Plan und damit das Ausgabenlimit
kommen später. Das Backup läuft bis dahin im Gratis-Konto. **Frist:** Das Gratis-Konto endet
sechs Monate nach dem Anlegen, also im Juni 2027, oder früher, wenn das Guthaben aufgebraucht
ist. Danach schließt AWS das Konto und löscht die Daten nach weiteren 90 Tagen. Die Umstellung
gehört deshalb in den Mai 2027. Das genaue Datum steht unter `settings.aws.com`, Billing.

Dein Anteil: AWS-Konto anlegen, das Hauptkonto mit einem zweiten Faktor absichern und danach
nicht mehr für die tägliche Arbeit benutzen.

### E9: Datenbank im Stack

Jede Anwendung bringt ihre eigene Datenbank im eigenen Stack mit.

- Die Datenbank ist nur im internen Netz des Stacks erreichbar, mit eigenen Zugangsdaten.
- Version, Upgrade, Backup und Restore betreffen genau eine Anwendung.
- Ein Stack lässt sich komplett entfernen, ohne Reste in einer gemeinsamen Datenbank.
- Es entspricht dem Grundsatz „eine Datenbank je Dienst“ aus der Microservice-Architektur.

Für eine zentrale Datenbank spricht nur der geringere Speicherbedarf, sobald mehrere Anwendungen
eine brauchen. Heute gibt es eine einzige. Die Frage stellt sich erst wieder, wenn die dritte
oder vierte Datenbank dazukommt.

## Phasen

Jede Phase endet mit einem prüfbaren Ergebnis. Erst wenn es erfüllt ist, beginnt die nächste.

### Phase 0: Fundament im Projekt

| Schritt | Wer |
|---|---|
| Entscheidungen E1 bis E9 treffen | du (erledigt) |
| Git-Repository anlegen, `backups/` und Secrets ausschließen | Claude |
| Ordnerstruktur: `ansible/`, `docs/adr`, `docs/runbooks`, `docs/architektur` | Claude |
| Entscheidungen als ADRs festhalten (Firewall, Traefik, Ansible, Secrets, Deployweg) | Claude |
| Diagramm auf den neuen Umfang umstellen: ohne Strato-Firewall, mit Deployweg und Platz für Anwendungen | Claude |

**Fertig, wenn:** das Repository steht, das Diagramm abgenommen ist und kein Secret im Verlauf liegt.

### Phase 1: Vorbereiten

Ziel: Alles ist getestet, bevor der alte Server gelöscht wird.

| Schritt | Wer |
|---|---|
| Neuen SSH-Schlüssel mit Passphrase erzeugen, Passphrase im macOS-Schlüsselbund ablegen | du (Befehle von Claude) |
| Archiv-Sicherung verschlüsselt nach iCloud Drive kopieren | gemeinsam |
| Ansible-Playbooks für Phase 2 bis 6 schreiben, dazu den neuen Stack für den Bot | Claude |
| Alles gegen eine lokale Debian-13-VM proben, einschließlich Einspielen der Bot-Datenbank | Claude |

**Stand 10.12.2026:**

- Erledigt: Playbooks für Phase 2 bis 6 (Härtung, Firewall, Docker, Bot-Stack, Einspielen der
  Datenbank, Traefik, Deployweg) und die Vorlage für den Workflow. In der Test-VM laufen sie
  fehlerfrei und wiederholbar durch, alle Prüfungen aus `ansible/test/check.sh` bestehen,
  auch nach einem Neustart der VM.
- In der VM nicht prüfbar: Zertifikate von Let's Encrypt (die VM ist aus dem Internet nicht
  erreichbar), der Start des Bots (das Image gibt es nur für x86, und das Token ist noch auf dem
  alten Server in Gebrauch) und der Workflow bei GitHub.
- Erledigt am 11.12.2026: neuer SSH-Schlüssel, Archiv-Sicherung in iCloud Drive, Sicherungskopie
  des age-Schlüssels.

**Fertig, wenn:** die Probe in der VM fehlerfrei und wiederholbar durchläuft, der Bot dort mit
den gesicherten Daten startet und die Archiv-Sicherung an zwei Orten liegt.

Bereits geklärt: Die Strato-Konsole als Notfallzugang gibt es. Bei der Neuinstallation wird ein
öffentlicher SSH-Schlüssel hinterlegt. Strato verlangt dabei auch ein Root-Passwort. Es bleibt
bestehen, gilt aber nur an der Konsole, weil sshd weder root noch Passwörter zulässt.

### Phase 2: Neuinstallation und Grundhärtung

Ziel: Ein frisches Debian 13, das nur noch per Schlüssel als `vterzenbach` erreichbar ist.
Ab hier ist der Bot offline, bis Phase 4 fertig ist. Die Phasen 2 bis 4 laufen deshalb an einem
Stück.

| Schritt | Wer |
|---|---|
| Bot stoppen, letzte Sicherung ziehen, Probe-Restore | Claude |
| Strato-Firewall auf 22, 80, 443 stellen, Server neu installieren, dabei den neuen öffentlichen Schlüssel hinterlegen | du |
| Host-Key gegen die Strato-Konsole prüfen, erster Login | gemeinsam |
| Benutzer `vterzenbach` mit sudo, Root-Login und Passwort-Login aus | Claude (Ansible) |
| nftables: alles zu außer 22 (mit Rate-Limit), 80, 443, ICMP; IPv4 und IPv6 | Claude (Ansible) |
| Swapfile 8 GiB, automatische Sicherheitsupdates, Log-Limit, Zeitabgleich, LLMNR aus | Claude (Ansible) |
| Nur nötige Pakete, keine ungenutzten Dienste | Claude (Ansible) |
| Zweite SSH-Sitzung testet den neuen Zugang, bevor die erste schließt | gemeinsam |
| Alte Zugänge vom Mac entfernen: alter Schlüssel, Agent, Schlüsselbund, `known_hosts`, alter `config`-Eintrag | Claude, nach deiner Freigabe |

**Fertig, wenn:** Login nur noch als `vterzenbach` mit dem neuen Schlüssel klappt, root und
Passwort abgewiesen werden und ein Portscan von außen nur 22, 80 und 443 zeigt.

### Phase 3: Docker-Plattform

Ziel: Docker läuft so, dass jede Anwendung nach demselben Muster dazukommt.

| Schritt | Wer |
|---|---|
| Docker aus dem offiziellen Repository, `daemon.json` mit Log-Rotation und `live-restore` | Claude (Ansible) |
| Firewall-Regeln für Docker, damit nur bewusst veröffentlichte Ports erreichbar sind | Claude (Ansible) |
| Ablage `/opt/stacks/<anwendung>` mit festen Rechten, Secrets nur für root lesbar | Claude (Ansible) |
| Netz `proxy` anlegen | Claude (Ansible) |

**Fertig, wenn:** ein Testcontainer mit veröffentlichtem Port 8080 von außen **nicht** erreichbar ist.

### Phase 4: Telegram-Bot zurück

Ziel: Der Bot läuft wieder, in einem neu geschriebenen Stack, mit den Daten aus der Sicherung.

| Schritt | Wer |
|---|---|
| Stack `telegram-bot`: Bot und MySQL, Datenbank nur im internen Netz, beide Images per Digest auf den heutigen Stand festgelegt | Claude |
| Neue Datenbank-Passwörter; das Telegram-Token kommt aus der Sicherung und liegt verschlüsselt im Repository | Claude |
| Dump einspielen, Prüfsummen mit der Sicherung vergleichen | Claude |
| Bot im Chat testen | du |

**Fertig, wenn:** die Prüfsummen stimmen und der Bot antwortet. Der Bot braucht Traefik nicht,
deshalb kommt er vor Phase 5 zurück.

**Stand 13.12.2026 (Phasen 2 bis 4):** Der Server ist neu installiert und mit `bootstrap.yml` und
`site.yml` aufgebaut; ein zweiter Lauf ändert nichts. Die Datenbank stammt aus der Sicherung
`backups/2026-12-11_1057`, die Prüfsummen aller drei Tabellen stimmen. Der Bot war vom 11.12.,
10:57 Uhr, bis zum 13.12., 11:58 Uhr, offline. Von außen sind nur 22, 80 und 443 erreichbar, root
und Passwörter werden abgewiesen. Die Strato-Firewall ist seit der Neuinstallation aus, es gilt
nur noch die Host-Firewall. Nachgewiesen mit einem Testcontainer, der Port 8081 veröffentlicht:
Die Pakete von außen kommen am Server an, die Verbindung kommt trotzdem nicht zustande. Traefik
läuft bereits, bekommt aber erst in Phase 5 Zertifikate. Die alten Zugänge auf dem Mac sind
entfernt: alter Schlüssel, seine Passphrase im Schlüsselbund und der alte Host-Key. In der Test-VM sind die sechs Prüfungen des Deploywegs noch offen, weil die VM
Docker Hub über IPv4 nicht erreicht; vor Phase 6 erneut prüfen.

### Phase 5: Traefik

Ziel: Ein schlanker, sicherer Einstiegspunkt, an den sich Anwendungen per Label anhängen.

| Schritt | Wer |
|---|---|
| Stack `edge`: Traefik mit fester Version, Docker-Zugriff nur über lesenden Socket-Proxy | Claude |
| HTTP leitet auf HTTPS um, TLS ab 1.2, HSTS, Sicherheits-Header als gemeinsame Middleware | Claude |
| Zertifikate von Let's Encrypt, erst gegen deren Testsystem, dann produktiv | Claude |
| Dashboard nicht öffentlich, nur über SSH-Tunnel | Claude |
| DNS: je Anwendung eine Subdomain. Einen CAA-Eintrag bietet Strato nicht an | du |
| Strato-Firewall abschalten, danach Portscan von außen | du, dann Claude |

**Fertig, wenn:** ein Minimal-Dienst über HTTPS mit gültigem Zertifikat antwortet, ein unbekannter
Hostname 404 liefert und der Portscan nach dem Abschalten unverändert ist.

**Stand 13.12.2026:** Erfüllt. Der Minimal-Dienst `whoami` antwortet unter
`https://test.terzenbach.com` mit einem gültigen Zertifikat von Let's Encrypt, über IPv4.
(Nachtrag 15.12.2026: Hier stand „über IPv4 und IPv6“. Die Prüfung über IPv6 lief in Wahrheit
über IPv4, weil der prüfende Rechner kein IPv6 nach außen hat. Über IPv6 ist bisher nur vom
Server an seine eigene Adresse geprüft.)
Der Ablauf lief zuerst gegen das Testsystem, danach produktiv (`traefik_acme_ca: production`).
HTTP leitet um, die Sicherheits-Header sind gesetzt, TLS 1.1 wird abgelehnt, ein unbekannter
Hostname liefert 404, offen sind nur 22, 80 und 443. Ausgerollt wurde der Dienst mit dem
Deploy-Skript, aufgerufen als Admin; der Weg über den Benutzer `deploy` und GitHub folgt in
Phase 6. Einen CAA-Eintrag gibt es nicht, weil Strato ihn nicht anbietet. `terzenbach.com` selbst
hat noch keine Anwendung und damit kein Zertifikat. `whoami` ist nach dem Nachweis wieder
entfernt; `test.terzenbach.com` liefert seitdem 404, bis dort eine Anwendung läuft.

### Phase 6: Deployweg für CI/CD

Ziel: Eine Anwendung kommt per Push auf den Server, ohne dass sich jemand anmeldet.

| Schritt | Wer |
|---|---|
| Benutzer `deploy` mit eigenem Schlüssel, der nur den Befehl „Stack aktualisieren“ ausführen darf | Claude (Ansible) |
| Deploy-Skript: prüft den Stack-Namen, holt das Image, startet neu, meldet das Ergebnis | Claude |
| Zugriff des Servers auf die GitHub-Registry, nur lesend | gemeinsam |
| Vorlage für Anwendungen: `Dockerfile`, `compose.yaml` mit Traefik-Labels, Workflow für GitHub Actions | Claude |
| Beispiel-Anwendung in eigenem Repository, einmal komplett per Push ausgerollt | gemeinsam |
| Rückweg: vorherige Version per Pipeline wieder ausrollen | Claude |
| Repository des Bots an die Pipeline anschließen, ab dann keine Änderung mehr von Hand | gemeinsam |

**Fertig, wenn:** ein Push in die Beispiel-Anwendung nach wenigen Minuten unter
`test.terzenbach.com` sichtbar ist und der `deploy`-Schlüssel nachweislich keine Shell bekommt.

**Stand 13.12.2026:** Die Serverseite ist fertig und geprüft: Benutzer `deploy`, Deploy-Skript,
Rückweg und die Vorlage für den Workflow. In der Test-VM bestehen alle 56 Prüfungen, auf dem
echten Server hat das Deploy-Skript den Minimal-Dienst ausgerollt. Entschieden am 13.12.2026: Es
gibt keine eigene Beispiel-Anwendung und keinen Probelauf über GitHub. Die Pipeline wird
eingerichtet, wenn der Bot weiterentwickelt wird; die Schritte stehen in `vorlagen/README.md`.
Bis dahin ist der Workflow nicht gegen GitHub gelaufen, und auf dem Server ist kein
Deploy-Schlüssel hinterlegt.

### Phase 7: Betrieb

Ziel: Der Server pflegt und sichert sich selbst.

| Schritt | Wer |
|---|---|
| Tägliches, verschlüsseltes Backup der Bot-Datenbank, von `/opt/stacks` und der Volumes (Weg laut E7) | Claude |
| Externer Verfügbarkeits-Check | gemeinsam |
| Automatische Hinweise auf neue Versionen von Traefik und Basis-Images | Claude |

**Fertig, wenn:** ein Backup von gestern am zweiten Ort liegt und sich zurückspielen lässt.

**Stand 13.12.2026:** Das Backup läuft (Rolle `backup`). Gesichert wird ganz `/opt/stacks`,
Datenbanken über ein Dump-Skript je Dienst. Das erste Backup liegt im Bucket in Stockholm; der
Dump darin ist vollständig, und seine Prüfsummen stimmen mit der laufenden Datenbank überein.
Das Zurückspielen ist in der Test-VM geprobt (gelöschte Datensätze wiederhergestellt), dort gegen
ein lokales Verzeichnis statt S3. Bucket, Aufräumregel, Benutzer und Richtlinie sind von Hand in
der AWS-Konsole angelegt.
Seit dem 14.12.2026 meldet das Backup Beginn und Ergebnis an einen Wächter außerhalb des
Servers (healthchecks.io); ein absichtlich gescheitertes Backup kam dort als Fehler an.
Docker selbst ist seit dem 14.12.2026 in die automatischen Updates aufgenommen; vorher erfassten
sie nur Pakete von Debian. Für die Container-Images liegt `renovate.json` im Repository: Renovate
schlägt neue Versionen von Traefik, Socket-Proxy und MySQL als Pull Request vor. Das wirkt erst,
wenn das Repository bei GitHub liegt und Renovate dort zugelassen ist (Phase 8); gegen GitHub
ist die Konfiguration nicht gelaufen.
Ebenfalls seit dem 14.12.2026 läuft Traefik 3.8.2 und nimmt nur noch TLS 1.3 mit quantensicherer
Schlüsselaushandlung an ([ADR 0010](adr/0010-nur-quantensichere-tls-verbindungen.md)).
Am 15.12.2026 ist der Restore aus dem echten Bucket geprobt: Dump in eine leere Datenbank der
Test-VM eingespielt, Prüfsummen stimmen. Renovate läuft seit demselben Tag bei GitHub; sein
erster Vorschlag (neu gebautes Image von MySQL 8.0.46) ist eingespielt.
Seit dem 15.12.2026 prüft der Server sich außerdem alle fünf Minuten selbst und meldet an einen
zweiten Check beim Wächter ([ADR 0011](adr/0011-zustandspruefung-von-innen.md)).
Ebenfalls seit dem 15.12.2026 läuft ein DNS-Filter für die eigenen Geräte (AdGuard Home, Stack
`dns`), erreichbar nur als DNS over HTTPS und nur mit der Kennung eines Geräts
([ADR 0012](adr/0012-dns-filter-ueber-doh.md)). Er ist direkt auf dem Server entstanden und vom
Internet aus geprüft und auf einem iPhone und einem Mac erprobt.
Offen: Ausgabenlimit bei AWS (braucht den bezahlten Tarif; verschoben auf Mai 2027, siehe E7), Prüfung der Erreichbarkeit von außen,
MySQL 8.0 ist auf dem Stand 8.0.46 gepinnt (prüfen, wie lange die Reihe noch gepflegt wird).

### Phase 8: Dokumentation abschließen

Ziel: Ein Fremder versteht in zehn Minuten, was hier läuft und warum.

| Schritt | Wer |
|---|---|
| README mit Diagramm, Überblick und Verweis auf die ADRs | Claude |
| Runbooks: Neuaufbau, Anwendung anlegen, Backup und Restore, Notfallzugang | Claude |
| Repository veröffentlichen, vorher Verlauf auf Secrets prüfen | gemeinsam |

**Fertig, wenn:** der Server sich allein aus dem Repository neu aufbauen lässt.

**Stand 14.12.2026:** README, Diagramm und die vier Runbooks stehen
([Übersicht](runbooks/README.md)). Was für einen Neuaufbau außerhalb des Repositorys liegen
muss, zählt [Server neu aufbauen](runbooks/server-neu-aufbauen.md) auf. Der Verlauf ist mit
gitleaks geprüft, ohne Fund. Seit dem 14.12.2026 ist das Repository öffentlich:
<https://github.com/stingrey97/vps-plattform>. Renovate ist dort seit dem 15.12.2026 zugelassen.

## Was schiefgehen kann

| Risiko | Gegenmaßnahme |
|---|---|
| Aussperren per Firewall oder sshd | zweite Sitzung offen halten, Strato-Konsole vorher geprüft |
| Server zwischen Installation und Härtung offen | Installation und Härtung laufen an einem Stück. Die Strato-Firewall ist seit der Neuinstallation aus, siehe [ADR 0002](adr/0002-nur-host-firewall.md) |
| Der `deploy`-Schlüssel bei GitHub wird missbraucht | er darf nur Stacks aktualisieren, keine Shell, kein sudo |
| Secrets landen im öffentlichen Repository | SOPS von Anfang an, Prüfung des Verlaufs vor der Veröffentlichung |
| Bot-Daten gehen verloren | Bot vor der letzten Sicherung stoppen, Probe-Restore vor dem Löschen, Sicherung an zwei Orten, Prüfsummen nach dem Einspielen |
| Bot ist länger offline als geplant | Phasen 2 bis 4 vorher komplett in der VM proben |
