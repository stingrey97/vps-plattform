#!/usr/bin/env bash
#
# Trägt den Zugang zum Backup-Bucket verschlüsselt in ansible/secrets.sops.yaml ein.
# Abgefragt werden der Name des Buckets und der Zugriffsschlüssel des Benutzers vps-backup
# (AWS-Konsole: IAM > Benutzer > Zugriffsschlüssel erstellen, oder scripts/aws-backup-einrichten.sh).
# Die beiden Teile des Schlüssels erscheinen weder auf dem Bildschirm noch im Verlauf der Shell.
#
#   scripts/backup-zugang-eintragen.sh

set -euo pipefail

DATEI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/ansible/secrets.sops.yaml"

frage() {  # frage <Text> <Muster> <Erwartung> [sichtbar]: liest (verdeckt), bis die Eingabe zum Muster passt
  local wert
  while true; do
    if [[ ${4:-} == sichtbar ]]; then read -r -p "$1: " wert; else read -rs -p "$1 (Eingabe bleibt unsichtbar): " wert; echo >&2; fi
    wert="${wert//[[:space:]]/}"
    [[ $wert =~ $2 ]] && { printf '%s' "$wert"; return; }
    echo "  Das passt nicht. Erwartet: $3. Eingegeben wurden ${#wert} Zeichen." >&2
  done
}
trage_ein() { sops set "$DATEI" "[\"$1\"]" "$(printf '%s' "$2" | jq -Rs .)"; }

bucket=$(frage "Name des Buckets" '^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$' "3 bis 63 Zeichen aus a-z, 0-9, Punkt und Bindestrich" sichtbar)
id=$(frage "Zugriffsschlüssel" '^[A-Z0-9]{16,128}$' "20 Zeichen, nur Großbuchstaben und Ziffern, beginnt mit AKIA")
schluessel=$(frage "Geheimer Zugriffsschlüssel" '^[A-Za-z0-9/+]{40}$' "40 Zeichen")

trage_ein backup_s3_bucket "$bucket"
trage_ein backup_aws_access_key_id "$id"
trage_ein backup_aws_secret_access_key "$schluessel"
echo "Eingetragen in $DATEI."
