#!/usr/bin/env bash
set -Eeuo pipefail

# ==========================================================
# NanoPi R5C - WAN configuration and systemd recovery
# ==========================================================

WAN="enP2p33s0"
WAN_MAC="56:df:05:96:32:69"
WAN_IP="132.248.59.72/24"
GATEWAY="132.248.59.254"
DNS1="9.9.9.9"
DNS2="1.1.1.1"

NETPLAN_FILE="/etc/netplan/01-router.yaml"
DHCP_FILE="/etc/netplan/10-dhcp-all-interfaces.yaml"

SERVICE_NAME="router-network-fallback"
HELPER="/usr/local/sbin/${SERVICE_NAME}.sh"
UNIT="/etc/systemd/system/${SERVICE_NAME}.service"

BACKUP="/root/router-network-backup-$(date +%Y%m%d-%H%M%S)"

# ----------------------------------------------------------
# 1. Preflight
# ----------------------------------------------------------

if [[ $EUID -ne 0 ]]; then
    echo "Ejecuta el script con sudo:"
    echo "sudo bash $0"
    exit 1
fi

for cmd in netplan ip resolvectl systemctl; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "ERROR: No se encuentra el comando: $cmd"
        exit 1
    fi
done

if [[ ! -e "/sys/class/net/$WAN" ]]; then
    echo "ERROR: No existe la interfaz $WAN."
    ip -br link
    exit 1
fi

# No sobrescribir configuraciones Netplan desconocidas.
shopt -s nullglob
for file in /etc/netplan/*.yaml /etc/netplan/*.yml; do
    base="$(basename "$file")"

    case "$base" in
        01-router.yaml|10-dhcp-all-interfaces.yaml)
            ;;
        *)
            echo "ERROR: Configuración Netplan no contemplada:"
            echo "  $file"
            echo "Revisa ese archivo antes de continuar."
            exit 1
            ;;
    esac
done
shopt -u nullglob

# ----------------------------------------------------------
# 2. Backups
# ----------------------------------------------------------

mkdir -p "$BACKUP"
mkdir -p /etc/netplan

cp -a /etc/netplan "$BACKUP/netplan"

if [[ -e /etc/resolv.conf || -L /etc/resolv.conf ]]; then
    cp -a /etc/resolv.conf "$BACKUP/resolv.conf"
fi

echo "Respaldos guardados en: $BACKUP"

# ----------------------------------------------------------
# 3. Disable Armbian automatic DHCP configuration
# ----------------------------------------------------------

if [[ -f "$DHCP_FILE" ]]; then
    mv "$DHCP_FILE" "$BACKUP/10-dhcp-all-interfaces.yaml"
    echo "Configuración DHCP automática deshabilitada."
fi

# ----------------------------------------------------------
# 4. Configure Netplan
# ----------------------------------------------------------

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
        - $WAN_IP
      routes:
        - to: default
          via: $GATEWAY
      nameservers:
        addresses:
          - $DNS1
          - $DNS2
EOF

chmod 600 "$NETPLAN_FILE"

# ----------------------------------------------------------
# 5. Configure systemd-resolved
# ----------------------------------------------------------

mkdir -p /etc/systemd/resolved.conf.d

cat > /etc/systemd/resolved.conf.d/10-router-dns.conf <<EOF
[Resolve]
DNS=$DNS1 $DNS2
Domains=~.
DNSStubListener=yes
EOF

# ----------------------------------------------------------
# 6. Configure resolver symlink
# ----------------------------------------------------------

ln -sfn /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

# ----------------------------------------------------------
# 7. Create persistent recovery script
# ----------------------------------------------------------

cat > "$HELPER" <<'SCRIPT'
#!/usr/bin/env bash
set -Eeuo pipefail

WAN="enP2p33s0"
WAN_IP="132.248.59.72/24"
GATEWAY="132.248.59.254"

DNS1="9.9.9.9"
DNS2="1.1.1.1"

echo "Applying Netplan configuration..."
netplan generate
netplan apply

echo "Activating WAN interface..."
ip link set dev "$WAN" up
sleep 3

echo "Applying IPv4 address..."
ip addr replace "$WAN_IP" dev "$WAN"

echo "Applying default route..."
ip route replace default via "$GATEWAY" dev "$WAN"

echo "Configuring DNS..."
resolvectl dns "$WAN" "$DNS1" "$DNS2"
resolvectl domain "$WAN" '~.'
resolvectl default-route "$WAN" yes

echo "Network recovery completed."
SCRIPT

chmod 755 "$HELPER"

# ----------------------------------------------------------
# 8. Create systemd service
# ----------------------------------------------------------

cat > "$UNIT" <<EOF
[Unit]
Description=Router WAN Network Recovery
Wants=systemd-networkd.service systemd-resolved.service
After=systemd-networkd.service systemd-resolved.service
Before=network-online.target

[Service]
Type=oneshot
ExecStart=$HELPER
RemainAfterExit=yes
TimeoutStartSec=90

[Install]
WantedBy=multi-user.target
EOF

# ----------------------------------------------------------
# 9. Enable required services
# ----------------------------------------------------------

systemctl enable systemd-networkd.service
systemctl enable systemd-resolved.service

systemctl enable "$SERVICE_NAME.service"

# ----------------------------------------------------------
# 10. Validate Netplan before applying
# ----------------------------------------------------------

echo "Validating Netplan..."
netplan generate

# ----------------------------------------------------------
# 11. Activate configuration
# ----------------------------------------------------------

systemctl daemon-reload

systemctl restart systemd-networkd.service
systemctl restart systemd-resolved.service

# Run the recovery service immediately.
systemctl stop "$SERVICE_NAME.service" 2>/dev/null || true
systemctl reset-failed "$SERVICE_NAME.service" 2>/dev/null || true
systemctl start "$SERVICE_NAME.service"

# ----------------------------------------------------------
# 12. Diagnostics
# ----------------------------------------------------------

echo
echo "=========================================================="
echo "NETWORK CONFIGURATION"
echo "=========================================================="

ip -br addr show "$WAN"
ip route

echo
echo "=========================================================="
echo "DNS CONFIGURATION"
echo "=========================================================="

resolvectl status "$WAN"
ls -l /etc/resolv.conf

echo
echo "=========================================================="
echo "CONNECTIVITY TESTS"
echo "=========================================================="

ping -c 3 -W 2 "$GATEWAY" || true
ping -c 3 -W 2 1.1.1.1 || true
resolvectl query deb.debian.org || true

echo
echo "=========================================================="
echo "SYSTEMD SERVICE"
echo "=========================================================="

systemctl status "$SERVICE_NAME.service" --no-pager || true

echo
echo "=========================================================="
echo "CONFIGURATION FINISHED"
echo "=========================================================="

echo "Backup: $BACKUP"
echo "Service: $SERVICE_NAME.service"
echo
echo "Reinicia el router y comprueba que la conectividad persiste."
