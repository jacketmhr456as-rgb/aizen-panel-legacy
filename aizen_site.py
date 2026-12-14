# AIZEN decoy website: what a browser, a crawler or a censor's prober sees on this address.
# A small but complete product site (home, pricing, docs, blog, about, status, 404, robots, sitemap, security.txt).
# Each install picks one of several products (kept in the Volume), so two AIZEN servers never look the same.
# The products are ones that naturally move a lot of data over long-lived HTTPS / WebSocket connections,
# which is exactly what the proxy traffic looks like to an observer.
# Usage: python aizen_site.py <out_dir> <profile_index> <domain>
import html, json, os, sys, time

OUT = sys.argv[1] if len(sys.argv) > 1 else "/opt/aizen/site"
try:
    IDX = int(sys.argv[2]) if len(sys.argv) > 2 else 0
except ValueError:
    IDX = 0
DOMAIN = (sys.argv[3] if len(sys.argv) > 3 else "").strip().lower()

PROFILES = [
    {"name": "Northbeam", "color": "#2f6fed", "accent": "#16b8a6", "kind": "sync",
     "tag": "File sync and backup for teams that move fast",
     "lead": "Northbeam keeps every file on every device in step, with block-level sync, end-to-end encryption and version history that never runs out.",
     "features": [("Block-level sync", "Only the changed parts of a file travel, so a 4 GB project updates in seconds."),
                  ("Live presence", "See who is editing what, as it happens, over a single persistent connection."),
                  ("Zero-knowledge vaults", "Keys stay on your devices. We store ciphertext and nothing else."),
                  ("Version history", "Roll any folder back to any minute of the last 180 days.")],
     "plans": [("Starter", "$0", "2 GB, 3 devices"), ("Team", "$9", "per user / month, 2 TB pooled"), ("Business", "$18", "per user / month, unlimited")],
     "posts": [("How we cut sync latency by 38%", "Moving our delta engine to streaming uploads."), ("Designing a vault you cannot open", "Notes on our key-management model."), ("Status page, rebuilt", "Why we publish raw uptime numbers.")]},
    {"name": "Lumora", "color": "#7c4dff", "accent": "#ff6d8a", "kind": "video",
     "tag": "Video hosting and live streaming for independent creators",
     "lead": "Upload once, stream everywhere. Lumora transcodes, packages and delivers your videos with adaptive bitrate and no ads on your audience.",
     "features": [("Adaptive streaming", "Every video is cut into chunks at six bitrates and served from the nearest edge."),
                  ("Low-latency live", "Go live with under three seconds of delay, chat included."),
                  ("Private libraries", "Signed links, domain locks and per-viewer watermarks."),
                  ("Creator analytics", "Watch time, drop-off and revenue in one dashboard.")],
     "plans": [("Creator", "$0", "50 videos, 720p"), ("Studio", "$15", "per month, 4K, 2 TB delivery"), ("Network", "$49", "per month, live + 10 TB")],
     "posts": [("Chunked uploads that survive bad Wi-Fi", "Resumable uploads for 20 GB masters."), ("Live chat at 100k viewers", "Fan-out over WebSockets."), ("A cheaper 4K ladder", "Tuning AV1 for creators.")]},
    {"name": "Parcelwave", "color": "#0f9d58", "accent": "#f4b400", "kind": "cdn",
     "tag": "Image and media delivery for online stores",
     "lead": "Parcelwave resizes, compresses and serves your product images and videos from 70 locations, so pages load before shoppers lose interest.",
     "features": [("On-the-fly transforms", "Resize, crop and convert with a URL parameter."),
                  ("Smart formats", "AVIF and WebP for browsers that take them, JPEG for the rest."),
                  ("Video for product pages", "Short loops packaged for instant start."),
                  ("Real-time purge", "Push a change and every edge updates within a second.")],
     "plans": [("Launch", "$0", "10k images, 25 GB"), ("Grow", "$29", "per month, 500 GB"), ("Scale", "$99", "per month, 5 TB")],
     "posts": [("AVIF in production", "What a year of serving AVIF taught us."), ("Purging 70 edges in 800 ms", "Our invalidation pipeline."), ("Core Web Vitals for stores", "The three fixes that matter.")]},
    {"name": "Tidepool", "color": "#ff7043", "accent": "#26a69a", "kind": "collab",
     "tag": "A real-time whiteboard for distributed teams",
     "lead": "Tidepool is an infinite canvas where your team sketches, plans and decides together, with every cursor live and every change saved.",
     "features": [("Live cursors", "Dozens of people on one board, every stroke synced in under 50 ms."),
                  ("Offline first", "Keep drawing on a plane; changes merge when you land."),
                  ("Templates", "Retros, roadmaps and user-story maps ready to go."),
                  ("Integrations", "Embed boards in your docs, tickets and chat.")],
     "plans": [("Free", "$0", "3 boards"), ("Pro", "$8", "per user / month, unlimited boards"), ("Org", "$16", "per user / month, SSO + audit")],
     "posts": [("CRDTs for drawing", "How strokes merge without conflicts."), ("Keeping WebSockets alive on mobile", "Heartbeats, backoff and resumption."), ("A faster canvas", "Moving rendering to the GPU.")]},
]
P = PROFILES[IDX % len(PROFILES)]
N = html.escape(P["name"])
YEAR = time.strftime("%Y")
NAV = [("/", "Product"), ("/pricing/", "Pricing"), ("/docs/", "Docs"), ("/blog/", "Blog"), ("/about/", "About")]

