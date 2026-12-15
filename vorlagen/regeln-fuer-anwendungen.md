# Regeln für Anwendungen auf der Plattform

Diese Datei richtet sich an alle, die eine Anwendung für diesen Server entwickeln, auch an
einen KI-Assistenten im Repository der Anwendung. Sie beschreibt, was die Plattform vorgibt und
was sie der Anwendung abnimmt. Die Plattform selbst liegt unter
<https://github.com/stingrey97/vps-plattform>.

**Stand 15.12.2026:** Die Regeln gelten. Eine Sache auf der Serverseite ist noch nicht gebaut
und unten als „geplant“ markiert: Stacks ohne Hostnamen (für den Telegram-Bot).

## Die Aufteilung

| Liegt im Repository der Anwendung | Liegt im Repository der Plattform |
|---|---|
| Quellcode und `Dockerfile` | Compose-Datei des Stacks (`stacks/<name>/`) |
| Workflow, der das Image baut und das Ausrollen anstößt | Netze, Volumes, Healthcheck-Wartezeit, Traefik-Regeln |
| Änderungen am Datenbankschema | Secrets (verschlüsselt mit SOPS) und Version der Datenbank |
| | Backup, Überwachung, TLS |

Die Pipeline der Anwendung bestimmt nur, **welche Version** läuft. Braucht die Anwendung eine
neue Umgebungsvariable, ein neues Secret, ein Volume oder einen weiteren Dienst, ist das eine
Änderung im Repository der Plattform und kommt dort zuerst.

## Bauen und Ausliefern

- **Gebaut wird in GitHub Actions, nie auf dem Server.** Vorlage:
  [deploy.yml](deploy.yml), abzulegen als `.github/workflows/deploy.yml`.
- **Das `Dockerfile` baut alles selbst.** Der Workflow ruft nur `docker build` auf, einen
  Schritt davor (Maven, npm) gibt es nicht. Übersetzt wird in einer ersten Stufe des
  `Dockerfile`, das fertige Image enthält nur die Laufzeit.
- **Das Image liegt bei GHCR** (`ghcr.io/<konto>/<repository>`), für `linux/amd64`. Das Paket
  ist öffentlich: Der Server holt Images ohne Anmeldung.
- **Ausgerollt wird über die Prüfsumme** (Digest) des Images, nicht über einen Namen wie
  `latest`. Die Vorlage macht das.
- **Jedes Image trägt einen lesbaren Versionsnamen** der Form `2026.12.15-a1b2c3d` (Datum und
  Commit), als Tag und in den Labels `org.opencontainers.image.version`, `.revision` und
  `.source`. Die Vorlage setzt alle drei.
- **Der Server zeigt Name und Version an.** Er liest die Version aus dem Label des Images und
  hängt sie an die Angabe an. In `docker ps` steht dann zum Beispiel
  `ghcr.io/<konto>/telegram-tape-bot:2026.12.15-a1b2c3d` statt einer Prüfsumme. Ohne das Label
  steht dort ersatzweise der Anfang der Prüfsumme hinter dem Namen.
- **Ausgerollt wird nur von `main`.** Der Schlüssel der Pipeline liegt als Secret im Environment
  `production`; Workflows aus Forks und Pull Requests bekommen ihn nicht.
