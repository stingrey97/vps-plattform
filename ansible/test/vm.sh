#!/usr/bin/env bash
#
# Lokale Test-VM für die Playbooks: Debian 13 mit 1 CPU und 1 GiB RAM, wie der echte Server.
#
#   ansible/test/vm.sh up      VM anlegen und starten (eine vorhandene nur starten)
#   ansible/test/vm.sh down    VM löschen
#   ansible/test/vm.sh reset   VM löschen und neu anlegen
#   ansible/test/vm.sh ip      Adresse, unter der der Mac die VM direkt erreicht
#
# Braucht Lima (brew install lima). Die VM ist per SSH unter 127.0.0.1:60022 erreichbar,
# passend zu ansible/inventory/test.yml.

set -euo pipefail

NAME=vps-test

up() {
  # Wegwerf-Schlüssel, der in der VM die Rolle des Pipeline-Schlüssels spielt
  local key; key="$(cd "$(dirname "$0")" && pwd)/.deploy-key"
  [[ -f $key ]] || ssh-keygen -q -t ed25519 -N '' -C deploy-test -f "$key"

  if limactl list --quiet | grep -qx "$NAME"; then
    limactl start "$NAME" 2>/dev/null || true
    echo "VM läuft. Direkte Adresse: $(ip_addr)"
    return
  fi
  limactl create --name "$NAME" --tty=false \
    --vm-type vz --cpus 1 --memory 1 --disk 20 \
    --network vzNAT --mount-none --containerd none \
    --set '.ssh.localPort = 60022' \
    template:debian-13
  limactl start "$NAME"
  # Wie beim Anbieter: root ist mit dem hinterlegten öffentlichen Schlüssel erreichbar.
  limactl shell --workdir / "$NAME" sh -c \
    'sudo install -d -m 700 /root/.ssh && sudo cp ~/.ssh/authorized_keys /root/.ssh/authorized_keys'
  echo "VM läuft. Direkte Adresse: $(ip_addr)"
}

down() {
  limactl delete --force "$NAME" 2>/dev/null || true
}

ip_addr() {
  limactl shell --workdir / "$NAME" ip -4 -o addr show lima0 | awk '{print $4}' | cut -d/ -f1
}

case "${1:-}" in
  up)    up ;;
  down)  down ;;
  reset) down; up ;;
  ip)    ip_addr ;;
  *)     sed -n '3,12p' "$0"; exit 1 ;;
esac