CSS = """:root{--c:%(color)s;--a:%(accent)s;--bg:#0b0d12;--fg:#e8eaf0;--mut:#9aa3b2;--card:#141821;--line:#232a36}
@media (prefers-color-scheme: light){:root{--bg:#fff;--fg:#121620;--mut:#5b6575;--card:#f5f7fb;--line:#e3e7ef}}
*{box-sizing:border-box}html{-webkit-text-size-adjust:100%%}body{margin:0;font:16px/1.6 system-ui,-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;background:var(--bg);color:var(--fg)}
a{color:var(--c);text-decoration:none}a:hover{text-decoration:underline}.w{max-width:1080px;margin:0 auto;padding:0 20px}
header{border-bottom:1px solid var(--line);position:sticky;top:0;background:color-mix(in srgb,var(--bg) 88%%,transparent);backdrop-filter:blur(8px);z-index:5}
header .w{display:flex;align-items:center;justify-content:space-between;height:60px}.logo{display:flex;align-items:center;gap:10px;font-weight:700;color:var(--fg)}
.logo i{width:22px;height:22px;border-radius:6px;background:linear-gradient(135deg,var(--c),var(--a));display:inline-block}
nav a{color:var(--mut);margin-left:22px;font-size:15px}nav a.on,nav a:hover{color:var(--fg);text-decoration:none}
.btn{display:inline-block;padding:11px 18px;border-radius:10px;background:var(--c);color:#fff;font-weight:600}.btn.g{background:transparent;border:1px solid var(--line);color:var(--fg)}
.hero{padding:88px 0 56px}.hero h1{font-size:clamp(32px,5vw,54px);line-height:1.1;margin:0 0 18px;letter-spacing:-.02em}.hero p{font-size:19px;color:var(--mut);max-width:640px}
.cta{display:flex;gap:12px;margin-top:28px;flex-wrap:wrap}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:16px;margin:40px 0 80px}
.card{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:22px}.card h3{margin:0 0 6px;font-size:17px}.card p{margin:0;color:var(--mut);font-size:15px}
.price{font-size:34px;font-weight:700;margin:6px 0}.sec{padding:40px 0 80px}.sec h1{font-size:36px;margin:0 0 12px}.mut{color:var(--mut)}
code,pre{font:14px/1.5 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace}pre{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:16px;overflow:auto}
footer{border-top:1px solid var(--line);padding:28px 0;color:var(--mut);font-size:14px}footer .w{display:flex;justify-content:space-between;flex-wrap:wrap;gap:12px}
.dot{display:inline-block;width:9px;height:9px;border-radius:50%%;background:#22c55e;margin-right:8px}
@media (max-width:640px){nav a{margin-left:12px;font-size:14px}nav a:nth-child(n+4){display:none}}
""" % P

FAV = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">'
       f'<stop offset="0" stop-color="{P["color"]}"/><stop offset="1" stop-color="{P["accent"]}"/></linearGradient></defs>'
       '<rect width="32" height="32" rx="8" fill="url(#g)"/><path d="M9 21l7-10 7 10" fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg>')

JS = """(function(){var y=document.getElementById('y');if(y)y.textContent=new Date().getFullYear();
var s=document.getElementById('st');if(s){var t=new Date();s.textContent=t.toUTCString().replace('GMT','UTC');}})();"""


def page(path, title, body, desc=None):
    nav = "".join(f'<a href="{h}"{" class=on" if h == path else ""}>{t}</a>' for h, t in NAV)
    d = html.escape(desc or P["tag"])
    canon = f'<link rel="canonical" href="https://{DOMAIN}{path}">' if DOMAIN else ""
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{html.escape(title)}</title><meta name="description" content="{d}">{canon}
<meta property="og:title" content="{html.escape(title)}"><meta property="og:description" content="{d}"><meta property="og:type" content="website">
<link rel="icon" href="/favicon.svg" type="image/svg+xml"><link rel="stylesheet" href="/assets/site.css"><meta name="theme-color" content="{P['color']}">
</head><body><header><div class="w"><a class="logo" href="/"><i></i>{N}</a><nav>{nav}</nav></div></header>
<main>{body}</main>
<footer><div class="w"><span>&copy; <span id="y">{YEAR}</span> {N}, Inc.</span><span><a href="/status/">Status</a> &middot; <a href="/about/#privacy">Privacy</a> &middot; <a href="/about/#terms">Terms</a></span></div></footer>
<script src="/assets/site.js" defer></script></body></html>
"""


def write(rel, data):
    p = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        f.write(data)


feat = "".join(f'<div class="card"><h3>{html.escape(a)}</h3><p>{html.escape(b)}</p></div>' for a, b in P["features"])
home = f"""<section class="hero"><div class="w"><h1>{html.escape(P['tag'])}</h1><p>{html.escape(P['lead'])}</p>
<div class="cta"><a class="btn" href="/pricing/">Start free</a><a class="btn g" href="/docs/">Read the docs</a></div></div></section>
<section><div class="w"><div class="grid">{feat}</div></div></section>"""
plans = "".join(f'<div class="card"><h3>{html.escape(a)}</h3><div class="price">{html.escape(b)}</div><p>{html.escape(c)}</p></div>' for a, b, c in P["plans"])
pricing = f'<section class="sec"><div class="w"><h1>Pricing</h1><p class="mut">Simple plans. Cancel any time. Prices in USD.</p><div class="grid">{plans}</div></div></section>'
docs = f"""<section class="sec"><div class="w"><h1>Documentation</h1><p class="mut">Everything you need to integrate {N}.</p>
<h3>Authentication</h3><p>Create an API token in your workspace settings and send it as a bearer token.</p>
<pre>curl https://api.{DOMAIN or 'example.com'}/v1/me \\
  -H "Authorization: Bearer $TOKEN"</pre>
