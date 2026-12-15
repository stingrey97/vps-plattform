# Architekturentscheidungen (ADR)

Jede Entscheidung, die den Aufbau des Servers prägt, steht hier als kurze Notiz: Was war die
Frage, was wurde entschieden, was folgt daraus. Eine Entscheidung wird nicht umgeschrieben. Wenn
sie sich ändert, kommt eine neue Notiz dazu, und die alte bekommt den Status „ersetzt durch“.

| Nr. | Entscheidung | Status |
|---|---|---|
| [0001](0001-server-setup-mit-ansible.md) | Server-Setup als Code mit Ansible | angenommen |
| [0002](0002-nur-host-firewall.md) | Nur die Host-Firewall, keine Provider-Firewall | angenommen |
| [0003](0003-ssh-zugang.md) | SSH nur mit Schlüssel, eigener Admin-Benutzer, Port 22 | angenommen |
| [0004](0004-traefik-als-edge-router.md) | Traefik als einziger Einstiegspunkt, nur HTTPS | angenommen |
| [0005](0005-secrets-mit-sops-und-age.md) | Secrets verschlüsselt im Repository mit SOPS und age | angenommen |
| [0006](0006-deployment-per-ci-cd.md) | Deployment nur per CI/CD über einen eingeschränkten Benutzer | angenommen |
| [0007](0007-datenbank-je-anwendung.md) | Eine Datenbank je Anwendung im eigenen Stack | angenommen |
| [0008](0008-backup-mit-restic-nach-s3.md) | Backups mit restic nach AWS S3 | angenommen |
| [0009](0009-namensschema-und-dns.md) | Namensschema der Dienste und Wildcard im DNS | angenommen |
| [0010](0010-nur-quantensichere-tls-verbindungen.md) | Nur TLS 1.3 mit quantensicherer Schlüsselaushandlung | angenommen |
| [0011](0011-zustandspruefung-von-innen.md) | Der Server prüft sich selbst und meldet nach außen | angenommen |
| [0012](0012-dns-filter-ueber-doh.md) | DNS-Filter für die eigenen Geräte, erreichbar nur als DNS over HTTPS | angenommen |
