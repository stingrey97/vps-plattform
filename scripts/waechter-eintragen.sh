#!/usr/bin/env bash
#
# Trägt die Adresse eines Checks beim Wächter (healthchecks.io) verschlüsselt in
# ansible/secrets.sops.yaml ein. Es gibt zwei Checks mit je eigener Adresse:
#
#   scripts/waechter-eintragen.sh backup    das nächtliche Backup meldet Beginn und Ergebnis
#   scripts/waechter-eintragen.sh zustand   die Zustandsprüfung schickt ihr Lebenszeichen
#
# Die Adresse steht bei healthchecks.io auf der Seite des Checks unter "How To Ping" und sieht so
# aus: https://hc-ping.com/<lange Kennung>

set -euo pipefail

case "${1:-}" in
  backup|zustand) schluessel="${1}_ping_url" ;;
  *) echo "Aufruf: $0 backup|zustand" >&2; exit 2 ;;
esac

DATEI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/ansible/secrets.sops.yaml"

while true; do
  read -rs -p "Adresse des Checks für „$1“ (Eingabe bleibt unsichtbar): " adresse; echo >&2
  adresse="${adresse//[[:space:]]/}"; adresse="${adresse%/}"
  [[ $adresse =~ ^https://hc-ping\.com/[0-9a-f-]{36}$ ]] && break
  echo "  Das passt nicht. Erwartet: https://hc-ping.com/ und danach 36 Zeichen. Eingegeben wurden ${#adresse} Zeichen." >&2
done

sops set "$DATEI" "[\"$schluessel\"]" "$(printf '%s' "$adresse" | jq -Rs .)"
echo "Eingetragen als $schluessel in $DATEI."
