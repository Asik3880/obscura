FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        libgcc-s1 \
        nginx \
    && rm -rf /var/lib/apt/lists/* \
    && rm -f /etc/nginx/sites-enabled/default

# Download prebuilt v0.2.9 stealth binary for Heroku (x86_64 Linux).
# This build includes V8 rendering + stealth TLS/fingerprint transport.
RUN curl -fL -o /tmp/obscura.tar.gz \
        "https://github.com/h4ckf0r0day/obscura/releases/download/v0.2.9/obscura-x86_64-linux-stealth.tar.gz" \
    && mkdir -p /tmp/obscura-extract \
    && tar -xzf /tmp/obscura.tar.gz -C /tmp/obscura-extract \
    && cp /tmp/obscura-extract/obscura /obscura \
    && chmod +x /obscura \
    && ( [ -f /tmp/obscura-extract/obscura-worker ] && cp /tmp/obscura-extract/obscura-worker /obscura-worker && chmod +x /obscura-worker || true ) \
    && rm -rf /tmp/obscura.tar.gz /tmp/obscura-extract

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 8080

CMD ["/entrypoint.sh"]
