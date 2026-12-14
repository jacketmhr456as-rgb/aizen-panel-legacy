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
| `AIZEN_PANEL_PATH` | random | Set your own console path |
| `RESET_ADMIN_PASSWORD` | `0` | Set to `1` once to generate a new admin password |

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
