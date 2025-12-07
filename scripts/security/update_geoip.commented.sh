#!/bin/bash
# --------------------------------------------------------------------------------
# MaxMind GeoIP Database Updater for xtables-addons
# Goal: Efficiently update iptables GeoIP rules by only rebuilding if the database hash changes.
# --------------------------------------------------------------------------------

# Exit immediately if any command fails. Critical for robust automation.
set -e

# =======================================================
# Configuration and Variables
# =======================================================

# Path to the MaxMind License Key file. (Must be secured with 400 permission)
KEY_FILE="/tmp/maxmind_licence.txt"

# Base directory for temporary downloads and extraction.
BASE_DIR="/tmp/"

# Full path for the downloaded zip file.
ZIP_FILE="${BASE_DIR}GeoLite2-Country-CSV.zip"

# Variable to store the hash of the *previous* downloaded file.
LAST_HASH=""

# Change directory to the base temporary directory.
cd "${BASE_DIR}"

# -------------------------------------------------------
# Security Checks
# -------------------------------------------------------

# Check if the license key file exists.
if [ ! -f "${KEY_FILE}" ]; then
    echo "ERROR: License key file not found."  1>&2
    exit 1
fi

# Read the license key from the key file.
LICENCE_KEY=$(head -n 1 "${KEY_FILE}")

# Check if the license key was successfully read.
if [ -z "${LICENCE_KEY}" ]; then
    echo "ERROR: Failed to read license key from ${KEY_FILE}." 1>&2
    exit 1
fi

# Construct the full download URL using the fetched license key.
DOWNLOAD_URL="https://download.maxmind.com/app/geoip_download?edition_id=GeoLite2-Country-CSV&license_key=${LICENCE_KEY}&suffix=zip"

echo "Starting MaxMind GeoIP download"

# =======================================================
# Hash Check and Download Logic
# =======================================================

# Check if the ZIP file already exists from a previous run.
if [ -f "${ZIP_FILE}" ]; then
    LAST_HASH=$(md5sum "${ZIP_FILE}" | awk '{print $1}')
    sudo rm -f "${ZIP_FILE}"
fi

# Download the new GeoIP ZIP file.
wget -q "${DOWNLOAD_URL}" -O "${ZIP_FILE}"

# Verify download success.
if [ ! -f "${ZIP_FILE}" ]; then
    echo "ERROR: MaxMind ZIP file download failed." 1>&2
    exit 1
fi

# Calculate the MD5 hash of the newly downloaded file.
CURRENT_HASH=$(md5sum "${ZIP_FILE}" | awk '{print $1}')

# Critical efficiency check: If the hashes match, skip all heavy lifting.
if [ "${CURRENT_HASH}" == "${LAST_HASH}" ]; then
    echo "GeoIP data has NOT changed. Skipping build and rule update."
    exit 0
fi

# =======================================================
# Build and Iptables Update (Only runs if data is new)
# =======================================================

echo "GeoIP data HAS changed. Building and applying new rules."

# Clean up any existing extracted MaxMind directories (identified by the date suffix).
sudo rm -rf "${BASE_DIR}GeoLite2-Country-CSV_"*

# Unzip the new file to the base directory.
sudo unzip -q "${ZIP_FILE}" -d "${BASE_DIR}"

# Find the exact, date-suffixed directory name containing the CSV files.
EXTRACT_DIR=$(find "${BASE_DIR}" -type d -name "GeoLite2-Country-CSV_*" | head -n 1)

# Run the MaxMind-specific GeoIP build tool.
# -S: Source directory (extracted CSVs) | -D: Destination directory (GeoIP binary files)
sudo /usr/local/libexec/xtables-addons/xt_geoip_build_maxmind -S "${EXTRACT_DIR}" -D /usr/share/xt_geoip

# -------------------------------------------------------
# Iptables Rule Update
# -------------------------------------------------------

# Flush all rules in the custom GEOIP chain (resetting the firewall section).
sudo iptables -F GEOIP
# Allow traffic from South Korea (KR). RETURN jumps out of the chain back to the calling rule.
sudo iptables -A GEOIP -m geoip --src-cc KR -j RETURN
# Drop all other traffic that reaches this point.
sudo iptables -A GEOIP -j DROP

# Save the updated rules permanently.
sudo netfilter-persistent save

echo "GeoIP update and rules application completed."
