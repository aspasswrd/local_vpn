#!/usr/bin/env bash
set -euo pipefail

OPENVPN_DIR=/etc/openvpn
PKI_DIR="${OPENVPN_DIR}/pki"
OUTPUT_DIR="${OUTPUT_DIR:-/output}"
DNS_PID=""

: "${OVPN_PORT:=1194}"
: "${OVPN_PROTO:=tcp}"
: "${OVPN_DNS:=1.1.1.1}"
: "${OVPN_REMOTE:=127.0.0.1}"
: "${OVPN_NETWORK:=10.99.0.0/24}"
: "${ENABLE_NAT:=1}"
: "${OUT_IFACE:=}"

mkdir -p "${PKI_DIR}" "${OUTPUT_DIR}" /var/log/openvpn

mask_from_prefix() {
  local p="$1"
  case "$p" in
    24) echo "255.255.255.0" ;;
    23) echo "255.255.254.0" ;;
    22) echo "255.255.252.0" ;;
    21) echo "255.255.248.0" ;;
    20) echo "255.255.240.0" ;;
    19) echo "255.255.224.0" ;;
    18) echo "255.255.192.0" ;;
    17) echo "255.255.128.0" ;;
    16) echo "255.255.0.0" ;;
    30) echo "255.255.255.252" ;;
    29) echo "255.255.255.248" ;;
    28) echo "255.255.255.240" ;;
    27) echo "255.255.255.224" ;;
    26) echo "255.255.255.192" ;;
    25) echo "255.255.255.128" ;;
    *)  echo "255.255.255.0" ;;
  esac
}

CIDR_NET="${OVPN_NETWORK%/*}"
CIDR_PREFIX="${OVPN_NETWORK#*/}"
CIDR_MASK="$(mask_from_prefix "${CIDR_PREFIX}")"

ensure_pki() {
  local required=(ca.crt issued/server.crt private/server.key issued/client.crt private/client.key ta.key dh.pem)
  local missing=0
  for f in "${required[@]}"; do
    if [[ ! -f "${PKI_DIR}/${f}" ]]; then
      missing=1
      break
    fi
  done

  if [[ "${missing}" -eq 0 ]]; then
    echo "[entrypoint] PKI already present"
    return
  fi

  echo "[entrypoint] Generating PKI and certificates"
  /opt/openvpn/gen_certs.sh
}

render_server_conf() {
  local conf="${OPENVPN_DIR}/server.conf"
  cp /opt/openvpn/server.conf "${conf}"
  sed -i \
    -e "s/^port .*/port ${OVPN_PORT}/" \
    -e "s/^proto .*/proto ${OVPN_PROTO}/" \
    -e "s/^server .*/server ${CIDR_NET} ${CIDR_MASK}/" \
    -e "s/push \"dhcp-option DNS .*/push \"dhcp-option DNS ${OVPN_DNS}\"/" \
    "${conf}"
}

start_nat() {
  if [[ -z "${OUT_IFACE}" ]]; then
    OUT_IFACE="$(ip -4 route show default | awk '{print $5}' | head -n1)"
  fi

  if [[ "${ENABLE_NAT}" == "1" ]]; then
    echo "[entrypoint] Enabling NAT rules"
    if ! sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1; then
      if [[ -w /proc/sys/net/ipv4/ip_forward ]]; then
        echo 1 > /proc/sys/net/ipv4/ip_forward 2>/dev/null || true
      else
        echo "[entrypoint] Warning: cannot set ip_forward (read-only), assuming preset by runtime"
      fi
    fi
    OUT_IFACE="${OUT_IFACE}" VPN_NET="${OVPN_NETWORK}" /opt/iptables/nat.sh
  else
    echo "[entrypoint] NAT disabled (ENABLE_NAT!=1)"
  fi
}

start_dnsmasq() {
  if [[ "${ENABLE_DNSMASQ:-1}" == "1" ]]; then
    echo "[entrypoint] Starting dnsmasq"
    dnsmasq --keep-in-foreground --conf-file=/etc/dnsmasq.conf --log-facility=- &
    DNS_PID=$!
  else
    echo "[entrypoint] dnsmasq disabled (ENABLE_DNSMASQ!=1)"
  fi
}

generate_client_ovpn() {
  local ovpn_file="${OUTPUT_DIR%/}/localvpn.ovpn"
  local uid gid
  uid="${LOCAL_UID:-$(stat -c %u "${OUTPUT_DIR}")}"
  gid="${LOCAL_GID:-$(stat -c %g "${OUTPUT_DIR}")}"
  cat > "${ovpn_file}" <<EOF_CONF
client
dev tun-localvpn
proto ${OVPN_PROTO}
remote ${OVPN_REMOTE} ${OVPN_PORT}
nobind
persist-key
persist-tun
remote-cert-tls server
resolv-retry infinite
verb 3
<ca>
$(cat "${PKI_DIR}/ca.crt")
</ca>
<cert>
$(cat "${PKI_DIR}/issued/client.crt")
</cert>
<key>
$(cat "${PKI_DIR}/private/client.key")
</key>
key-direction 1
<tls-auth>
$(cat "${PKI_DIR}/ta.key")
</tls-auth>
auth SHA256
cipher AES-256-GCM
EOF_CONF
  chmod 600 "${ovpn_file}"
  chown "${uid}:${gid}" "${ovpn_file}" 2>/dev/null || true
  echo "[entrypoint] Wrote client config to ${ovpn_file}"
}

cleanup() {
  if [[ -n "${DNS_PID}" ]]; then
    kill "${DNS_PID}" 2>/dev/null || true
  fi
}

trap cleanup EXIT

ensure_pki
render_server_conf
generate_client_ovpn
start_nat
start_dnsmasq

echo "[entrypoint] Starting OpenVPN on ${OVPN_PROTO}:${OVPN_PORT}"
exec openvpn --config "${OPENVPN_DIR}/server.conf"
