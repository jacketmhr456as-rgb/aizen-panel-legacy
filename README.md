# Aizen

**A self-hosted web platform in one container: a static product site, a realtime API gateway and a private admin console, behind automatic HTTPS.**

Aizen is a compact, production-ready stack for small teams that want their website and realtime backend on one server. One container runs the site, the gateway and the console; one volume keeps the data. It deploys as-is on Railway or any Linux VPS with Docker.

---

## What is inside

**Website**
- A complete, fast static site served by nginx: landing page, pricing, docs, blog, changelog, status page, sign-in and sign-up pages
- SEO basics out of the box: `robots.txt`, `sitemap.xml`, canonical URLs, Open Graph tags, `security.txt`, web manifest, favicon
- Security and standard headers on every reply: HSTS, CSP, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`, `nosniff`, `X-Powered-By`, `X-Request-ID`, `traceparent`
- gzip compression, ETags and long-lived caching for static assets
- Optional site mirroring with `AIZEN_DECOY_UPSTREAM` to serve an existing website instead of the built-in one
- Unknown paths and backend errors show the site's own pages, never a default server page

**Realtime API**
- WebSocket, HTTP Upgrade and HTTP/2 streaming endpoints, each on its own unguessable path under a telemetry-style API prefix
- Realtime stream requests carry authenticated, encrypted payloads with random padding and connection reuse; an HTTPS edge in front only sees opaque bytes
- Tuned keepalives, connection pooling and resumable upload streams
- Endpoints answer only to real clients; everything else gets the site's normal 404 page

**Admin console**
- Served from a private, randomly generated path (`/admin/<32 hex>`), gated by an HTTP-only cookie
- No default credentials printed anywhere; the first login is set with `AIZEN_ADMIN_USER` / `AIZEN_ADMIN_PASS`
- Login rate limiting at the proxy layer (12 requests per minute per IP)
- API documentation endpoints are disabled in production

**Operations**
- Automatic health check at `/healthz`, automatic restarts, daily backups of the data volume
- Quiet logs by default: the platform log shows a plain web server; the full log stays private in the volume
- Multi-arch images (amd64 and arm64), automatic TLS on a VPS, managed HTTPS edge on Railway

---

## Deploy on Railway

1. Create a new Railway project from this repository. Railway builds the `Dockerfile`.
2. Add a persistent volume mounted at `/var/lib/marzban`.
3. In **Settings → Networking**, generate a public domain for port **8080**.
4. Set the variables in the **Variables** tab:

```env
AIZEN_MODE=edge
PORT=8080
PANEL_DOMAIN=your-app.up.railway.app
AIZEN_ADMIN_USER=you
AIZEN_ADMIN_PASS=a-long-strong-password
```

5. Deploy. Open the deploy log and look for the `[web] listening` line and the `[start] panel:` block, which prints the console address.

Run a single replica; the data store is SQLite on the volume. Keep the service on the standard HTTPS edge; you do not need a TCP proxy.

---

## Any Linux VPS

Open one TCP port in the provider's firewall (443 by default), then run as root:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/jacketmhr456as-rgb/aizen-panel/main/install.sh)
```

The installer sets up Docker if needed, opens the port in `ufw` or `firewalld`, builds the image and prints the console address and the initial password.

```bash
bash install.sh --domain example.com --port 443
```

Without a domain, a free `IP.sslip.io` hostname is used.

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

All variables are optional. The common ones:

| Variable | Default | Description |
|---|---|---|
| `AIZEN_MODE` | `edge` | `edge` runs behind a managed HTTPS edge on 8080; `vps` serves TLS itself on one port |
| `AIZEN_PUBLIC_PORT` | `443` | The public port in `vps` mode |
| `PANEL_DOMAIN` | auto | Public hostname (Railway fills `RAILWAY_PUBLIC_DOMAIN`) |
| `AIZEN_BRAND` | `AIZEN` | Name shown in the console and on the subscription page |
| `AIZEN_DECOY_UPSTREAM` | empty | Mirror an existing website instead of the built-in one |
| `AIZEN_PANEL_PATH` | random `/admin/<32 hex>` | A fixed console path you choose (12+ characters) |
| `AIZEN_ADMIN_USER` / `AIZEN_ADMIN_PASS` | set on first boot | Fixed login, enforced on every start |
| `AIZEN_QUIET` | `1` | The platform log shows only a plain web server; the real log is private in the volume |
| `RESET_ADMIN_PASSWORD` | `0` | Set to `1` once to reset the login, then remove it |

The full list with comments lives in [`variables.env`](variables.env).

### Console access

The console address is random for every install and is never printed in the platform log when `AIZEN_QUIET=1`. Visiting the console sets a short-lived cookie; without that cookie the console API and assets answer with the site's normal 404 page. With shell access, `bash install.sh info` shows the current address and `bash install.sh logs` the private log.

---

## Architecture

```
                 HTTPS edge (Railway) or :443 (VPS, TLS)
                                │
                          gateway (nginx)
            ┌───────────────────┼────────────────────┐
        static site      realtime endpoints      console (private path
       /assets, docs     /api/v2/telemetry/*     + cookie, rate limited)
            │                   │                    │
       built site          app core :2001-2009    admin service :8000
            │                   │                    │
            └───────────── private network ──────────┘
                                │
                     /var/lib/marzban (volume)
```

| File | Purpose |
|---|---|
| `install.sh` | One-command installer and management CLI |
| `start.sh` | Boot entry: restores the runtime bundle, then starts the gateway, website, console and services |
| `aizen_paths.py` | Generates and persists private paths and keys for each install |
| `aizen_site.py` | Builds the static website |
| `aizen_api.py` | Internal account service (login, password change, limits) |
| `docker-compose.yml` | Local / VPS compose file |

---

## Requirements

- Linux server with 1 vCPU and 1 GB RAM or more (or a Railway service)
- One open TCP port (VPS) or a managed HTTPS domain (Railway)
- Docker 24+ for VPS installs (installed automatically by `install.sh`)

## License

Built on open-source components; each keeps its own license.

## Maintainer

Jack Bass ([@jacketmhr456as-rgb](https://github.com/jacketmhr456as-rgb))
