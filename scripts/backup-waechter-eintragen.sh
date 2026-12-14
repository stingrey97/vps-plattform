#!/usr/bin/env bash
#
# Trägt die Adresse des Wächters (healthchecks.io) verschlüsselt in ansible/secrets.sops.yaml ein.
# An diese Adresse meldet das nächtliche Backup Beginn und Ergebnis. Sie steht bei healthchecks.io
# auf der Seite des Checks unter "How To Ping" und sieht so aus: https://hc-ping.com/<lange Kennung>
#
#   scripts/backup-waechter-eintragen.sh

set -euo pipefail

DATEI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/ansible/secrets.sops.yaml"

while true; do
  read -rs -p "Adresse des Checks (Eingabe bleibt unsichtbar): " adresse; echo >&2
  adresse="${adresse//[[:space:]]/}"; adresse="${adresse%/}"
  [[ $adresse =~ ^https://hc-ping\.com/[0-9a-f-]{36}$ ]] && break
  echo "  Das passt nicht. Erwartet: https://hc-ping.com/ und danach 36 Zeichen. Eingegeben wurden ${#adresse} Zeichen." >&2
done

sops set "$DATEI" '["backup_ping_url"]' "$(printf '%s' "$adresse" | jq -Rs .)"
echo "Eingetragen in $DATEI."