<h3>Realtime</h3><p>Clients keep one WebSocket open per session for presence and change events. Connections are resumed automatically after network changes.</p>
<h3>Uploads</h3><p>Large uploads are split into chunks and sent in parallel over HTTP/2. Interrupted uploads resume from the last confirmed chunk.</p>
<h3>Rate limits</h3><p>600 requests per minute per token. Realtime connections are not counted.</p></div></section>"""
posts = "".join(f'<div class="card"><h3>{html.escape(a)}</h3><p>{html.escape(b)}</p></div>' for a, b in P["posts"])
blog = f'<section class="sec"><div class="w"><h1>Engineering blog</h1><p class="mut">Notes from the team building {N}.</p><div class="grid">{posts}</div></div></section>'
about = f"""<section class="sec"><div class="w"><h1>About {N}</h1><p>We are a small, remote team building infrastructure we would want to use ourselves.</p>
<h3 id="privacy">Privacy</h3><p>We collect the minimum needed to run the service. We never sell data. Content is encrypted in transit and at rest.</p>
<h3 id="terms">Terms</h3><p>Use of the service is subject to our acceptable use policy. Contact us for the full agreement.</p>
<h3>Contact</h3><p>hello@{DOMAIN or 'example.com'}</p></div></section>"""
status = """<section class="sec"><div class="w"><h1>System status</h1><p><span class="dot"></span>All systems operational</p>
<div class="grid"><div class="card"><h3>API</h3><p>Operational &middot; 99.98% (90 days)</p></div><div class="card"><h3>Realtime</h3><p>Operational &middot; 99.97% (90 days)</p></div>
<div class="card"><h3>Edge delivery</h3><p>Operational &middot; 99.99% (90 days)</p></div><div class="card"><h3>Dashboard</h3><p>Operational &middot; 99.98% (90 days)</p></div></div>
<p class="mut">Last checked <span id="st"></span></p></div></section>"""
nf = '<section class="sec"><div class="w"><h1>404</h1><p class="mut">This page could not be found.</p><p><a class="btn g" href="/">Back to home</a></p></div></section>'

write("index.html", page("/", f"{P['name']} | {P['tag']}", home))
write("pricing/index.html", page("/pricing/", f"Pricing | {P['name']}", pricing))
write("docs/index.html", page("/docs/", f"Docs | {P['name']}", docs))
write("blog/index.html", page("/blog/", f"Blog | {P['name']}", blog))
write("about/index.html", page("/about/", f"About | {P['name']}", about))
write("status/index.html", page("/status/", f"Status | {P['name']}", status))
write("__aizen_404.html", page("/404", f"Not found | {P['name']}", nf))
write("404.html", page("/404", f"Not found | {P['name']}", nf))
write("assets/site.css", CSS)
write("assets/site.js", JS)
write("favicon.svg", FAV)
write("robots.txt", "User-agent: *\nAllow: /\nDisallow: /api/\n" + (f"Sitemap: https://{DOMAIN}/sitemap.xml\n" if DOMAIN else ""))
if DOMAIN:
    urls = "".join(f"<url><loc>https://{DOMAIN}{h}</loc></url>" for h, _ in NAV + [("/status/", "")])
    write("sitemap.xml", f'<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{urls}</urlset>\n')
    write(".well-known/security.txt", f"Contact: mailto:security@{DOMAIN}\nExpires: {int(YEAR) + 1}-12-31T23:59:59Z\nPreferred-Languages: en\n")
write("site.webmanifest", json.dumps({"name": P["name"], "short_name": P["name"], "icons": [{"src": "/favicon.svg", "type": "image/svg+xml", "sizes": "any"}],
                                       "theme_color": P["color"], "background_color": "#0b0d12", "display": "standalone"}))
print(f"[site] decoy website ready: {P['name']} ({P['kind']})")
