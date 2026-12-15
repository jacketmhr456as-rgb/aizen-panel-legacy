#!/usr/bin/env bash
# pair.sh — print PaaS env vars for aizen-relay that match THIS VPS's running aizen-panel.
# Run on the VPS (root). Reads the live XHTTP path from the container's identity file.
# Output goes straight into the PaaS dashboard; do not paste it into chats.
set -euo pipefail
C="${1:-aizen}"
SUDO=""; [ "$(id -u)" = 0 ] || SUDO="sudo"
X="$($SUDO docker exec "$C" python -c 'import json;print(json.load(open("/run/aizen/aizen.json"))["x"])' 2>/dev/null || true)"
[ -n "$X" ] || { echo "could not read the XHTTP path from container '$C' (is aizen-panel running? pass its name: bash pair.sh <name>)"; exit 1; }
X="/${X#/}"; X="${X%/}"
DOM="$($SUDO docker exec "$C" sh -c 'echo "${PANEL_DOMAIN:-}"' 2>/dev/null || true)"
KEY="$(openssl rand -hex 16)"
echo "# ---- PaaS variables (Railway / Render / Koyeb / Northflank) ----"
echo "TARGET_BASE=https://${DOM:-YOUR-VPS-DOMAIN}"
echo "PUBLIC_PATH=/assets"
echo "UPSTREAM_PATH=${X}"
echo "RELAY_KEY=${KEY}"
echo
echo "# ---- client: take your normal XHTTP link from the panel, then change ----"
echo "#   address/host/SNI -> your PaaS domain,  path -> /assets,  extra header  x-relay-key: ${KEY}"
