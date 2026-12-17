# AIZEN: per-install identity (made once, kept in the Volume forever)
#   - config paths that look like the endpoints of a normal web app (not /cdn/<uuid>)
#   - a secret panel path + a cookie key (without the cookie the panel, its API and its assets do not exist: decoy 404)
#   - a random subscription path
#   - which decoy website this install shows (so two installs never share the same fingerprint)
# Old AIZEN volumes (aizen_path / existing database) keep their config paths, subscription path and inbound tag,
# so every config already given to users keeps working. Only the panel moves to a secret path.
# Prints shell "export" lines for start.sh and writes /run/aizen/aizen.json for the Python helpers.
import json, os, re, secrets, shlex, sys, uuid

D = os.environ.get("AIZEN_DATA_DIR", "/var/lib/marzban")
F = D + "/aizen.json"
RUN_DIR = os.environ.get("AIZEN_RUN_DIR", "/run/aizen")
RUN = RUN_DIR + "/aizen.json"
LEGACY_TAG = "آیزن | 𝗔𝗜𝗭𝗘𝗡"
NEW_TAG = "AIZEN CORE"
SITES = 4
PATH_RE = re.compile(r"^/[A-Za-z0-9/_-]{3,120}$")


def h(n):
    return secrets.token_hex(n)


def fresh():
    legacy_id = ""
    try:
        legacy_id = re.sub(r"[^A-Za-z0-9-]", "", open(D + "/aizen_path").read())
    except Exception:
        pass
    legacy = bool(legacy_id) or os.path.exists(D + "/db.sqlite3")
    # Random panel path per install: two AIZEN servers never share the same console address.
    # AIZEN_PANEL_PATH (per deployment) and AIZEN_PANEL_PATH_DEFAULT (force a fixed built-in default) still override it.
    # It looks like an ordinary admin route (/admin/<32 hex>), so it blends with the decoy site.
    DEFAULT_PANEL = (os.environ.get("AIZEN_PANEL_PATH_DEFAULT") or "").strip() or f"/admin/{h(16)}"
    cfg = {
        "version": 1,
        "panel": DEFAULT_PANEL if PATH_RE.match(DEFAULT_PANEL) else f"/admin/{h(16)}",
        "key": h(24),
        "site": secrets.randbelow(SITES),
    }
    if legacy:
        b = "/cdn/" + (legacy_id if 8 <= len(legacy_id) <= 64 else "aizen")
        cfg.update(legacy=True, sub="sub", tag=LEGACY_TAG,
                   core=b, v=b + "/v", m=b + "/m", t=b + "/t", u=b + "/u", x=b + "/x", s=b + "/s")
    else:
        # each config gets its own long random id (a UUID, 122 random bits) under a telemetry-style API prefix:
        # it looks like a normal realtime web app endpoint and can never be guessed or scanned
        u = lambda: str(uuid.uuid4())
        api = "/api/v2/telemetry"
        cfg.update(legacy=False, sub="d/" + h(6), tag=NEW_TAG,
                   core=f"{api}/stream/{u()}", v=f"{api}/socket/{u()}", m=f"{api}/events/{u()}", t=f"{api}/ingest/{u()}",
                   u=f"{api}/control/{u()}", x=f"{api}/batch/{u()}", s=f"{api}/sync/{u()}")
    return cfg


def valid(c):
    try:
        keys = ("panel", "core", "v", "m", "t", "u", "x", "s")
        if not all(PATH_RE.match(c[k]) for k in keys):
            return False
        if len({c[k] for k in keys}) != len(keys):
            return False
        return bool(re.fullmatch(r"[a-f0-9]{32,64}", c["key"])) and bool(re.fullmatch(r"[A-Za-z0-9/_-]{3,64}", c["sub"])) and c.get("tag")
    except Exception:
        return False


def load(path):
    try:
        c = json.load(open(path))
        return c if valid(c) else None
    except Exception:
        return None


cfg = load(F)
if cfg is None and os.path.exists(F):
    print("[aizen] saved identity is damaged -> trying the backup copy", file=sys.stderr)
    try:
        os.replace(F, F + ".broken")
    except Exception:
        pass
if cfg is None:
    cfg = load(F + ".bak")                     # a second copy: a damaged file never changes the config paths
    if cfg is not None:
        print("[aizen] identity restored from the backup copy", file=sys.stderr)
made = cfg is None
if made:
    cfg = fresh()
if made or not os.path.exists(F) or not os.path.exists(F + ".bak"):
    try:
        os.makedirs(D, exist_ok=True)
        for dst in (F, F + ".bak"):
            tmp = dst + ".tmp"
            with open(tmp, "w") as f:
                json.dump(cfg, f, indent=1)
                f.flush(); os.fsync(f.fileno())
            os.chmod(tmp, 0o600)
            os.replace(tmp, dst)
    except Exception as e:
        print(f"[aizen] WARNING: could not save identity ({e}); it changes on every restart until the Volume works", file=sys.stderr)

# optional overrides from the environment (never stored)
sub_env = (os.environ.get("XRAY_SUBSCRIPTION_PATH") or "").strip("/")
if sub_env and re.fullmatch(r"[A-Za-z0-9/_-]{3,64}", sub_env):
    cfg["sub"] = sub_env
pan_env = (os.environ.get("AIZEN_PANEL_PATH") or "").rstrip("/")
if pan_env and PATH_RE.match(pan_env):
    cfg["panel"] = pan_env

os.makedirs(RUN_DIR, exist_ok=True)
tmp = RUN + ".tmp"
with open(tmp, "w") as f:
    json.dump(cfg, f, ensure_ascii=False)
os.chmod(tmp, 0o600)
os.replace(tmp, RUN)

env = {"AIZEN_PANEL": cfg["panel"], "AIZEN_KEY": cfg["key"], "AIZEN_SUB": cfg["sub"], "AIZEN_TAG": cfg["tag"],
       "AIZEN_SITE": str(cfg["site"]), "AIZEN_LEGACY": "1" if cfg.get("legacy") else "0"}
for k in ("core", "v", "m", "t", "u", "x", "s"):
    env["AIZEN_P_" + k.upper()] = cfg[k]
for k, v in env.items():
    print(f"export {k}={shlex.quote(v)}")
