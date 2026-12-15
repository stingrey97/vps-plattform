# Notfallzugang

Was zu tun ist, wenn der normale Weg auf den Server versperrt ist oder ein Zugang in falsche
Hände geraten sein könnte.

Der normale Weg ist `ssh vps` als `vterzenbach` mit dem Schlüssel vom Mac
([ADR 0003](../adr/0003-ssh-zugang.md)). Der Notfallweg ist die **Konsole im Kundenbereich des
Anbieters**: Bildschirm und Tastatur des Servers im Browser, unabhängig von Netzwerk, Firewall
und sshd. Anmeldung dort als `root` mit dem Passwort aus dem Passwort-Manager.

**Stand 14.12.2026:** Die Anmeldung an der Konsole ist bei der Neuinstallation benutzt worden.
Die Abläufe unten sind nicht als Übung durchgespielt.

## SSH antwortet nicht mehr

Zuerst von außen eingrenzen:

```bash
nc -vz -G 5 "$(ssh -G vps | awk '/^hostname /{print $2}')" 22
```

- **Der Port ist offen, die Anmeldung scheitert:** `ssh -v vps` zeigt, woran. Meist fehlt der
  Schlüssel im Agent, oder die Firewall bremst zu viele Versuche in kurzer Zeit; dann eine
  Minute warten.
- **Der Port ist zu:** an die Konsole.

An der Konsole, als root:

| Befehl | Zeigt |
|---|---|
| `systemctl status ssh` | ob sshd läuft |
| `sshd -t` | Fehler in der Konfiguration von sshd |
| `journalctl -u ssh -n 50` | warum Anmeldungen abgewiesen werden |
| `nft list table inet hostfw` | die Regeln der Firewall |

Liegt es an der Firewall, nimmt dieser Befehl sie vorübergehend heraus:

```bash
systemctl stop nftables
```

Er entfernt nur die Regeln des Servers und lässt die von Docker stehen. Danach ist SSH wieder
erreichbar, und der saubere Zustand kommt vom Mac:

```bash
ansible-playbook -i inventory/production.yml site.yml
```

`site.yml` schreibt Firewall und sshd neu und startet beide. Von Hand am Server geänderte
Einstellungen gehen dabei verloren, und das ist gewollt.

## Der SSH-Schlüssel ist weg

Etwa weil der Mac verloren oder defekt ist. Der Server läuft weiter, es kommt nur niemand mehr
hinauf.

1. Auf dem neuen Rechner einen Schlüssel erzeugen:

   ```bash
   ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_vps_2026
   ```

2. Den öffentlichen Teil an der Konsole als root hinterlegen. Die Konsole kennt keine
   Zwischenablage, die Zeile ist abzutippen:

   ```bash
   nano /home/vterzenbach/.ssh/authorized_keys
   ```

3. Vom neuen Rechner `ssh vps` testen. Für jeden weiteren Lauf von Ansible braucht es dort
   außerdem die Sicherungskopie des age-Schlüssels.

Ist das Abtippen zu fehleranfällig oder fehlt auch der age-Schlüssel: Server neu aufbauen, siehe
[Server neu aufbauen](server-neu-aufbauen.md). Bei der Installation hinterlegt der Anbieter den
neuen Schlüssel selbst.

War der Mac nicht defekt, sondern gestohlen, gilt zusätzlich der nächste Abschnitt.

## Ein Zugang könnte bekannt geworden sein

Erst ersetzen, dann nach der Ursache suchen. Was wo erneuert wird:

| Zugang | Erneuern | Danach |
|---|---|---|
| SSH-Schlüssel des Admins | neuen Schlüssel erzeugen; den öffentlichen Teil in `/home/vterzenbach/.ssh/authorized_keys` eintragen und den alten Eintrag dort löschen. Solange der alte Schlüssel noch gilt per `ssh vps`, sonst an der Konsole | mit dem alten Schlüssel die Anmeldung versuchen: Sie muss scheitern |
| Schlüssel einer Pipeline | neuen erzeugen, in `deploy_ssh_public_keys` tauschen, bei GitHub als `DEPLOY_SSH_KEY` hinterlegen | `site.yml --tags deploy` |
| Token des Telegram-Bots | bei Telegram im BotFather widerrufen und neu ausstellen | in `secrets.sops.yaml` eintragen, `site.yml --tags telegram_bot` |
| Zugriffsschlüssel für den Bucket | bei AWS löschen und neu ausstellen, siehe [Backup und Restore](backup-und-restore.md#einrichtung-des-ziels-bei-aws) | `site.yml --tags backup` |
| Adressen der beiden Checks beim Wächter | bei healthchecks.io den Check neu anlegen | [waechter-eintragen.sh](../../scripts/waechter-eintragen.sh) mit `backup` oder `zustand`, dann `site.yml --tags backup,zustand` |
| Root-Passwort | an der Konsole oder per `ssh -t vps sudo passwd root` | in den Passwort-Manager |
| age-Schlüssel | neuen erzeugen, `.sops.yaml` anpassen, `sops updatekeys` | **alle** Secrets oben ebenfalls erneuern: Wer den alten Schlüssel hat, liest sie aus dem Verlauf des Repositorys |

Secrets bearbeiten: `sops ansible/secrets.sops.yaml`.

Ein Secret, das einmal im Klartext in einem Commit stand, gilt als bekannt und wird ersetzt
([ADR 0005](../adr/0005-secrets-mit-sops-und-age.md)). Es aus dem Verlauf zu löschen reicht
nicht.

## Der Server startet nicht mehr

Die Konsole zeigt den Startvorgang. Bleibt Debian mit einer Notfall-Shell stehen, verlangt sie
das Root-Passwort. Lässt sich die Ursache dort nicht beheben, ist der Neuaufbau der schnellere
Weg: Der Server enthält nichts, was nicht im Repository oder im Backup liegt.

→ [Server neu aufbauen](server-neu-aufbauen.md)

## Der Server ist da, aber ihm ist nicht mehr zu trauen

Bei Verdacht auf einen Einbruch nicht reparieren, sondern neu aufbauen und **alle** Zugänge aus
der Tabelle oben ersetzen. Die Datenbank kommt aus einem Stand des Backups von vor dem
Vorfall, nicht aus dem letzten.
