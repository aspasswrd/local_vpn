#!/usr/bin/env bash
set -euo pipefail

# Быстрый старт: собирает образ, запускает контейнер в фоне и ждёт localvpn.ovpn

IMAGE="${IMAGE:-localvpn}"
NAME="${CONTAINER_NAME:-localvpn}"
OUTPUT_DIR="${OUTPUT_DIR:-$(pwd)/output}"
PKI_DIR="${PKI_DIR:-$(pwd)/pki}"
PORT="${OVPN_PORT:-1194}"
PROTO="${OVPN_PROTO:-tcp}"

mkdir -p "${OUTPUT_DIR}" "${PKI_DIR}"

echo "[quickstart] Building image ${IMAGE}"
docker build -t "${IMAGE}" container

echo "[quickstart] Starting container ${NAME} on ${PROTO}:${PORT}"
docker rm -f "${NAME}" >/dev/null 2>&1 || true
docker run -d --name "${NAME}" \
  --cap-add=NET_ADMIN --device /dev/net/tun \
  --sysctl net.ipv4.ip_forward=1 \
  -p "${PORT}:${PORT}/${PROTO}" \
  -v "${OUTPUT_DIR}:/output" \
  -v "${PKI_DIR}:/etc/openvpn/pki" \
  -e OVPN_REMOTE="${OVPN_REMOTE:-127.0.0.1}" \
  -e OVPN_PORT="${PORT}" \
  -e OVPN_PROTO="${PROTO}" \
  -e OVPN_DNS="${OVPN_DNS:-1.1.1.1}" \
  -e OVPN_NETWORK="${OVPN_NETWORK:-10.99.0.0/24}" \
  "${IMAGE}"

echo "[quickstart] Waiting for localvpn.ovpn in ${OUTPUT_DIR}"
for _ in {1..20}; do
  if [[ -f "${OUTPUT_DIR}/localvpn.ovpn" ]]; then
    echo "[quickstart] localvpn.ovpn ready: ${OUTPUT_DIR}/localvpn.ovpn"
    exit 0
  fi
  sleep 1
done

echo "[quickstart] localvpn.ovpn not found yet. Check logs: docker logs -f ${NAME}"
exit 1
