#!/usr/bin/env bash
set -euo pipefail

VPN_NET=${VPN_NET:-10.99.0.0/24}
OUT_IFACE=${OUT_IFACE:-eth0}

echo "[nat] Applying NAT for ${VPN_NET} via ${OUT_IFACE}" 

iptables -t nat -C POSTROUTING -s "${VPN_NET}" -o "${OUT_IFACE}" -j MASQUERADE 2>/dev/null \
  || iptables -t nat -A POSTROUTING -s "${VPN_NET}" -o "${OUT_IFACE}" -j MASQUERADE

iptables -C FORWARD -s "${VPN_NET}" -j ACCEPT 2>/dev/null \
  || iptables -A FORWARD -s "${VPN_NET}" -j ACCEPT

iptables -C FORWARD -d "${VPN_NET}" -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null \
  || iptables -A FORWARD -d "${VPN_NET}" -m state --state RELATED,ESTABLISHED -j ACCEPT
