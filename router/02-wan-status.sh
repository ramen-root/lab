#!/usr/bin/env bash
set -u

echo "===== INTERFACES ====="
ip -br addr

echo
echo "===== RUTAS ====="
ip route

echo
echo "===== CONECTIVIDAD IP ====="
ping -c 4 1.1.1.1

echo
echo "===== CONFIGURACIÓN DNS ====="
resolvectl status

echo
echo "===== RESOLUCIÓN DNS ====="
resolvectl query deb.debian.org

echo
echo "===== CONECTIVIDAD HTTPS ====="
curl -I --connect-timeout 10 https://deb.debian.org

echo
echo "===== ESTADO APT ====="
apt-get update
