#!/usr/bin/env bash
# AIZEN one-command installer for any Linux server with Docker (or where Docker can be installed).
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/jacketmhr456as-rgb/aizen-panel/main/install.sh)
#   bash install.sh --port 443                    # VPS mode, one open port (default)
#   bash install.sh --port 2096 --domain my.site  # another port / your own domain
#   bash install.sh --mode edge --port 8080 --domain x.boxd.sh   # a platform already gives HTTPS in front of the port
#   bash install.sh info | logs | update | restart | uninstall
set -euo pipefail

REPO="${AIZEN_REPO:-https://github.com/jacketmhr456as-rgb/aizen-panel}"
BRANCH="${AIZEN_BRANCH:-main}"
DIR="${AIZEN_DIR:-/opt/aizen-panel}"
MODE="vps"; PORT=""; DOMAIN=""; BRAND=""; CHANNEL=""; REALITY_SNI=""; CMD="install"

say()  { printf '\033[1;35m[aizen]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[aizen] %s\033[0m\n' "$*" >&2; exit 1; }
SUDO=""; [ "$(id -u)" -eq 0 ] || { command -v sudo >/dev/null && SUDO="sudo" || die "run as root (or install sudo)"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --port) PORT="$2"; shift 2;;
    --domain) DOMAIN="$2"; shift 2;;
    --mode) MODE="$2"; shift 2;;
    --brand) BRAND="$2"; shift 2;;
    --channel) CHANNEL="$2"; shift 2;;
    --reality-sni) REALITY_SNI="$2"; shift 2;;
    --dir) DIR="$2"; shift 2;;
    --branch) BRANCH="$2"; shift 2;;
    install|info|logs|update|restart|uninstall) CMD="$1"; shift;;
    -h|--help) sed -n '2,10p' "$0"; exit 0;;
    *) die "unknown option: $1";;
  esac
done
case "$MODE" in vps|edge) ;; *) die "--mode must be vps or edge";; esac
[ -n "$PORT" ] || { [ "$MODE" = "vps" ] && PORT=443 || PORT=8080; }
case "$PORT" in ''|*[!0-9]*) die "--port must be a number";; esac
[ "$PORT" -ge 1 ] && [ "$PORT" -le 65535 ] || die "--port out of range"
[ "$MODE" = "edge" ] && [ -z "$DOMAIN" ] && die "edge mode needs --domain (the address the platform gives you)"

dc() { $SUDO docker compose --project-directory "$DIR" -f "$DIR/docker-compose.yml" "$@"; }

show_info() {
  local logs; logs="$($SUDO docker logs aizen 2>&1 || true)"
  local url; url="$(printf '%s\n' "$logs" | grep -o 'panel:  https://[^ ]*' | tail -1 | sed 's/panel:  //')"
  echo
  say "panel:    ${url:-not ready yet, run: bash install.sh info}"
  if $SUDO docker exec aizen test -f /var/lib/marzban/aizen_admin.txt 2>/dev/null; then
    $SUDO docker exec aizen sed -n '1,2p' /var/lib/marzban/aizen_admin.txt | sed 's/^/[aizen] /'
  else
    say "login:    the password you set in the panel (forgot it? add RESET_ADMIN_PASSWORD=1 to $DIR/.env and run: bash install.sh restart)"
  fi
  printf '%s\n' "$logs" | grep -q 'self-signed' && say "self-signed certificate: the browser warns once on the panel; configs are Reality, the subscription link is plain http"
  echo
}

case "$CMD" in
  info) show_info; exit 0;;
  logs) exec $SUDO docker logs -f --tail 200 aizen;;
  restart) dc up -d --force-recreate; sleep 20; show_info; exit 0;;
  uninstall)
    read -r -p "Remove AIZEN and ALL its data (users, configs)? type YES: " a
    [ "$a" = "YES" ] || die "cancelled"
    dc down -v || true; $SUDO rm -rf "$DIR"; say "removed"; exit 0;;
  update)
    [ -d "$DIR/.git" ] || die "not installed in $DIR"
    $SUDO git -C "$DIR" pull --ff-only
    dc up -d --build; sleep 20; show_info; exit 0;;
