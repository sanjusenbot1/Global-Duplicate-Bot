#!/usr/bin/env bash
set -euo pipefail

# The bot reads all required configuration directly from environment variables.
# Set RUN_UPDATE_SCRIPT=true only if you intentionally want the legacy updater.
if [[ "${RUN_UPDATE_SCRIPT:-false}" == "true" ]]; then
    python3 update.py
fi

exec python3 -m bot
