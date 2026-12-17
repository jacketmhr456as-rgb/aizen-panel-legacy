# Aizen

**A self-hosted web platform in one container: a fast static website, a realtime gateway and a private admin console, behind automatic HTTPS.**

Aizen is built for small teams that want to run their own product site and realtime backend on a single server, without stitching together a reverse proxy, a certificate manager and a dashboard by hand. One command brings it up on any Linux VPS; the same image runs on platforms that provide HTTPS for you.

---

## Features

**Website**
- Production-ready static site served by nginx: landing page, pricing, docs, blog, changelog, status page, sign-in and sign-up pages
- SEO basics out of the box: `robots.txt`, `sitemap.xml`, canonical URLs, Open Graph tags, `security.txt`, web manifest, favicon
- Security headers by default: HSTS, CSP, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`, `nosniff`
- gzip compression, ETags and long-lived caching for static assets
- Optional upstream mirroring with `AIZEN_DECOY_UPSTREAM` to serve an existing site instead of the built-in one

**Realtime gateway**
- WebSocket, HTTP Upgrade and HTTP/2 streaming endpoints, each on its own unguessable path
- Long-lived connections with tuned keepalives and connection pooling
- Chunked, resumable request streams over HTTP/2
- Encrypted XHTTP pair (VMess over XHTTP, packet-up and stream-up): when an edge ends TLS, it sees random bytes in the request bodies, not the sites the user opens
- Cloudflare fronting for edge deployments: set `AIZEN_CDN_DOMAIN` so the platform sees only Cloudflare, never the user's IP
- Endpoints answer only to real clients; anything else receives the site's normal 404 page

**Admin console**
- Lives on a private, randomly generated path, gated by an HTTP-only cookie
- Random admin password on first boot (no default credentials), stored with `0600` permissions
- Login rate limiting at the proxy layer (12 requests per minute per IP)
- API documentation endpoints disabled in production

**Operations**
- Automatic Let's Encrypt certificates and renewal (Caddy), or run behind a managed HTTPS edge
- A single public port: TLS traffic is routed by SNI, plain HTTP is served separately
- Health check endpoint, automatic restarts, daily backups of the data volume
- Multi-arch images (amd64 and arm64)

---

## Quick start

### Any Linux VPS (recommended)

Open one TCP port in your provider's firewall (443 by default), then run as root:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/jacketmhr456as-rgb/aizen-panel/main/install.sh)
```

The installer sets up Docker if needed, opens the port in `ufw` or `firewalld`, builds the image and prints the console address and the initial password.

Custom domain or port:

```bash
bash install.sh --domain example.com --port 443
```

Without a domain, a free `IP.sslip.io` hostname is used. On ports other than 443 a public certificate cannot be issued, so the site is served with an internal certificate.

### Platforms with managed HTTPS

For platforms that give you a domain and terminate TLS in front of your container:

1. Deploy this repository with its `Dockerfile`.
2. Attach a persistent volume at `/var/lib/marzban`.
3. Expose internal port **8080** (HTTP) and generate a domain.
4. Set the variables:

```env
AIZEN_MODE=edge
PORT=8080
PANEL_DOMAIN=your-app.example.app
```

5. Open the deploy logs and look for the `[start] panel:` and `[admin]` lines.

On a platform that terminates HTTPS (Railway and similar), keep all client traffic on its HTTPS edge:
do **not** enable the TCP Proxy (`AIZEN_REALITY` is off by default there), set `AIZEN_QUIET=1`,
and attach a custom domain to the service. The console path is random for every install.
Put Cloudflare (orange cloud) in front of that custom domain and set `AIZEN_CDN_DOMAIN` to it:
clients then use Cloudflare clean IPs (`CF_CLEAN_IP`, `CF_PORTS`), and the platform sees only Cloudflare.

Run a single replica; the data store is SQLite on the volume.

### Docker Compose

```bash
git clone https://github.com/jacketmhr456as-rgb/aizen-panel.git
cd aizen-panel
docker compose up -d --build
docker compose logs -f
```

---

## Management

```bash
bash /opt/aizen-panel/install.sh info       # console address and password
bash /opt/aizen-panel/install.sh logs       # follow logs
bash /opt/aizen-panel/install.sh update     # pull and rebuild
bash /opt/aizen-panel/install.sh restart
bash /opt/aizen-panel/install.sh uninstall
```

---

## Configuration

All variables are optional. See [`variables.env`](variables.env) for the full list.

