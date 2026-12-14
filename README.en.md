# AIZEN PANEL

Marzban behind a real-looking website. Anyone who opens the server's address sees an ordinary product site; the panel, its API and the config paths do not exist for them. Based on [Super JinX / MarzbanUpdate](https://github.com/x4gpanell/MarzbanUpdate), with its security issues fixed.

## What changed
**Looks like web traffic**
- A complete decoy site on `/` (product, pricing, docs, blog, status, robots, sitemap, security.txt, its own 404). Each install picks one of several products that naturally use long-lived, high-volume HTTPS / WebSocket connections. `AIZEN_DECOY_UPSTREAM` mirrors a real site instead.
- Config paths look like a web app's API (`/v1/<id>/stream`, `/static/<id>/chunks`), random per install and kept forever.
- Scanners get the site's own 404 for config paths without a real WebSocket upgrade, unknown paths, `/dashboard/`, `/docs`, `/openapi.json`. Panel `Server` header and nginx version hidden.
- XHTTP with random padding (100-1000 bytes). Stream-up now reaches Xray through `grpc_pass` (it did not work behind nginx before).
- Iranian destinations are blocked on the server (`AIZEN_BLOCK_IR=0` to allow).

**Security**
- No more admin/admin: the first install makes a random password, prints it once in the log and keeps it in `/var/lib/marzban/aizen_admin.txt`.
- Panel on a secret path + cookie: without the cookie (or `X-Aizen-Key` header) the API, panel assets, `/jx-status` and helper services return 404.
- nginx rate limit on login (12/min per IP), even while the lock service restarts.
- Reseller limits can no longer be bypassed through bulk delete of expired users, next plan, or active-next.
- Pinned base image, per-arch cloudflared, retried DB migration, backup copy of the install identity.

Old Super JinX volumes keep their config paths, `/sub/` links and inbound tag; only the panel moves to a secret path.

## Install
**Any VPS, one open port (recommended):**
```bash
bash <(curl -fsSL https://raw.githubusercontent.com/jacketmhr456as-rgb/aizen-panel/main/install.sh) --port 443
```
Everything shares that one port. nginx only reads the SNI (no decryption) and routes: the Reality SNI goes to Xray Reality (no certificate or domain needed), any other TLS goes to Caddy (real Let's Encrypt certificate on port 443, an `IP.sslip.io` name when no `--domain`), plain HTTP gets only the subscription and the website, never the panel. On another port (e.g. `--port 2096`) configs are Reality and the subscription link is plain HTTP; behind Cloudflare (orange cloud, SSL Full) add `AIZEN_CDN=1` to `/opt/aizen-panel/.env`.
Manage: `bash /opt/aizen-panel/install.sh info | logs | update | restart | uninstall`

**Platforms that give HTTPS themselves:** Railway (Volume on `/var/lib/marzban`, domain for port 8080, panel URL and password in Deploy Logs), or `bash install.sh --mode edge --port 8080 --domain your.domain`.

All variables: [`variables.env`](variables.env).

Credits: [Super JinX](https://github.com/x4gpanell/MarzbanUpdate), [Marzban](https://github.com/Gozargah/Marzban).
