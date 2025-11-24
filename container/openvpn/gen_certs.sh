#!/usr/bin/env bash
set -euo pipefail

OPENVPN_DIR=/etc/openvpn
PKI_DIR="${OPENVPN_DIR}/pki"
EASYRSA_DIR="${OPENVPN_DIR}/easy-rsa"

if [[ -f "${PKI_DIR}/ca.crt" && -f "${PKI_DIR}/issued/server.crt" && -f "${PKI_DIR}/private/server.key" ]]; then
  echo "[gen_certs] PKI already exists, skipping generation"
  exit 0
fi

mkdir -p "${PKI_DIR}"

if [[ ! -d "${EASYRSA_DIR}" ]]; then
  cp -r /usr/share/easy-rsa "${EASYRSA_DIR}"
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

export EASYRSA_BATCH=1
export EASYRSA_PKI="${WORK_DIR}/pki"

pushd "${EASYRSA_DIR}" >/dev/null
./easyrsa init-pki
CA_CN="${EASYRSA_REQ_CN:-localvpn-ca}"
unset EASYRSA_REQ_CN
EASYRSA_REQ_CN="${CA_CN}" ./easyrsa build-ca nopass
./easyrsa build-server-full server nopass
./easyrsa build-client-full client nopass
openvpn --genkey secret "${EASYRSA_PKI}/ta.key"
popd >/dev/null

cp -a "${EASYRSA_PKI}/." "${PKI_DIR}/"
cp /opt/openvpn/dh.pem "${PKI_DIR}/dh.pem"

chmod 600 "${PKI_DIR}/private/"*.key "${PKI_DIR}/ta.key"
TARGET_UID="${LOCAL_UID:-$(stat -c %u "${OUTPUT_DIR:-/output}")}"
TARGET_GID="${LOCAL_GID:-$(stat -c %g "${OUTPUT_DIR:-/output}")}"
chown -R "${TARGET_UID}:${TARGET_GID}" "${PKI_DIR}"
echo "[gen_certs] PKI generated in ${PKI_DIR}"
