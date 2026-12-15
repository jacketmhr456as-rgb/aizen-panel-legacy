# aizen-relay (edge relay for aizen-panel)

A tiny zero-dependency Node service that sits on a free PaaS (Railway, Render,
Koyeb, Northflank…) and forwards XHTTP traffic to an aizen-panel / Xray backend
running on your own VPS. To the outside it looks like an ordinary web app.

## How it pairs with aizen-panel

```
client (v2rayN/Hiddify)
   │  HTTPS to PAAS_DOMAIN, path = PUBLIC_PATH, header x-relay-key
   ▼
aizen-relay on PaaS  ──►  TARGET_BASE (your VPS)  ──►  nginx ──► Xray XHTTP (UPSTREAM_PATH)
```

- The VPS still runs the full aizen-panel stack (panel + nginx decoy site + Xray).
- `UPSTREAM_PATH` here must equal the XHTTP `path` you set on the VPS
  (the value install.sh wrote into the Xray inbound).
- The relay never exposes a debug endpoint, never re-adds client IP headers,
  and answers every non-relay / wrong-key request with a plain web page.

## Env vars
| var | required | example | note |
|-----|----------|---------|------|
| TARGET_BASE   | yes | your VPS origin with https and no trailing slash | |
| PUBLIC_PATH   | yes | /assets | the path clients use on the PaaS |
| UPSTREAM_PATH | yes | /xh     | must match the Xray XHTTP path on the VPS |
| RELAY_KEY     | no (recommended) | 32-hex | clients send it as `x-relay-key` |
| MAX_INFLIGHT  | no | 512 | concurrent request cap |

## Deploy (combo)
1. VPS: install aizen-panel as usual (`install.sh`).
2. VPS: `bash relay/pair.sh` → prints the 4 variables, already matched to the live XHTTP path.
3. PaaS: new service from this GitHub repo, **Root Directory = `relay`**
   (Railway uses `relay/railway.json`; Render/Koyeb/Northflank use `relay/Dockerfile`). Paste the 4 variables.
4. Client: take the normal XHTTP link from the panel, set address/host/SNI = PaaS domain,
   path = `/assets`, add header `x-relay-key: <key>`.

Note: most PaaS terms (Railway included) forbid proxy/VPN use; the account can be closed at any time.
Your VPS and users are unaffected — just deploy the relay again elsewhere.
