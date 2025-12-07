#!/bin/bash
set -e

KEY_FILE="/tmp/maxmind_licence.txt"

BASE_DIR="/tmp/"
ZIP_FILE="${BASE_DIR}GeoLite2-Country-CSV.zip"

LAST_HASH=""

cd "${BASE_DIR}"

if [ ! -f "${KEY_FILE}" ]; then
    echo "ERROR: License key file not found."  1>&2
    exit 1
fi

LICENCE_KEY=$(head -n 1 "${KEY_FILE}")

if [ -z "${LICENCE_KEY}" ]; then
    echo "ERROR: Failed to read license key from ${KEY_FILE}." 1>&2
    exit 1
fi

DOWNLOAD_URL="https://download.maxmind.com/app/geoip_download?edition_id=GeoLite2-Country-CSV&license_key=${LICENCE_KEY}&suffix=zip"

echo "Starting MaxMind GeoIP download"

if [ -f "${ZIP_FILE}" ]; then
    LAST_HASH=$(md5sum "${ZIP_FILE}" | awk '{print $1}')
    sudo rm -f "${ZIP_FILE}"
fi

wget -q "${DOWNLOAD_URL}" -O "${ZIP_FILE}"

if [ ! -f "${ZIP_FILE}" ]; then
    echo "ERROR: MaxMind ZIP file download failed." 1>&2
    exit 1
fi

CURRENT_HASH=$(md5sum "${ZIP_FILE}" | awk '{print $1}')

if [ "${CURRENT_HASH}" == "${LAST_HASH}" ]; then
    echo "GeoIP data has NOT changed. Skipping build and rule update."
    exit 0
fi

echo "GeoIP data HAS changed. Building and applying new rules."


sudo rm -rf "${BASE_DIR}GeoLite2-Country-CSV_"*

sudo unzip -q "${ZIP_FILE}" -d "${BASE_DIR}"

EXTRACT_DIR=$(find "${BASE_DIR}" -type d -name "GeoLite2-Country-CSV_*" | head -n 1)

sudo /usr/local/libexec/xtables-addons/xt_geoip_build_maxmind -S "${EXTRACT_DIR}" -D /usr/share/xt_geoip

sudo iptables -F GEOIP
sudo iptables -A GEOIP -m geoip --src-cc KR -j RETURN
sudo iptables -A GEOIP -j DROP

sudo netfilter-persistent save

echo "GeoIP update and rules application completed."