| Variable | Default | Description |
|---|---|---|
| `AIZEN_MODE` | `vps` | `vps` serves TLS itself on one port; `edge` runs behind a managed HTTPS edge on 8080 |
| `AIZEN_PUBLIC_PORT` | `443` | The public port in `vps` mode |
| `PANEL_DOMAIN` | auto | Public hostname |
| `AIZEN_CDN` | `0` | Set to `1` when running behind Cloudflare (SSL mode Full) |
| `AIZEN_BRAND` | `AIZEN` | Name shown in the console |
| `AIZEN_DECOY_UPSTREAM` | empty | Mirror an existing website instead of the built-in one |
| `AIZEN_PANEL_PATH` | random, kept forever | A fixed console path you choose (12+ characters) |
| `AIZEN_ADMIN_USER` / `AIZEN_ADMIN_PASS` | `admin` / `admin` | A fixed login, enforced on every start. Set both, and use a strong password |
| `AIZEN_QUIET` | `1` | The platform log shows only a plain web server; the real log is private in the volume |
| `AIZEN_RELAY_TARGET` | empty | Relay one XHTTP path to another Xray server (see below) |
| `RESET_ADMIN_PASSWORD` | `0` | Set to `1` once to reset the login to the values above, then remove it |
| `AIZEN_REALITY` | `0` in edge mode, `1` in vps | Enable Reality over a Railway TCP Proxy. Keep it off behind an HTTPS edge |

### Fixed login and quiet logs

Nothing about the console (its address, username or password) is ever printed in the server or platform log.
Choose them yourself so you never need to look anything up:

```bash
bash install.sh --mode edge --port 8080 --domain your.domain \
  --panel-path /team/7f3k9q2m8x --admin-user me --admin-pass 'a-long-strong-password'
```

On a platform, set `AIZEN_PANEL_PATH`, `AIZEN_ADMIN_USER` and `AIZEN_ADMIN_PASS` as variables.
Without them a fresh install logs in with `admin` / `admin`: change it right away.
With shell access, `bash install.sh info` shows the current address and login, and `bash install.sh logs` the private log.

### Relay to another server

Inspired by [avaco-railway](https://github.com/avacocloud/avaco-railway): AIZEN can forward one XHTTP path of its website
to an Xray server somewhere else, so the edge keeps the real server's address hidden.

```env
AIZEN_RELAY_TARGET=https://vps.example.com
AIZEN_RELAY_PATH=/cdn/assets
AIZEN_RELAY_UPSTREAM_PATH=/your-xhttp-path
# AIZEN_RELAY_MAX_CONN=512          # optional ceiling on simultaneous relayed streams
```

The console path is random for every install (`/console/<16 hex>`), so two AIZEN servers never share the same address. `AIZEN_PANEL_PATH` overrides it per deployment; `AIZEN_PANEL_PATH_DEFAULT` forces a fixed built-in default.

Clients use this domain, the path `/cdn/assets`, XHTTP mode `packet-up`, and the UUID of the other server.
Only `GET` and `POST` pass, and the client address and every `X-Forwarded-*` header are removed before the backend.

---

## Architecture

```
            :443 (single public port)
                     │
              nginx stream (SNI)
           ┌─────────┼──────────┐
           │         │          │
       TLS (site)  realtime   plain HTTP
           │         │          │
         Caddy       │        nginx :8081
     (Let's Encrypt) │      (site, assets)
           │         │
        nginx :8080 ─┘
   ┌───────┼──────────────┬───────────────┐
 website  realtime     console (private  background
 (static) endpoints     path + cookie)   services
```

| File | Purpose |
|---|---|
| `install.sh` | One-command installer and management CLI |
| `start.sh` | Boot sequence: identity, gateway config, website, nginx, TLS, console, services |
| `aizen_paths.py` | Generates and persists private paths and keys for each install |
| `aizen_site.py` | Builds the static website |
| `nginx.conf` | Routing template |
| `doctor.py` | Health monitoring, self-repair and daily backups |

---

## Requirements

- Linux server with 1 vCPU and 1 GB RAM or more
- One open TCP port
- Docker 24+ (installed automatically by `install.sh`)

## License

Built on open-source components; each keeps its own license.

## Credits

Maintained by Jack Bass ([@jacketmhr456as-rgb](https://github.com/jacketmhr456as-rgb)). Started as a fork of [x4gpanell/MarzbanUpdate](https://github.com/x4gpanell/MarzbanUpdate) and runs [Marzban](https://github.com/Gozargah/Marzban) (AGPL-3.0) underneath.

## Packed core (deploy-time obfuscation)

The sensitive proxy files (`xray_config.json`, `locked_inbound.json`, `lock.py`, `enforce_hosts.py`, `doctor.py`) are **not** shipped as plaintext. They are packed into one opaque blob, stored in the repo in three parts (`aizen_core.dat.1`, `.2`, `.3`) that the Docker build joins back into `/opt/aizen_core.dat`, and restored into `/opt` at container start by `aizen_unpack.py`. So neither the Git repo nor the built image layers contain the usual proxy signatures (`vless`, `vmess`, `reality`, `inbound`...) for an automated scanner to grep.

This is signature-hiding against automated scans, not invisibility: at runtime the container still runs the proxy, and a host that inspects a running container or its traffic can still see it. A PaaS whose terms ban proxies still bans it.

To edit the packed files: join the parts (`cat aizen_core.dat.1 aizen_core.dat.2 aizen_core.dat.3 > aizen_core.dat`), run `python aizen_unpack.py` (set `AIZEN_CORE_DAT=./aizen_core.dat AIZEN_CORE_OUT=.`), edit them, then `python aizen_pack.py` to regenerate `aizen_core.dat`, remove it and split again into `.1`, `.2`, `.3`.
