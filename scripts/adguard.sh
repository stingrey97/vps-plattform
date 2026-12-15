#!/usr/bin/env bash
#
# Verwaltet die Geräte, die den DNS-Filter (AdGuard Home) benutzen dürfen, und das Kennwort
# seiner Oberfläche. Alles Geheime landet verschlüsselt in ansible/secrets.sops.yaml und wird
# nie angezeigt.
#
#   scripts/adguard.sh anlegen <name>       Gerät anlegen und sein Profil schreiben
#   scripts/adguard.sh profil <name>        Profil eines Geräts erneut schreiben
#   scripts/adguard.sh entfernen <name>     Gerät sperren
#   scripts/adguard.sh liste                Namen der Geräte
#   scripts/adguard.sh kennwort             Kennwort der Oberfläche neu erzeugen
#   scripts/adguard.sh kennwort-kopieren    Kennwort in die Zwischenablage legen
#
# Jedes Gerät bekommt eine eigene, zufällige Kennung. Sie steht im Pfad seiner DNS-Adresse und
# ist sein Geheimnis: Nur Abfragen mit einer bekannten Kennung werden beantwortet. Das Profil
# unter profile/<name>.mobileconfig enthält diese Adresse und gehört deshalb nicht ins Repository.
#
# Nach anlegen, entfernen und kennwort die Änderung einspielen:
#
#   cd ansible && ansible-playbook -i inventory/production.yml site.yml --tags adguard

set -euo pipefail
umask 077

WURZEL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATEI="$WURZEL/ansible/secrets.sops.yaml"
HOST="$(awk '/^adguard_host:/{print $2}' "$WURZEL/ansible/inventory/group_vars/all/main.yml")"
EINSPIELEN="Jetzt einspielen:  cd ansible && ansible-playbook -i inventory/production.yml site.yml --tags adguard"

geraete() { sops -d --extract '["adguard_geraete"]' --output-type json "$DATEI" 2>/dev/null || echo '[]'; }
# Werte gehen über die Standardeingabe an sops, damit sie in keiner Prozessliste stehen.
setze() { sops set --value-stdin "$DATEI" "$1"; }
pruefe_name() {
  [[ ${1:-} =~ ^[a-z0-9]([a-z0-9-]{0,28}[a-z0-9])?$ ]] \
    || { echo "Der Name besteht aus Kleinbuchstaben, Ziffern und Bindestrichen, höchstens 30 Zeichen, etwa: iphone-vincent" >&2; exit 2; }
}

# PayloadScope "System": macOS installiert ein DNS-Profil nur für das ganze Gerät, nicht für
# einen einzelnen Benutzer. Ohne die Angabe scheitert die Installation mit einer Meldung über
# einen „VPN-Dienst“. iOS kennt nur das ganze Gerät und übergeht die Angabe.
schreibe_profil() {
  local name="$1" id ziel
  id="$(geraete | jq -r --arg n "$name" '.[] | select(.name == $n) | .id')"
  [[ -n $id ]] || { echo "Ein Gerät namens „$name“ gibt es nicht." >&2; exit 1; }
  mkdir -p "$WURZEL/profile"
  ziel="$WURZEL/profile/$name.mobileconfig"
  cat > "$ziel" <<PROFIL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>PayloadContent</key>
  <array>
    <dict>
      <key>DNSSettings</key>
      <dict>
        <key>DNSProtocol</key>
        <string>HTTPS</string>
        <key>ServerURL</key>
        <string>https://$HOST/dns-query/$id</string>
      </dict>
      <key>PayloadDisplayName</key>
      <string>DNS-Filter $HOST</string>
      <key>PayloadIdentifier</key>
      <string>com.terzenbach.dns.$name.dns</string>
      <key>PayloadType</key>
      <string>com.apple.dnsSettings.managed</string>
      <key>PayloadUUID</key>
      <string>$(uuidgen)</string>
      <key>PayloadVersion</key>
      <integer>1</integer>
    </dict>
  </array>
  <key>PayloadDescription</key>
  <string>Leitet DNS-Abfragen dieses Geräts verschlüsselt an den eigenen Filter gegen Werbung und Tracking.</string>
  <key>PayloadDisplayName</key>
  <string>DNS-Filter $HOST ($name)</string>
  <key>PayloadIdentifier</key>
  <string>com.terzenbach.dns.$name</string>
  <key>PayloadRemovalDisallowed</key>
  <false/>
  <key>PayloadScope</key>
  <string>System</string>
  <key>PayloadType</key>
  <string>Configuration</string>
  <key>PayloadUUID</key>
  <string>$(uuidgen)</string>
  <key>PayloadVersion</key>
  <integer>1</integer>
</dict>
</plist>
PROFIL
  plutil -lint -s "$ziel"
  echo "Profil geschrieben: profile/$name.mobileconfig"
}

case "${1:-}" in
  anlegen)
    pruefe_name "${2:-}"
    liste="$(geraete)"
    if jq -e --arg n "$2" 'any(.[]; .name == $n)' <<<"$liste" >/dev/null; then
      echo "Das Gerät „$2“ gibt es schon. Sein Profil schreibt: $0 profil $2" >&2; exit 1
    fi
    # Ein Buchstabe vorweg: Eine Kennung aus zwölf Hex-Zeichen hielte AdGuard Home für eine MAC-Adresse.
    id="g$(openssl rand -hex 12)"
    uid="$(uuidgen | tr 'A-Z' 'a-z')"
    jq -nc --arg n "$2" --arg i "$id" --arg u "$uid" '{name: $n, id: $i, uid: $u}' \
      | setze "[\"adguard_geraete\"][$(jq length <<<"$liste")]"
    echo "Gerät „$2“ angelegt."
    schreibe_profil "$2"
    echo "$EINSPIELEN"
    ;;
  profil)
    pruefe_name "${2:-}"
    schreibe_profil "$2"
    ;;
  entfernen)
    pruefe_name "${2:-}"
    liste="$(geraete)"
    stelle="$(jq -r --arg n "$2" 'map(.name) | index($n) // empty' <<<"$liste")"
    [[ -n $stelle ]] || { echo "Ein Gerät namens „$2“ gibt es nicht." >&2; exit 1; }
    sops unset "$DATEI" "[\"adguard_geraete\"][$stelle]"
    [[ -f "$WURZEL/profile/$2.mobileconfig" ]] && rm "$WURZEL/profile/$2.mobileconfig"
    echo "Gerät „$2“ entfernt. Gesperrt ist es erst nach dem Einspielen."
    echo "$EINSPIELEN"
    ;;
  liste)
    geraete | jq -r '.[].name'
    ;;
  kennwort)
    kennwort="$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | cut -c1-28)"
    hash="$(printf '%s' "$kennwort" | htpasswd -niB -C 10 x | head -n 1 | cut -d: -f2-)"
    [[ ${#kennwort} == 28 && $hash == '$2'* ]] || { echo "Das Kennwort ließ sich nicht erzeugen." >&2; exit 1; }
    printf '%s' "$kennwort" | jq -Rs . | setze '["adguard_admin_password"]'
    printf '%s' "$hash" | jq -Rs . | setze '["adguard_admin_password_hash"]'
    echo "Neues Kennwort erzeugt und verschlüsselt eingetragen. In die Zwischenablage: $0 kennwort-kopieren"
    echo "$EINSPIELEN"
    ;;
  kennwort-kopieren)
    sops -d --extract '["adguard_admin_password"]' "$DATEI" | pbcopy
    echo "Das Kennwort liegt in der Zwischenablage. Benutzername: admin"
    ;;
  *)
    sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'; exit 2
    ;;
esac
