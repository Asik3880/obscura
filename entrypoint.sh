#!/bin/sh
set -eu

PORT="${PORT:-8080}"
INTERNAL_PORT=9222

# Obscura requires a token for authentication when exposed publicly.
if [ -z "${OBSCURA_CDP_TOKEN:-}" ]; then
  echo "ERROR: OBSCURA_CDP_TOKEN is not set." >&2
  echo "Set it with: heroku config:set OBSCURA_CDP_TOKEN=\$(openssl rand -hex 32)" >&2
  exit 1
fi

# Start Obscura on loopback so Host validation always matches 127.0.0.1:9222.
echo "Starting Obscura on 127.0.0.1:${INTERNAL_PORT}..."
/obscura serve --port "${INTERNAL_PORT}" --host 127.0.0.1 &
OBSCURA_PID=$!

# Wait briefly for Obscura to bind before starting nginx.
sleep 2

if ! kill -0 "$OBSCURA_PID" 2>/dev/null; then
  echo "ERROR: Obscura failed to start." >&2
  wait "$OBSCURA_PID" || true
  exit 1
fi

# Generate nginx configuration for Heroku's dynamic $PORT.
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

        # Rewrite Host to match Obscura's loopback bind (fixes 403 ForeignHost).
        proxy_set_header Host 127.0.0.1:${INTERNAL_PORT};

        # Strip Origin so browser/CDP clients don't trigger origin rejection.
        proxy_set_header Origin "";

        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;

        # Long timeouts for persistent WebSocket CDP sessions.
        proxy_read_timeout 86400s;
        proxy_send_timeout 86400s;
        proxy_buffering off;
    }
}
EOF

echo "Starting nginx on 0.0.0.0:${PORT}..."
exec nginx -g 'daemon off;'
