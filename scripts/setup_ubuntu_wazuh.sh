#!/usr/bin/env bash
# Automated Wazuh 4.14 All-in-One installer for the miniSOC Ubuntu Server VM.
# Run inside the Ubuntu VM as root/sudo, or stream from Windows over SSH:
#   ssh socadmin@<WAZUH_IP> "sudo bash -s" < scripts/setup_ubuntu_wazuh.sh

set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "ERROR: Please run this script with sudo (e.g. sudo bash setup_ubuntu_wazuh.sh)." >&2
  exit 1
fi

WORK_DIR="${WAZUH_WORK_DIR:-/root}"
mkdir -p "${WORK_DIR}"
cd "${WORK_DIR}"

TOTAL_RAM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
echo "[miniSOC] Detected Ubuntu VM RAM: ${TOTAL_RAM_MB} MB"

if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet wazuh-manager; then
  echo "[miniSOC] wazuh-manager is already active; skipping re-installation."
else
  echo "[miniSOC] Updating apt and ensuring curl/tar are installed..."
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y curl tar

  if [[ ! -f "${WORK_DIR}/wazuh-install.sh" ]]; then
    echo "[miniSOC] Downloading Wazuh 4.14 All-in-One installer..."
    curl -sO https://packages.wazuh.com/4.14/wazuh-install.sh
    chmod +x "${WORK_DIR}/wazuh-install.sh"
  fi

  if [[ "${TOTAL_RAM_MB}" -lt 7500 ]]; then
    echo "[miniSOC] RAM < 7.5 GB; running wazuh-install.sh -a -i ..."
    bash "${WORK_DIR}/wazuh-install.sh" -a -i
  else
    echo "[miniSOC] Running wazuh-install.sh -a ..."
    bash "${WORK_DIR}/wazuh-install.sh" -a
  fi
fi

TAR_FILE=""
for candidate in "${WORK_DIR}/wazuh-install-files.tar" "./wazuh-install-files.tar" "/root/wazuh-install-files.tar"; do
  if [[ -f "${candidate}" ]]; then
    TAR_FILE="${candidate}"
    break
  fi
done

ADMIN_PASS="<check wazuh-install-files.tar>"
if [[ -n "${TAR_FILE}" ]]; then
  PASS_ENTRY=$(tar -tf "${TAR_FILE}" | grep -m1 'wazuh-passwords\.txt$' || true)
  if [[ -n "${PASS_ENTRY}" ]]; then
    PASS_CONTENT=$(tar -O -xf "${TAR_FILE}" "${PASS_ENTRY}" 2>/dev/null || true)
    PARSED_PASS=$(echo "${PASS_CONTENT}" | awk -F"'" '/indexer_username: .*admin/{found=1; next} found && /indexer_password:/{print $2; exit}')
    if [[ -z "${PARSED_PASS}" ]]; then
      PARSED_PASS=$(echo "${PASS_CONTENT}" | sed -n 's/.*user admin is //p' | head -n1 | tr -d '\r')
    fi
    if [[ -n "${PARSED_PASS}" ]]; then
      ADMIN_PASS="${PARSED_PASS}"
    fi
  fi
fi

WAZUH_IP=""
for ip in $(hostname -I); do
  if [[ "${ip}" == 192.168.56.* ]]; then
    WAZUH_IP="${ip}"
    break
  fi
done
if [[ -z "${WAZUH_IP}" ]]; then
  WAZUH_IP=$(hostname -I | awk '{print $1}')
fi

echo ""
echo "============================================================"
echo "miniSOC Wazuh Server Ready"
echo "============================================================"
echo "WAZUH_IP=${WAZUH_IP}"
echo "DASHBOARD_URL=https://${WAZUH_IP}"
echo "OPENSEARCH_URL=https://${WAZUH_IP}:9200"
echo "OPENSEARCH_USER=admin"
echo "OPENSEARCH_PASS=${ADMIN_PASS}"
echo "============================================================"
