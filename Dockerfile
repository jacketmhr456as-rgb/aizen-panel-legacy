# AIZEN | Marzban behind a real-looking website. Pinned base image: a new upstream release can never break a deploy.
FROM gozargah/marzban:v0.8.4

RUN apt-get update \
 && apt-get install -y --no-install-recommends nginx libnginx-mod-stream curl ca-certificates procps \
 && rm -rf /var/lib/apt/lists/* /etc/nginx/sites-enabled/default
# nginx defaults allow only 768 connections per worker: every config uses 2 (phone + core).
# Raised to 16384 per worker with a matching file limit; server version hidden everywhere.
RUN ( sed -i 's/worker_connections [0-9]*;/worker_connections 16384;/; s/# *multi_accept on;/multi_accept on;/; s/# *server_tokens off;/server_tokens off;/' /etc/nginx/nginx.conf \
      && (grep -q '^worker_rlimit_nofile' /etc/nginx/nginx.conf || sed -i '1i worker_rlimit_nofile 65535;' /etc/nginx/nginx.conf) \
      && grep -E 'worker_connections|worker_rlimit_nofile|multi_accept|server_tokens' /etc/nginx/nginx.conf ) || echo "nginx tuning skipped"
# XHTTP share links: Marzban writes the "extra" JSON with spaces, which the link encodes as '+' and several apps
# may read literally -> the JSON breaks and the XHTTP config can import broken and never ping.
# Compact JSON has no spaces, so the link carries clean JSON every app understands.
RUN sed -i 's/json\.dumps(extra)/json.dumps(extra, separators=(",", ":"))/g' /code/app/subscription/v2ray.py \
 && grep -c 'separators=(",", ":")' /code/app/subscription/v2ray.py
# one-port VPS mode: nginx stream (SNI routing) is loaded from the main config; empty in edge mode
RUN echo 'include /etc/nginx/aizen-stream.conf;' >> /etc/nginx/nginx.conf && touch /etc/nginx/aizen-stream.conf /etc/nginx/aizen-realip.inc /etc/nginx/aizen-relay.inc
# Caddy: automatic HTTPS for VPS mode (real certificate on port 443, self-signed on any other port)
RUN ( ARCH="$(dpkg --print-architecture)"; case "$ARCH" in amd64|arm64|386) ;; armhf) ARCH=armv7;; *) ARCH=amd64;; esac; \
      curl -fsSL --retry 3 --retry-delay 2 -o /usr/local/bin/caddy "https://caddyserver.com/api/download?os=linux&arch=$ARCH" \
      && chmod +x /usr/local/bin/caddy && caddy version ) || ( rm -f /usr/local/bin/caddy; echo "caddy download skipped: VPS mode will only offer Reality" )
# Cloudflare tunnel client (optional), for the CPU this image is built on. A download hiccup never fails the build.
RUN ( ARCH="$(dpkg --print-architecture)"; case "$ARCH" in amd64|arm64|arm|386) ;; armhf) ARCH=arm;; *) ARCH=amd64;; esac; \
      curl -fsSL --retry 3 --retry-delay 2 -o /usr/local/bin/cloudflared "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$ARCH" \
      && chmod +x /usr/local/bin/cloudflared && cloudflared --version ) || ( rm -f /usr/local/bin/cloudflared; echo "cloudflared download skipped, tunnel mode disabled" )

COPY ws.inc xhttp.inc gate.inc /etc/nginx/
COPY nginx.conf /opt/aizen/nginx.conf.tpl
COPY aizen_core.dat.1 aizen_core.dat.2 aizen_core.dat.3 aizen_unpack.py ensure_admin.py aizen_api.py aizen_paths.py aizen_site.py /opt/
# the packed core is stored in three parts in the repo; the image gets the single blob back
RUN cat /opt/aizen_core.dat.1 /opt/aizen_core.dat.2 /opt/aizen_core.dat.3 > /opt/aizen_core.dat \
 && rm -f /opt/aizen_core.dat.1 /opt/aizen_core.dat.2 /opt/aizen_core.dat.3
COPY aizen.css aizen.js donate.html donate-config.js /opt/aizen/
COPY sub.html /opt/aizen/sub.tpl.html
COPY sub.html /opt/aizen/templates/subscription/index.html
COPY donate.html /opt/aizen/donate.golden.html
COPY donate-config.js /opt/aizen/donate-config.golden.js

# QR codes for the subscription page are made on our own server (no external site). Never fails the build.
RUN pip install --no-cache-dir segno==1.6.6 || echo "segno install skipped, QR button will hide itself"

# Persian font bundled inside the image (works even when Google Fonts is blocked). Never fails the build.
RUN mkdir -p /opt/aizen/fonts /opt/aizen/site \
 && ( curl -fsSL -o /tmp/vz.zip https://github.com/rastikerdar/vazirmatn/releases/download/v33.003/vazirmatn-v33.003.zip \
      && mkdir -p /tmp/vz && cd /tmp/vz && python -c "import zipfile; zipfile.ZipFile('/tmp/vz.zip').extractall('.')" \
      && for w in Regular Medium Bold; do f=$(find /tmp/vz -name "Vazirmatn-$w.woff2" | head -1); [ -n "$f" ] && cp "$f" /opt/aizen/fonts/; done \
      ; rm -rf /tmp/vz /tmp/vz.zip ) || echo "font download skipped, using system font" \
 && ls /opt/aizen/fonts
COPY start.sh /start.sh

# fix Windows line endings, just in case
RUN sed -i 's/\r$//' /start.sh /opt/*.py /opt/aizen/aizen.css /opt/aizen/aizen.js /opt/aizen/donate.html /opt/aizen/donate-config.js /opt/aizen/sub.tpl.html /opt/aizen/templates/subscription/index.html /opt/aizen/donate.golden.html /opt/aizen/donate-config.golden.js /etc/nginx/ws.inc /etc/nginx/xhttp.inc /etc/nginx/gate.inc /opt/aizen/nginx.conf.tpl \
 && rm -f /etc/nginx/conf.d/default.conf \
 && chmod +x /start.sh && chmod -R a+rX /opt/aizen

ENV PORT=8080 \
    UVICORN_HOST=127.0.0.1 \
    UVICORN_PORT=8000 \
    XRAY_JSON=/var/lib/marzban/xray_config.json \
    SQLALCHEMY_DATABASE_URL=sqlite:////var/lib/marzban/db.sqlite3 \
    JWT_ACCESS_TOKEN_EXPIRE_MINUTES=43200 \
    CUSTOM_TEMPLATES_DIRECTORY=/opt/aizen/templates/ \
    SUBSCRIPTION_PAGE_TEMPLATE=subscription/index.html
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=6s --start-period=90s --retries=3 CMD curl -fsS http://127.0.0.1:8080/healthz >/dev/null || exit 1
ENTRYPOINT ["/start.sh"]
CMD []
