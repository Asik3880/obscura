#!/bin/sh
set -eu

PORT="${PORT:-8080}"
INTERNAL_PORT=9222

# Obscura requires a token when exposed on a non-loopback interface.
if [ -z "${OBSCURA_CDP_TOKEN:-}" ]; then
  echo "ERROR: OBSCURA_CDP_TOKEN is not set." >&2
  echo "Set it with: heroku config:set OBSCURA_CDP_TOKEN=\$(openssl rand -hex 32)" >&2
  exit 1
fi

# Start Obscura in stealth mode on loopback.
# --stealth is a global flag (applies to serve), so it must come before `serve`.
echo "Starting Obscura v0.2.9 (stealth) on 127.0.0.1:${INTERNAL_PORT}..."
/obscura --stealth serve --port "${INTERNAL_PORT}" --host 127.0.0.1 &
OBSCURA_PID=$!

# Wait for Obscura to bind (up to 10 seconds).
i=0
while [ "$i" -lt 20 ]; do
  if ! kill -0 "$OBSCURA_PID" 2>/dev/null; then
    echo "ERROR: Obscura exited before binding." >&2
    wait "$OBSCURA_PID" || true
    exit 1
  fi
  sleep 0.5
  i=$((i + 1))
done

# Nginx reverse proxy on Heroku's dynamic $PORT.
# Rewrites Host to 127.0.0.1:9222 to satisfy Obscura's port-bound Host check,
# and strips Origin so CDP clients are not rejected.
cat > /etc/nginx/conf.d/default.conf <<EOF
map \$http_upgrade \$connection_upgrade {
    default upgrade;
    ''      close;
}

server {
    listen ${PORT};
    server_name _;

    location / {
        proxy_pass http://127.0.0.1:${INTERNAL_PORT};
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;

        # Match Obscura's loopback bind port (fixes 403 ForeignHost).
        proxy_set_header Host 127.0.0.1:${INTERNAL_PORT};

        # Prevent origin rejection on WebSocket / CDP requests.
        proxy_set_header Origin "";

        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;

        proxy_read_timeout 86400s;
        proxy_send_timeout 86400s;
        proxy_buffering off;
    }
}
EOF

echo "Starting nginx on 0.0.0.0:${PORT}..."
exec nginx -g 'daemon off;'
