#!/bin/bash
set -e
# 🤫 quiet log (default): the platform / docker log shows only an ordinary web server starting.
#    Everything real (panel, xray, helpers) goes to a private file in the Volume: /var/lib/marzban/logs/app.log
#    AIZEN_QUIET=0 brings the full log back to the platform (for debugging a failing deploy).
LOGF=/var/lib/marzban/logs/app.log
if [ "${AIZEN_QUIET:-1}" != "0" ] && mkdir -p /var/lib/marzban/logs 2>/dev/null && touch "$LOGF" 2>/dev/null; then
  chmod 700 /var/lib/marzban/logs 2>/dev/null || true; chmod 600 "$LOGF" 2>/dev/null || true
  exec 3>&1
  exec >>"$LOGF" 2>&1
  pub() { echo "$(date -u '+%Y-%m-%d %H:%M:%S') [web] $*" >&3; }
  # keep the private log small (10 MB max, last 2 MB kept)
  ( set +e; while sleep 300; do [ "$(stat -c %s "$LOGF" 2>/dev/null || echo 0)" -gt 10485760 ] && { tail -c 2097152 "$LOGF" > "$LOGF.1"; : > "$LOGF"; }; done ) &
else
  pub() { echo "[web] $*"; }
fi
trap 'pub "stopped"' EXIT
pub "starting"
echo "=== AIZEN | $(date -u) ==="
# more open connections for nginx + Xray (many users / many tabs at once), never fatal
ulimit -n 65535 2>/dev/null || ulimit -n "$(ulimit -Hn)" 2>/dev/null || true

# No hard-coded env login: the admin lives in the database, so a password changed in the panel really works.
unset SUDO_USERNAME SUDO_PASSWORD
# internal wiring is forced, so a wrong platform variable can never break the panel
export UVICORN_HOST=127.0.0.1
export UVICORN_PORT=8000
export XRAY_JSON=/var/lib/marzban/xray_config.json
export SQLALCHEMY_DATABASE_URL=sqlite:////var/lib/marzban/db.sqlite3
export JWT_ACCESS_TOKEN_EXPIRE_MINUTES="${JWT_ACCESS_TOKEN_EXPIRE_MINUTES:-43200}"
export DOCS=False
export CUSTOM_TEMPLATES_DIRECTORY=/opt/aizen/templates/
export SUBSCRIPTION_PAGE_TEMPLATE=subscription/index.html
export AIZEN_BRAND="${AIZEN_BRAND:-AIZEN}"
export AIZEN_BRAND_FA="${AIZEN_BRAND_FA:-آیزن}"
export AIZEN_REPO="${AIZEN_REPO:-https://github.com/jacketmhr456as-rgb/aizen-panel}"
# what apps see when they fetch the subscription: title, support link, auto-update every 6h
export SUB_PROFILE_TITLE="$AIZEN_BRAND"
export SUB_SUPPORT_URL="${AIZEN_SUPPORT_URL:-${AIZEN_CHANNEL:-}}"
export SUB_UPDATE_INTERVAL="${SUB_UPDATE_INTERVAL:-6}"

