#!/bin/bash
# AIZEN boot entry: restore the runtime bundle, then hand over to the main boot script.
set -e
if [ -f /opt/bundle.dat ]; then
  python3 /opt/hydrate.py || { echo "[core] FATAL: could not restore runtime"; exit 1; }
fi
exec bash /opt/boot.sh "$@"
