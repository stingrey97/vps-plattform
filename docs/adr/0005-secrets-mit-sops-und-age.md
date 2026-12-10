# 0005: Secrets verschlüsselt im Repository mit SOPS und age

Status: angenommen (10.12.2026)

## Kontext

Der Server soll sich allein aus dem Repository neu aufbauen lassen. Dazu gehören Zugangsdaten:
Datenbank-Passwörter, das Token des Telegram-Bots, der Schlüssel für das Backup. Das Repository
soll öffentlich werden. Auf dem alten Server lagen Secrets als Dateien, die jeder Benutzer lesen
konnte.

## Entscheidung

Secrets liegen verschlüsselt im Repository, in Dateien mit der Endung `.sops.yaml`. Verschlüsselt
wird mit SOPS und einem age-Schlüssel. Der private Schlüssel liegt nur auf dem Mac und in einer
gesicherten Kopie, nie im Repository und nie auf dem Server.

- Ansible entschlüsselt beim Ausrollen und legt die Secrets auf dem Server als Dateien ab, die
  nur root lesen kann.
- Klartext-Secrets sind über `.gitignore` ausgeschlossen.
- Vor jedem Commit und in der Pipeline prüft ein Scanner (gitleaks), ob doch ein Secret im
  Klartext dabei ist.

Betrachtete Alternative: **Ansible Vault.** Es verschlüsselt ganze Dateien, sodass im Verlauf
nicht erkennbar ist, welcher Wert sich geändert hat. SOPS verschlüsselt nur die Werte und lässt
die Schlüsselnamen lesbar.

## Folgen

- Das Repository enthält alles, was für einen Neuaufbau nötig ist, und kann trotzdem öffentlich sein.
- Geht der age-Schlüssel verloren, sind alle Secrets neu zu erzeugen. Er braucht eine eigene Sicherung.
- Ein Secret, das einmal im Klartext eingecheckt wurde, gilt als bekannt und wird ersetzt.