# 🧩 restore packed config/logic into /opt (plaintext exists only at runtime, never in the shipped image or repo)
if [ -f /opt/aizen_core.dat ]; then
  if python /opt/aizen_unpack.py; then chmod -R a+rX /opt/*.py /opt/*.json 2>/dev/null || true
  else pub "core unpack failed"; echo "[core] FATAL: could not restore config"; exit 1; fi
fi
# every app gets plain share links: the app builds its own config, so no panel JSON template can break a connection
export USE_CUSTOM_JSON_FOR_V2RAYNG="${USE_CUSTOM_JSON_FOR_V2RAYNG:-False}"
export USE_CUSTOM_JSON_FOR_V2RAYN="${USE_CUSTOM_JSON_FOR_V2RAYN:-False}"
export USE_CUSTOM_JSON_FOR_STREISAND="${USE_CUSTOM_JSON_FOR_STREISAND:-False}"
export USE_CUSTOM_JSON_FOR_HAPP="${USE_CUSTOM_JSON_FOR_HAPP:-False}"

mkdir -p /var/lib/marzban /run/aizen /opt/aizen/site
chmod 700 /run/aizen 2>/dev/null || true

# 🔐 per-install identity: config paths, secret panel path + cookie key, subscription path, decoy website
if ! eval "$(python /opt/aizen_paths.py)"; then
  echo "[aizen] FATAL: could not create the install identity"; exit 1
fi
export DASHBOARD_PATH="${AIZEN_PANEL}/"
export XRAY_SUBSCRIPTION_PATH="$AIZEN_SUB"
export AIZEN_WS_BASE="$AIZEN_P_CORE"          # kept for older helper code
[ "$AIZEN_LEGACY" = "1" ] && echo "[aizen] existing AIZEN data found: config paths, subscription links and users are kept"

# 🖥 where this runs
#   edge (default): a platform gives HTTPS in front of port 8080 (Railway, boxd's web edge, Cloudflare tunnel, Caddy on the host...)
#   vps           : a bare server with ONE open port. This container does everything on that port itself:
#                   TLS (real certificate when the port is 443, else self-signed), Reality, configs and the panel.
export AIZEN_MODE="${AIZEN_MODE:-edge}"
if [ "$AIZEN_MODE" = "vps" ]; then
  PUB_PORT="${AIZEN_PUBLIC_PORT:-443}"
  case "$PUB_PORT" in ''|*[!0-9]*) PUB_PORT=443;; esac
  case "$PUB_PORT" in 8000|8080|8081|8088|8090|7443|200[0-9]|2010)
    echo "[vps] FATAL: port $PUB_PORT is used inside the container, pick another (443 is best)"; exit 1;; esac
  export AIZEN_PUBLIC_PORT="$PUB_PORT"
  if [ -z "${AIZEN_PUBLIC_IP:-}" ]; then
    for u in https://api.ipify.org https://ipv4.icanhazip.com https://ifconfig.me/ip https://checkip.amazonaws.com; do
      AIZEN_PUBLIC_IP="$(curl -4 -fsS --max-time 6 "$u" 2>/dev/null | tr -cd '0-9.')" && [ -n "$AIZEN_PUBLIC_IP" ] && break
    done
  fi
  export AIZEN_PUBLIC_IP
  [ -n "$AIZEN_PUBLIC_IP" ] || echo "[vps] WARNING: could not find this server's public IP (set AIZEN_PUBLIC_IP)"
  if [ -z "${PANEL_DOMAIN:-}" ] && [ -n "$AIZEN_PUBLIC_IP" ]; then
    export PANEL_DOMAIN="$(echo "$AIZEN_PUBLIC_IP" | tr . -).sslip.io"     # free name that points to this IP
    echo "[vps] no domain given -> using $PANEL_DOMAIN"
  fi
  export AIZEN_CDN="${AIZEN_CDN:-0}"
  if [ "$AIZEN_CDN" = "1" ]; then
    # domain proxied by Cloudflare (orange cloud, SSL mode "Full"): Cloudflare shows a real certificate to users
    # and accepts our self-signed one towards this server. Cloudflare only proxies ports 443 2053 2083 2087 2096 8443.
    export AIZEN_TLS_SELF=1
    case "$PUB_PORT" in 443|2053|2083|2087|2096|8443) ;; *) echo "[vps] WARNING: Cloudflare does not proxy port $PUB_PORT (use 443, 2053, 2083, 2087, 2096 or 8443)";; esac
    echo "[vps] CDN mode: TLS configs go through Cloudflare to port $PUB_PORT"
  elif [ "$PUB_PORT" != "443" ] || [ "${AIZEN_TLS_SELF:-0}" = "1" ]; then
    export AIZEN_TLS_SELF=1
    echo "[vps] port $PUB_PORT: no public certificate possible (that needs port 443) -> Reality configs only;"
    echo "[vps]   the panel uses a self-signed certificate, the subscription link is plain http on the same port"
  else
    export AIZEN_TLS_SELF=0
  fi
  echo "[vps] one public port: $PUB_PORT (TLS configs + Reality + panel)"
fi

if ! python /opt/lock.py; then
  # safety net: never a dead deploy because of the config builder -> last good config, else the plain repo config
  echo "[lock] WARNING: config builder failed -> using the last good Xray config"
  [ -s /var/lib/marzban/xray_config.json ] || cp /opt/xray_config.json /var/lib/marzban/xray_config.json
fi

PUBLIC_DOMAIN="${PANEL_DOMAIN:-${RAILWAY_PUBLIC_DOMAIN:-$CF_TUNNEL_HOSTNAME}}"
PUBLIC_DOMAIN="$(printf '%s' "$PUBLIC_DOMAIN" | sed -E 's#^[a-zA-Z]+://##; s#/.*$##' | tr 'A-Z' 'a-z')"
export PANEL_DOMAIN="$PUBLIC_DOMAIN"
PUBLIC_ORIGIN="https://$PUBLIC_DOMAIN"
[ "$AIZEN_MODE" = "vps" ] && [ "$AIZEN_PUBLIC_PORT" != "443" ] && PUBLIC_ORIGIN="https://$PUBLIC_DOMAIN:$AIZEN_PUBLIC_PORT"
SUB_ORIGIN="$PUBLIC_ORIGIN"
# no trusted certificate and no CDN: apps could not fetch an https subscription, so it is served as plain http on the same port
[ "$AIZEN_MODE" = "vps" ] && [ "$AIZEN_TLS_SELF" = "1" ] && [ "$AIZEN_CDN" != "1" ] && SUB_ORIGIN="http://${AIZEN_PUBLIC_IP:-$PUBLIC_DOMAIN}:$AIZEN_PUBLIC_PORT"
if [ -z "$XRAY_SUBSCRIPTION_URL_PREFIX" ] && [ -n "$PUBLIC_DOMAIN" ]; then
  export XRAY_SUBSCRIPTION_URL_PREFIX="$SUB_ORIGIN"
fi
echo "[start] domain: ${PUBLIC_DOMAIN:-NOT SET (set PANEL_DOMAIN)}"
[ -d /var/lib/marzban ] && touch /var/lib/marzban/.write-test && rm -f /var/lib/marzban/.write-test \
  || echo "[start] WARNING: /var/lib/marzban not writable"
mountpoint -q /var/lib/marzban 2>/dev/null || echo "[start] WARNING: /var/lib/marzban is not a mounted volume, data resets on redeploy"

# 🌐 decoy website (what everyone else sees)
python /opt/aizen_site.py /opt/aizen/site "$AIZEN_SITE" "$PUBLIC_DOMAIN" || {
  echo "[site] WARNING: website builder failed -> minimal page"
  printf '<!doctype html><meta charset="utf-8"><title>Welcome</title><h1>Welcome</h1>\n' > /opt/aizen/site/index.html
  printf '<!doctype html><meta charset="utf-8"><title>Not found</title><h1>404</h1>\n' > /opt/aizen/site/__aizen_404.html
}
chmod -R a+rX /opt/aizen/site
if [ -n "${AIZEN_DECOY_UPSTREAM:-}" ]; then
  UP="$(printf '%s' "$AIZEN_DECOY_UPSTREAM" | sed -E 's#^[a-zA-Z]+://##; s#/.*$##' | tr -cd 'A-Za-z0-9.-')"
  cat > /etc/nginx/aizen-decoy.inc <<NGX
location / {
  proxy_pass https://${UP};
  proxy_ssl_server_name on;
  proxy_set_header Host ${UP};
  proxy_set_header Accept-Encoding "";
  proxy_set_header X-Forwarded-For "";
  proxy_redirect https://${UP}/ /;
  proxy_cookie_domain ${UP} \$host;
  proxy_hide_header Strict-Transport-Security;
  sub_filter_once off;
  sub_filter_types text/css application/javascript;
  sub_filter "https://${UP}" "https://\$host";
}
NGX
  echo "[site] decoy = mirror of ${UP}"
else
  cat > /etc/nginx/aizen-decoy.inc <<'NGX'
location / {
  root /opt/aizen/site;
  index index.html;
  try_files $uri $uri/index.html =404;
  etag on;
  add_header X-Content-Type-Options nosniff always;
  add_header Referrer-Policy strict-origin-when-cross-origin always;
  add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
  add_header X-Frame-Options SAMEORIGIN always;
  add_header Permissions-Policy "camera=(), microphone=(), geolocation=()" always;
  add_header Content-Security-Policy "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; frame-ancestors 'self'" always;
  gzip on; gzip_vary on; gzip_types text/css application/javascript image/svg+xml application/manifest+json text/plain application/xml;
  location ~* \.(css|js|svg|ico|webmanifest|xml|txt)$ { root /opt/aizen/site; expires 7d; gzip on; gzip_types text/css application/javascript image/svg+xml text/plain application/xml; add_header X-Content-Type-Options nosniff always; }
}
location = /index.html { return 301 /; }
NGX
fi

# subscription page: brand / channel filled in (the golden copy too, so the doctor restores the same page)
python - <<'PY' || echo "[start] WARNING: subscription page branding skipped"
import os, json
def js(v):
    return json.dumps(str(v).replace("{", "").replace("}", "").replace("%", ""))[1:-1]
ch = (os.environ.get("AIZEN_CHANNEL") or "").strip()
if ch and not ch.startswith("https://"):
    ch = ""
handle = (os.environ.get("AIZEN_CHANNEL_HANDLE") or ("@" + ch.rstrip("/").rsplit("/", 1)[-1] if "t.me/" in ch else "")).strip()
rep = {"__AIZEN_BRAND__": js(os.environ.get("AIZEN_BRAND", "AIZEN")), "__AIZEN_BRAND_FA__": js(os.environ.get("AIZEN_BRAND_FA", "")),
       "__AIZEN_CHANNEL__": js(ch), "__AIZEN_CHANNEL_HANDLE__": js(handle)}
src = open("/opt/aizen/sub.tpl.html", encoding="utf-8").read()
for k, v in rep.items():
    src = src.replace(k, v.replace("<", "\\u003c"))
for dst in ("/opt/aizen/templates/subscription/index.html", "/opt/aizen/sub.golden.html"):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    tmp = dst + ".tmp"; open(tmp, "w", encoding="utf-8").write(src); os.replace(tmp, dst)
print("[start] subscription page ready")
PY

# nginx config rendered from the template (every start, so it always matches Xray and the identity)
python - <<'PY'
import os, re
t = open("/opt/aizen/nginx.conf.tpl", encoding="utf-8").read()
brand = re.sub(r"[^A-Za-z0-9 ._-]", "", os.environ.get("AIZEN_BRAND", "AIZEN"))[:32] or "AIZEN"
repo = os.environ.get("AIZEN_REPO", "")
if not re.fullmatch(r"https://github\.com/[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)?", repo):
    repo = "https://github.com/jacketmhr456as-rgb/aizen-panel"
rep = {"__PANEL__": os.environ["AIZEN_PANEL"], "__KEY__": os.environ["AIZEN_KEY"], "__SUB__": os.environ["AIZEN_SUB"],
       "__BRAND__": brand, "__REPO__": repo}
for k in ("CORE", "V", "M", "T", "U", "X", "S"):
    rep[f"__P_{k}__"] = os.environ["AIZEN_P_" + k]
for k, v in rep.items():
    t = t.replace(k, v)
left = re.findall(r"__[A-Z_]+__", t)
if left:
    raise SystemExit(f"[start] nginx template has unknown placeholders: {left}")
open("/etc/nginx/conf.d/marzban.conf", "w", encoding="utf-8").write(t)
PY
# old AIZEN v12 paths: only open on an upgraded legacy install (AIZEN_OLD_PATHS=0 closes them)
OLD_DEFAULT=0; [ "$AIZEN_LEGACY" = "1" ] && OLD_DEFAULT=1
if [ "${AIZEN_OLD_PATHS:-$OLD_DEFAULT}" = "1" ]; then
  cat > /etc/nginx/aizen-old.inc <<NGX
location = /panel-ws { rewrite ^ ${AIZEN_P_CORE} break; proxy_pass http://127.0.0.1:2004; include /etc/nginx/ws.inc; }
location = /vless    { rewrite ^ ${AIZEN_P_V} break; proxy_pass http://127.0.0.1:2001; include /etc/nginx/ws.inc; }
location = /vmess    { rewrite ^ ${AIZEN_P_M} break; proxy_pass http://127.0.0.1:2002; include /etc/nginx/ws.inc; }
location = /trojan   { rewrite ^ ${AIZEN_P_T} break; proxy_pass http://127.0.0.1:2003; include /etc/nginx/ws.inc; }
location = /vhu      { rewrite ^ ${AIZEN_P_U} break; proxy_pass http://127.0.0.1:2005; include /etc/nginx/ws.inc; }
NGX
  echo "[start] old v12 config paths open (AIZEN_OLD_PATHS=0 closes them)"
else
  : > /etc/nginx/aizen-old.inc
fi
# 🛰 relay (idea from avaco-railway): forward one XHTTP path of this website to ANOTHER Xray server.
#    Put AIZEN on a web edge (boxd, a CDN, a PaaS) and keep the real Xray on your own VPS:
#      AIZEN_RELAY_TARGET=https://backend.example.com     the other server (https or http, optional :port)
#      AIZEN_RELAY_PATH=/cdn/assets                       public path on THIS domain (clients use it)
#      AIZEN_RELAY_UPSTREAM_PATH=/xhttp-path              XHTTP path on the other server (default: same as public)
#      AIZEN_RELAY_KEY=...                                optional: only requests with header X-Relay-Key pass (16+ chars)
#    Only GET / POST pass (XHTTP packet-up); client IP and every X-Forwarded-* header are stripped before the backend.
: > /etc/nginx/aizen-relay.inc
if [ -n "${AIZEN_RELAY_TARGET:-}" ]; then
  RT="${AIZEN_RELAY_TARGET%/}"
  RP="/${AIZEN_RELAY_PATH#/}"; RP="${RP%/}"
  RU="${AIZEN_RELAY_UPSTREAM_PATH:-$RP}"; RU="/${RU#/}"; RU="${RU%/}"
  RH="$(printf '%s' "$RT" | sed -E 's#^https?://##; s#[:/].*$##')"
  RK="${AIZEN_RELAY_KEY:-}"
  if ! printf '%s' "$RT" | grep -Eq '^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?$'; then
    echo "[relay] WARNING: AIZEN_RELAY_TARGET must look like https://host or https://host:port -> relay off"
  elif ! printf '%s' "$RP" | grep -Eq '^/[A-Za-z0-9/_.-]{3,120}$' || ! printf '%s' "$RU" | grep -Eq '^/[A-Za-z0-9/_.-]{1,120}$'; then
    echo "[relay] WARNING: AIZEN_RELAY_PATH / AIZEN_RELAY_UPSTREAM_PATH must be like /some/path (letters, digits, / _ - .) -> relay off"
  elif [ -n "$RK" ] && ! printf '%s' "$RK" | grep -Eq '^[A-Za-z0-9_-]{16,128}$'; then
    echo "[relay] WARNING: AIZEN_RELAY_KEY must be 16-128 letters/digits/_/- -> relay off"
  else
    RES="$(awk '/^nameserver/ { print $2; exit }' /etc/resolv.conf 2>/dev/null)"
    case "$RES" in *:*) RES="[$RES]";; esac
    RELAY_LIMIT=""
    case "${AIZEN_RELAY_MAX_CONN:-}" in ''|*[!0-9]*) ;; *) [ "${AIZEN_RELAY_MAX_CONN}" -ge 1 ] 2>/dev/null && RELAY_LIMIT="  limit_conn aizen_relay_conn ${AIZEN_RELAY_MAX_CONN}; limit_conn_status 503;
";; esac
    {
      # the backend name is looked up while running (a backend that is down at boot never breaks this website)
      [ -n "$RES" ] && echo "location ^~ ${RP}/ { resolver ${RES} valid=60s ipv6=off; resolver_timeout 5s; set \$aizen_relay ${RT};" \
                    || echo "location ^~ ${RP}/ { set \$aizen_relay ${RT};"
      echo "  if (\$request_method !~ ^(GET|POST)\$) { return 404; }"
      [ -n "$RK" ] && echo "  if (\$http_x_relay_key != \"${RK}\") { return 404; }"
      cat <<NGX
  rewrite ^${RP}/(.*)\$ ${RU}/\$1 break;
${RELAY_LIMIT}  proxy_pass \$aizen_relay;
  proxy_http_version 1.1;
  proxy_set_header Host ${RH};
  proxy_set_header Connection "";
  proxy_set_header X-Forwarded-For "";
  proxy_set_header X-Forwarded-Host "";
  proxy_set_header X-Forwarded-Proto "";
  proxy_set_header X-Forwarded-Port "";
  proxy_set_header X-Real-IP "";
  proxy_set_header Forwarded "";
  proxy_set_header Via "";
  proxy_set_header X-Relay-Key "";
  proxy_set_header Cookie "";
  proxy_ssl_server_name on;
  proxy_ssl_name ${RH};
  proxy_buffering off;
  proxy_request_buffering off;
  proxy_socket_keepalive on;
  proxy_hide_header Server;
  proxy_hide_header Via;
  client_max_body_size 0;
  proxy_connect_timeout 10s;
  proxy_read_timeout 1d;
  proxy_send_timeout 1d;
  access_log off;
}
location = ${RP} { return 404; }
NGX
    } > /etc/nginx/aizen-relay.inc
    echo "[relay] ${RP}/ -> ${RH}${RU}/ (XHTTP packet-up)"
  fi
fi
if [ -n "$PORT" ] && [ "$PORT" != "8080" ] && [ "$PORT" -ge 1 ] 2>/dev/null && [ "$PORT" -le 65535 ] 2>/dev/null; then
  echo "listen ${PORT} reuseport;" > /etc/nginx/aizen-port.inc
  echo "[start] PORT=$PORT -> nginx listens on 8080 and $PORT"
else
  : > /etc/nginx/aizen-port.inc
fi
if [ "$AIZEN_MODE" = "vps" ]; then
  # plain http on the public port (no TLS): ONLY the subscription, its page helpers and the website. Never the panel.
  cat >> /etc/nginx/conf.d/marzban.conf <<NGX
server {
  listen 127.0.0.1:8081 proxy_protocol;
  server_tokens off;
  set_real_ip_from 127.0.0.1;
  real_ip_header proxy_protocol;
  absolute_redirect off;
  error_page 404 /__aizen_404.html;
  location = /__aizen_404.html { internal; root /opt/aizen/site; }
  error_page 500 502 503 504 /__aizen_50x.html;
  location = /__aizen_50x.html { internal; root /opt/aizen/site; }
  location ^~ /${AIZEN_SUB}/ { proxy_pass http://127.0.0.1:8000; proxy_set_header Host \$host; proxy_hide_header Server; proxy_intercept_errors on; add_header Cache-Control "no-store" always; add_header Referrer-Policy same-origin always; }
  location = /assets/ping { if (\$aizen_helper = 0) { return 404; } proxy_pass http://127.0.0.1:8090/aizen-api/health; }
  location = /assets/qr   { if (\$aizen_helper = 0) { return 404; } proxy_pass http://127.0.0.1:8090/aizen-api/qr\$is_args\$args; }
  location ^~ /assets/fonts/ { if (\$aizen_helper = 0) { return 404; } alias /opt/aizen/fonts/; }
  location / { root /opt/aizen/site; try_files \$uri \$uri/index.html =404; }
}
NGX
  RSNI="$(printf '%s' "${AIZEN_REALITY_SNI:-www.speedtest.net}" | tr -cd 'A-Za-z0-9.-')"
  RMAP=""; [ "${AIZEN_REALITY:-1}" != "0" ] && RMAP="    \"~:${RSNI//./\\.}\$\" 127.0.0.1:2010;"
  # one public port: TLS is NOT opened here, nginx only reads the name the client asks for (SNI) and passes the bytes on
  cat > /etc/nginx/aizen-stream.conf <<NGX
stream {
  # "protocol:name" -> where it goes. No TLS at all (plain http) -> the small subscription-only site.
  map "\$ssl_preread_protocol:\$ssl_preread_server_name" \$aizen_up {
    "~^:" 127.0.0.1:8081;
${RMAP}
    default 127.0.0.1:7443;
  }
  server {
    listen ${AIZEN_PUBLIC_PORT} reuseport backlog=4096;
    listen [::]:${AIZEN_PUBLIC_PORT} reuseport backlog=4096;
    ssl_preread on;
    proxy_pass \$aizen_up;
    proxy_protocol on;          # the real client address reaches Caddy / Xray
    proxy_connect_timeout 5s;
    proxy_timeout 1h;
  }
}
NGX
  # behind Caddy: trust the address Caddy passes on (only from inside the container)
  printf 'set_real_ip_from 127.0.0.1;\nreal_ip_header X-Forwarded-For;\nreal_ip_recursive on;\n' > /etc/nginx/aizen-realip.inc
  if [ "$AIZEN_TLS_SELF" = "1" ]; then TLS_LINE="tls internal"; else TLS_LINE="tls {
      issuer acme {
        disable_http_challenge
      }
    }"; fi
  mkdir -p /var/lib/marzban/caddy
  cat > /run/aizen/Caddyfile <<CAD
{
  admin off
  skip_install_trust
  auto_https disable_redirects
  http_port 8088
  https_port 7443
  storage file_system /var/lib/marzban/caddy
  servers {
    protocols h1 h2
    listener_wrappers {
      proxy_protocol {
        allow 127.0.0.1/32
      }
      tls
    }
  }
  log {
    level ERROR
  }
}
${PANEL_DOMAIN} {
  bind 127.0.0.1
  ${TLS_LINE}
  encode {
    match {
      header Content-Type text/html*
      header Content-Type text/css*
      header Content-Type application/javascript*
    }
    gzip
  }
  reverse_proxy 127.0.0.1:8080 {
    flush_interval -1
    transport http {
      versions 1.1
      keepalive 5m
      keepalive_idle_conns 256
    }
  }
}
CAD
else
  : > /etc/nginx/aizen-stream.conf
  : > /etc/nginx/aizen-realip.inc
fi
if ! nginx -t; then
  # safety net: never a dead deploy because of the web config -> panel on its secret path only, everything else 404
  echo "[start] WARNING: nginx config failed the test -> emergency config (panel only, no configs)"
  nginx -t 2>&1 | tail -3
  if [ "$AIZEN_MODE" = "vps" ]; then
    printf 'stream { server { listen %s reuseport; ssl_preread on; proxy_pass 127.0.0.1:7443; proxy_protocol on; proxy_timeout 1h; } }\n' "$AIZEN_PUBLIC_PORT" > /etc/nginx/aizen-stream.conf
  else
    : > /etc/nginx/aizen-stream.conf
  fi
  cat > /etc/nginx/conf.d/marzban.conf <<NGX
map \$http_upgrade \$conn_up { default upgrade; '' close; }
map "\$cookie_aizen_k:\$http_x_aizen_key" \$aizen_auth { default 0; "~^${AIZEN_KEY}:" 1; "~:${AIZEN_KEY}\$" 1; }
server {
  listen 8080 reuseport default_server;
  include /etc/nginx/aizen-port.inc;
  server_tokens off;
  absolute_redirect off;
  location = /healthz { access_log off; default_type text/plain; return 200 "ok"; }
  location ^~ ${AIZEN_PANEL}/ { add_header Set-Cookie "aizen_k=${AIZEN_KEY}; Path=/; Max-Age=2592000; HttpOnly; Secure; SameSite=Lax" always; proxy_pass http://127.0.0.1:8000; proxy_set_header Host \$host; proxy_set_header X-Forwarded-Proto https; }
  location ^~ /statics/ { if (\$aizen_auth = 0) { return 404; } proxy_pass http://127.0.0.1:8000; }
  location /api/ { if (\$aizen_auth = 0) { return 404; } proxy_pass http://127.0.0.1:8000; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$conn_up;
                   proxy_set_header Host \$host; proxy_set_header X-Forwarded-Proto https; proxy_read_timeout 3600s; }
  location ^~ /${AIZEN_SUB}/ { proxy_pass http://127.0.0.1:8000; proxy_set_header Host \$host; proxy_set_header X-Forwarded-Proto https; }
  location / { return 404; }
}
NGX
  nginx -t
fi
nginx

if [ "$AIZEN_MODE" = "vps" ]; then
  if command -v caddy >/dev/null 2>&1; then
    caddy fmt --overwrite /run/aizen/Caddyfile >/dev/null 2>&1 || true
    ( set +e; while true; do
        caddy run --config /run/aizen/Caddyfile --adapter caddyfile 2>&1 | grep -v '"level":"info"' | sed -u 's/^/[tls] /'
        echo "[tls] restarting in 3s"; sleep 3
      done ) &
    [ "$AIZEN_TLS_SELF" = "1" ] || echo "[tls] getting a certificate for $PANEL_DOMAIN on port 443 (first time takes ~30s)"
  else
    echo "[tls] FATAL: caddy is missing from this image -> only Reality works"
  fi
fi

# Cloudflare Tunnel (optional): CF_TUNNEL_TOKEN + CF_TUNNEL_HOSTNAME
if [ -n "$CF_TUNNEL_TOKEN" ] && ! command -v cloudflared >/dev/null 2>&1; then
  echo "[tunnel] WARNING: cloudflared is not in this image -> direct mode"
elif [ -n "$CF_TUNNEL_TOKEN" ]; then
  echo "[tunnel] starting Cloudflare tunnel -> ${CF_TUNNEL_HOSTNAME:-?}"
  ( while true; do
      cloudflared tunnel --no-autoupdate --protocol auto --edge-ip-version 4 --retries 10 \
        run --token "$CF_TUNNEL_TOKEN" 2>&1 | sed -u 's/^/[tunnel] /' || true
      echo "[tunnel] disconnected, reconnecting in 5s"; sleep 5
    done ) &
fi

cd /code
FRESH=0; [ -s /var/lib/marzban/db.sqlite3 ] || FRESH=1
# database migration: retried (a locked database on a busy volume is usually gone in a few seconds)
ok=0
for i in 1 2 3 4 5; do
  if alembic upgrade head; then ok=1; break; fi
  echo "[start] database migration failed (try $i/5), retrying in 5s"; sleep 5
done
[ "$ok" = "1" ] || { echo "[start] FATAL: database migration keeps failing; the database file is kept untouched"; exit 1; }
if ! python /opt/ensure_admin.py; then
  if [ "$FRESH" = "1" ]; then
    # brand-new install only: the login from AIZEN_ADMIN_USER / AIZEN_ADMIN_PASS (default admin / admin), never printed
    U0="${AIZEN_ADMIN_USER:-admin}"; P0="${AIZEN_ADMIN_PASS:-admin}"
    export SUDO_USERNAME="$U0" SUDO_PASSWORD="$P0"
    python -c 'import json,os,sys; json.dump({"username": sys.argv[1], "password": sys.argv[2]}, open("/run/aizen/system.json","w"))' "$U0" "$P0"; chmod 600 /run/aizen/system.json
    echo "[admin] WARNING: admin manager failed on a fresh install -> login from AIZEN_ADMIN_USER / AIZEN_ADMIN_PASS"
  else
    echo "[admin] WARNING: admin manager failed; existing admins are unchanged, log in with your own password"
  fi
fi

# sing-box / Clash apps: "best latency" test over plain http (one round trip less), built from this image's templates
python - <<'PY' || echo "[start] latency-test templates skipped"
import json, os
T = "http://cp.cloudflare.com/"
src, dst = "/code/app/templates/singbox/default.json", "/opt/aizen/templates/singbox/default.json"
if os.path.exists(src) and (os.environ.get("SINGBOX_SUBSCRIPTION_TEMPLATE") or "singbox/default.json") == "singbox/default.json":
    c = json.load(open(src, encoding="utf-8"))
    n = 0
    for o in c.get("outbounds") or []:
        if isinstance(o, dict) and o.get("type") == "urltest":
            o["url"] = T; o.setdefault("interval", "3m"); o.setdefault("tolerance", 50); n += 1
    if n:
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        json.dump(c, open(dst, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
for name in ("clash/default.yml", "clash/settings.yml"):
    s_, d_ = "/code/app/templates/" + name, "/opt/aizen/templates/" + name
    if os.path.exists(s_):
        t = open(s_, encoding="utf-8").read()
        t2 = t.replace("https://www.gstatic.com/generate_204", T).replace("http://www.gstatic.com/generate_204", T)
        if t2 != t:
            os.makedirs(os.path.dirname(d_), exist_ok=True); open(d_, "w", encoding="utf-8").write(t2)
PY

python main.py &
MAIN=$!
echo "$MAIN" > /run/aizen/marzban.pid
trap 'kill -TERM $MAIN 2>/dev/null; wait $MAIN; exit 0' TERM INT

# helpers restart themselves if they ever stop; the panel keeps running no matter what
( set +e; while true; do python /opt/aizen_api.py; echo "[account] restarting in 2s"; sleep 2; done ) &
( set +e; while true; do python /opt/enforce_hosts.py; echo "[guard] restarting in 5s"; sleep 5; done ) &
( set +e; while true; do python /opt/doctor.py; echo "[doctor] restarting in 5s"; sleep 5; done ) &

# the panel address is kept in a private file (install.sh info reads it); it is never printed to the platform log
( umask 077; echo "${PUBLIC_ORIGIN}${AIZEN_PANEL}/" > /var/lib/marzban/aizen_panel.txt ) 2>/dev/null || true
echo "[start] =================================================="
echo "[start]  panel:  ${PUBLIC_ORIGIN}${AIZEN_PANEL}/"
[ "$AIZEN_TLS_SELF" = "1" ] && echo "[start]  (self-signed certificate: the browser warns once; configs are Reality)"
echo "[start]  (everything else on this address is an ordinary website)"
echo "[start] =================================================="

pub "listening on :${PORT:-8080}"
set +e
wait "$MAIN"
CODE=$?
echo "[start] panel exited with code $CODE -> container restart"
exit 1