- **Niemand meldet sich zum Ausrollen am Server an.** Der Rückweg auf eine frühere Version
  läuft ebenfalls über den Workflow, siehe [README](README.md#rückweg).

## Was das Image können muss

- **Healthcheck.** Das Image bringt einen `HEALTHCHECK` mit, der erst dann „gesund“ meldet, wenn
  die Anwendung wirklich arbeitet (Datenbank erreichbar, Verbindung nach außen steht). Der
  Server wartet beim Ausrollen darauf und stellt sonst die vorherige Version wieder her. Ohne
  Healthcheck gilt schon „gestartet“ als Erfolg.
- **Sauberes Beenden.** Auf `SIGTERM` beendet sich die Anwendung innerhalb weniger Sekunden.
- **Kein root.** Der Prozess läuft unter einem eigenen Benutzer (`USER` im `Dockerfile`).
- **Schreibgeschütztes Dateisystem.** Geschrieben wird nur nach `/tmp` und in Verzeichnisse,
  die der Stack ausdrücklich einbindet. `/tmp` liegt im Arbeitsspeicher und ist nach jedem
  Neustart leer.
- **Konfiguration von außen.** Alles Veränderliche kommt über Umgebungsvariablen, nichts ist im
  Image fest eingebaut.
- **Secrets als Dateien.** Geheime Werte liegen unter `/run/secrets/<name>`. Die Anwendung liest
  sie von dort, am besten über Variablen der Form `<NAME>_FILE`, die auf die Datei zeigen.
- **Protokoll nach stdout,** ohne geheime Werte: keine Tokens, Passwörter oder Aktivierungscodes.
- **Sparsam mit Speicher.** Der Server hat 1 GB RAM für alle Dienste. Laufzeitumgebungen mit
  eigenem Speichermanagement (JVM, Node) bekommen eine feste Obergrenze.

## Netz

- **Kein veröffentlichter Port.** Von außen erreichbar ist nur Traefik.
- **Eine Webanwendung** antwortet im Container per HTTP auf einem festen Port. HTTPS, Zertifikat
  und Sicherheits-Header übernimmt Traefik.
- **Eingehende Verbindungen brauchen TLS 1.3 mit quantensicherer Schlüsselaushandlung.** Das
  gilt auch für fremde Dienste, die die Anwendung aufrufen sollen, etwa Webhooks. Ob ein
  Dienst das beherrscht, ist vorher zu prüfen; im Zweifel holt die Anwendung selbst ab (Polling).
- **Ausgehende Verbindungen** sind erlaubt, sofern der Stack ein Netz mit Internetzugang hat.

## Daten

- **Eine Datenbank je Anwendung,** im selben Stack, in einem internen Netz ohne Internetzugang.
  Die Zugangsdaten gelten nur für diese Datenbank.
- **Die Verbindung zur Datenbank erholt sich von selbst.** Die Datenbank kann neu starten,
  während die Anwendung läuft, etwa bei einem Update. Die Anwendung verbindet sich dann neu,
  statt hängen zu bleiben oder sich zu beenden.
- **Schemaänderungen macht die Anwendung selbst** beim Start, mit einem Werkzeug für Migrationen
  (bei Java etwa Flyway). Von Hand wird an der Datenbank nichts geändert.
- **Schemaänderungen sind rückwärts verträglich.** Die vorherige Version der Anwendung muss mit
  dem neuen Schema noch laufen, sonst funktioniert der automatische Rückweg nicht. Spalten und
  Tabellen werden deshalb erst in einer späteren Version entfernt als der, die sie nicht mehr
  benutzt.
- **Dateien, die bleiben sollen,** liegen in einem Verzeichnis, das der Stack einbindet. Alles
  andere im Container ist nach einem Update weg.
- **Backup:** Die Plattform sichert jede Nacht, die Datenbank über einen Dump. Die Anwendung muss
  dafür nichts tun, darf sich aber auch nicht darauf verlassen, dass Dateien außerhalb der
  eingebundenen Verzeichnisse überleben.

## Was die Plattform überwacht

- Der Container muss laufen und sich als gesund melden. Tut er das länger als etwa zwei Minuten
  nicht, geht eine Alarm-Mail raus.
- Ob die Anwendung fachlich richtig arbeitet, prüft die Plattform nicht. Das gehört in den
  Healthcheck.

## Telegram-Bot

Für `stingrey97/telegram-tape-bot` gilt zusätzlich:

**Wie er heute läuft** (bis zur Anbindung an den Deployweg):

- Image `stingrey97/telegram-tape-bot:latest` von Docker Hub, fest eingetragen über seinen
  Digest. Eine andere Version als `latest` gibt es dort nicht. Gestartet wird `java -jar /app/telegram-tape-bot.jar`.
- Umgebungsvariablen: `DB_HOST` (JDBC-Adresse, `jdbc:mysql://mysql:3306/tape_bot_db`),
  `DB_USER`, `DB_PASSWORD`, `API_KEY` (Token des Bots).
- `API_KEY` und `DB_PASSWORD` liegen als Dateien unter `/run/secrets/api_key` und
  `/run/secrets/db_password`. Weil der Bot nur Umgebungsvariablen liest, setzt ein Startbefehl
  im Stack sie aus den Dateien.
- Datenbank: MySQL 8.0.46, Datenbank `tape_bot_db`, Benutzer `tape_bot_user`, Tabellen `tapes`,
  `user_states`, `users`.
- Die JDBC-Adresse gibt die Plattform ohne Parameter vor. Der Bot hängt nichts an.
- Der Bot holt Nachrichten per Long Polling ab und hat keinen Eingang von außen.

**Was sich mit der Überarbeitung ändern soll:**

- Das Image kommt aus der Pipeline zu GHCR, siehe oben.
- Der Bot liest Token und Passwort selbst aus den Dateien (`API_KEY_FILE`, `DB_PASSWORD_FILE`).
  Der Startbefehl im Stack entfällt dann.
- Er bleibt bei Long Polling. Für einen Webhook müsste Telegram die quantensichere
  Schlüsselaushandlung beherrschen; das ist nicht geprüft.
- Die Verbindung zur Datenbank erholt sich von selbst. Heute muss der Bot nach einem Neustart
  von MySQL von Hand neu gestartet werden.
- Der Aktivierungscode, den der Bot beim Start erzeugt, steht nicht mehr im Protokoll.
- Ein Healthcheck im Image, der Datenbank und Verbindung zu Telegram einschließt.
- MySQL wird auf 8.4 angehoben. Das macht die Plattform, zuerst in der Test-VM und mit frischem
  Backup. Der Bot muss mit 8.4 laufen (Treiber, Authentifizierung `caching_sha2_password`).
- Das Schema wird ab jetzt über Migrationen gepflegt. Die erste Migration beschreibt den
  heutigen Stand, damit die vorhandene Datenbank übernommen wird, ohne Daten anzufassen.

**Am Server geprüft (15.12.2026), für Migration und MySQL 8.4:**

- `tape_bot_user` und `root` melden sich schon heute mit `caching_sha2_password` an. Für 8.4
  muss am Benutzer nichts umgestellt werden.
- Der Server bietet TLS an, der Treiber nutzt es von sich aus. Solange der Bot TLS nicht
  abschaltet, braucht die Adresse kein `allowPublicKeyRetrieval=true`.
- Tabellen, Schlüssel, Fremdschlüssel und der Trigger `before_user_delete` stimmen mit
  `initDB.sql` im Repository des Bots überein. Der Benutzer `deleted` ist vorhanden.
- `initDB.sql` hat einen Fehler: Die letzte Anweisung füllt die Spalte `wants_abonnement`. Die
  Spalte heißt `subscription`. Die erste Migration muss den richtigen Namen verwenden und
  kommt ohne `CREATE DATABASE` und `USE` aus.
- `tape_bot_user` hat alle Rechte auf `tape_bot_db` und keine darüber hinaus. Die Tabelle von
  Flyway kann er also anlegen.
- Das Binärprotokoll von MySQL ist an, `log_bin_trust_function_creators` ist aus. Auf einer
  leeren Datenbank lehnt MySQL den Trigger aus der ersten Migration deshalb voraussichtlich ab
  (Fehler 1419). Die vorhandene Datenbank betrifft das nicht, dort läuft die erste Migration
  nicht. Für leere Datenbanken, etwa lokal, startet MySQL mit
  `--log-bin-trust-function-creators=1`. Die Plattform setzt das mit der Umstellung auf 8.4.

**Noch zu entscheiden:**

- Wie der erste Admin an seinen Aktivierungscode kommt, wenn der Code nicht mehr im Protokoll
  steht. Vorschlag der Plattform: Der Bot erzeugt den Code nur, solange es keinen Admin gibt,
  und legt ihn als Datei in `/tmp` ab. Gelesen wird er dann einmalig am Server.

**Geplant auf der Plattform, noch nicht gebaut:**

- Der Deployweg erlaubt bisher nur Stacks mit Hostnamen. Für den Bot kommt ein Stack ohne
  Hostnamen dazu; sein Stack zieht dann aus der Ansible-Rolle nach `stacks/telegram-bot/` um.

Bis dahin lässt sich der Bot normal entwickeln und in der Pipeline bauen. Ausgerollt wird die
erste neue Version, sobald die Plattform so weit ist.