esac

# ---------------------------------------------------------------- install
say "mode: $MODE | port: $PORT | domain: ${DOMAIN:-auto, an sslip.io name from this server IP}"
if ! command -v docker >/dev/null 2>&1; then
  say "installing Docker"
  curl -fsSL https://get.docker.com | $SUDO sh
fi
$SUDO docker compose version >/dev/null 2>&1 || die "docker compose plugin is missing (install docker-compose-plugin)"
command -v git >/dev/null 2>&1 || { say "installing git"; ($SUDO apt-get update -qq && $SUDO apt-get install -y -qq git) || ($SUDO dnf install -y git) || ($SUDO yum install -y git) || die "install git first"; }

# the port must be free (an old AIZEN on it is fine)
if command -v ss >/dev/null 2>&1 && $SUDO ss -ltnH "sport = :$PORT" | grep -q . && ! $SUDO docker ps --format '{{.Names}}' | grep -qx aizen; then
  die "port $PORT is already used on this server: $($SUDO ss -ltnpH "sport = :$PORT" | head -1)"
fi

if [ -d "$DIR/.git" ]; then
  say "updating $DIR"; $SUDO git -C "$DIR" fetch -q origin "$BRANCH" && $SUDO git -C "$DIR" checkout -q "$BRANCH" && $SUDO git -C "$DIR" pull -q --ff-only
else
  say "downloading AIZEN to $DIR"; $SUDO git clone -q --depth 1 -b "$BRANCH" "$REPO" "$DIR"
fi

INNER="$PORT"; [ "$MODE" = "edge" ] && INNER=8080
TMP="$(mktemp)"
{
  echo "AIZEN_MODE=$MODE"
  echo "AIZEN_PUBLIC_PORT=$PORT"
  echo "AIZEN_INNER_PORT=$INNER"
  [ -n "$DOMAIN" ] && echo "PANEL_DOMAIN=$DOMAIN"
  [ -n "$BRAND" ] && echo "AIZEN_BRAND=$BRAND"
  [ -n "$CHANNEL" ] && echo "AIZEN_CHANNEL=$CHANNEL"
  [ -n "$REALITY_SNI" ] && echo "AIZEN_REALITY_SNI=$REALITY_SNI"
  # keep any extra settings the user added by hand
  [ -f "$DIR/.env" ] && grep -vE '^(AIZEN_MODE|AIZEN_PUBLIC_PORT|AIZEN_INNER_PORT|PANEL_DOMAIN|AIZEN_BRAND|AIZEN_CHANNEL|AIZEN_REALITY_SNI)=' "$DIR/.env" || true
} > "$TMP"
$SUDO install -m 600 "$TMP" "$DIR/.env"; rm -f "$TMP"

# open the port in the server's own firewall when one is active (cloud firewalls are set in the provider's panel)
if command -v ufw >/dev/null 2>&1 && $SUDO ufw status 2>/dev/null | grep -q "Status: active"; then $SUDO ufw allow "$PORT"/tcp >/dev/null && say "ufw: port $PORT opened"; fi
if command -v firewall-cmd >/dev/null 2>&1 && $SUDO firewall-cmd --state >/dev/null 2>&1; then
  $SUDO firewall-cmd -q --permanent --add-port="$PORT"/tcp && $SUDO firewall-cmd -q --reload && say "firewalld: port $PORT opened"; fi

say "building and starting (first time takes a few minutes)"
dc up -d --build

say "waiting for the panel"
for i in $(seq 1 90); do
  if $SUDO docker logs aizen 2>&1 | grep -q 'panel:  https://'; then break; fi
  sleep 4
done
sleep 5
show_info
say "manage: bash $DIR/install.sh info | logs | update | restart | uninstall"
