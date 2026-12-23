#!/bin/sh
set -eu

PORT="${PORT:-9222}"

# Obscura refuses a non-loopback bind without a token. Heroku binds 0.0.0.0.
if [ -z "${OBSCURA_CDP_TOKEN:-}" ]; then
  echo "ERROR: OBSCURA_CDP_TOKEN is not set." >&2
  echo "Set it with: heroku config:set OBSCURA_CDP_TOKEN=\$(openssl rand -hex 32)" >&2
  exit 1
fi

exec /obscura serve --port "$PORT" --host 0.0.0.0
