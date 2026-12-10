#!/usr/bin/env bash
set -Eeuo pipefail

# ==========================================================
# NanoPi R5C - Configuración WAN persistente
# Netplan + systemd-networkd + systemd-resolved
# ==========================================================

WAN="enP2p33s0"
WAN_MAC="56:df:05:96:32:69"

WAN_ADDRESS="132.248.59.72/24"
WAN_GATEWAY="132.248.59.254"

DNS_PRIMARY="9.9.9.9"
DNS_SECONDARY="1.1.1.1"

NETPLAN_DIR="/etc/netplan"
RESOLVED_DIR="/etc/systemd/resolved.conf.d"

NETPLAN_FILE="$NETPLAN_DIR/01-router.yaml"
DNS_FILE="$RESOLVED_DIR/10-router-dns.conf"

if [[ "$EUID" -ne 0 ]]; then
    echo "Ejecuta como root: sudo $0"
    exit 1
fi

for cmd in netplan systemctl networkctl resolvectl ip; do
    command -v "$cmd" >/dev/null || {
        echo "ERROR: no se encuentra $cmd"
        exit 1
    }
done

if ! ip link show "$WAN" >/dev/null 2>&1; then
    echo "ERROR: no existe la interfaz $WAN"
    exit 1
fi

BACKUP="/root/wan-backup-$(date +%Y%m%d-%H%M%S)"

echo "==> 1. Creando respaldo"

mkdir -p "$BACKUP/netplan" "$BACKUP/resolved"

cp -a "$NETPLAN_DIR/." "$BACKUP/netplan/"

if [[ -f "$DNS_FILE" ]]; then
    cp -a "$DNS_FILE" "$BACKUP/resolved/"
fi

if [[ -e /etc/resolv.conf || -L /etc/resolv.conf ]]; then
    cp -a /etc/resolv.conf "$BACKUP/"
fi

echo "Respaldo: $BACKUP"

echo "==> 2. Desactivando DHCP automático de Armbian"

if [[ -f "$NETPLAN_DIR/10-dhcp-all-interfaces.yaml" ]]; then
    mv "$NETPLAN_DIR/10-dhcp-all-interfaces.yaml" \
       "$BACKUP/10-dhcp-all-interfaces.yaml.disabled"
fi

# No permitir configuraciones adicionales que puedan competir
# con la configuración WAN.
for file in "$NETPLAN_DIR"/*.yaml "$NETPLAN_DIR"/*.yml; do
    [[ -e "$file" ]] || continue

    if [[ "$file" != "$NETPLAN_FILE" ]]; then
        echo "ERROR: configuración Netplan adicional: $file"
        echo "Revisa el archivo antes de continuar."
        exit 1
    fi
done

echo "==> 3. Configurando WAN mediante Netplan"

cat > "$NETPLAN_FILE" <<EOF
network:
  version: 2
  renderer: networkd

  ethernets:
    wan:
      match:
        macaddress: "$WAN_MAC"
      dhcp4: false
      dhcp6: false
      accept-ra: true
      addresses:
        - "$WAN_ADDRESS"
      routes:
        - to: default
          via: "$WAN_GATEWAY"
      nameservers:
        addresses:
          - "$DNS_PRIMARY"
          - "$DNS_SECONDARY"
EOF

chmod 600 "$NETPLAN_FILE"

echo "==> 4. Configurando DNS persistente"

mkdir -p "$RESOLVED_DIR"

cat > "$DNS_FILE" <<EOF
[Resolve]
DNS=$DNS_PRIMARY $DNS_SECONDARY
Domains=~.
DNSStubListener=yes
EOF

chmod 644 "$DNS_FILE"

echo "==> 5. Activando servicios"

systemctl enable --now systemd-networkd
systemctl enable --now systemd-resolved

echo "==> 6. Configurando resolv.conf"

if [[ ! -e /run/systemd/resolve/stub-resolv.conf ]]; then
    echo "ERROR: systemd-resolved no generó stub-resolv.conf"
    exit 1
fi

ln -sfn /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

echo "==> 7. Validando Netplan"

netplan generate

echo "==> 8. Aplicando configuración"

netplan apply

sleep 5

echo "==> 9. Comprobando WAN"

ip -br addr
ip route

echo
echo "==> Comprobando administración de interfaz"

networkctl status --no-pager "$WAN"

echo
echo "==> Comprobando DNS"

resolvectl status "$WAN"

echo
echo "==> Prueba de conectividad IP"

ping -c 4 -W 2 1.1.1.1

echo
echo "==> Prueba DNS"

resolvectl query deb.debian.org

echo
echo "==> Prueba HTTPS"

curl -I --connect-timeout 10 https://deb.debian.org

echo
echo "Configuración aplicada."
echo "Respaldo: $BACKUP"
echo
echo "IMPORTANTE: reinicia para comprobar la persistencia."
