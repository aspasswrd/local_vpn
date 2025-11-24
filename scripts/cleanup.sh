#!/usr/bin/env bash
set -euo pipefail

NAME="${CONTAINER_NAME:-localvpn}"
ALT_NAME="${ALT_CONTAINER_NAME:-localvpn-dev}"
OUTPUT_DIR="${OUTPUT_DIR:-$(pwd)/output}"
PKI_DIR="${PKI_DIR:-$(pwd)/pki}"

stop_container() {
  local cname="$1"
  if docker ps -a --format '{{.Names}}' | grep -qx "$cname"; then
    echo "[cleanup] Stopping container $cname"
    docker stop "$cname" >/dev/null 2>&1 || true
    docker rm "$cname" >/dev/null 2>&1 || true
  fi
}

clean_dir() {
  local dir="$1"
  mkdir -p "$dir"
  echo "[cleanup] Cleaning $dir"
  find "$dir" -mindepth 1 ! -name '.gitkeep' -exec rm -rf {} +
}

stop_container "$NAME"
[[ "$ALT_NAME" != "$NAME" ]] && stop_container "$ALT_NAME"

clean_dir "$OUTPUT_DIR"
clean_dir "$PKI_DIR"

echo "[cleanup] Done"
