# AIZEN admin manager (runs on every start). It NEVER prints a username or password to any log.
#  - AIZEN_ADMIN_USER + AIZEN_ADMIN_PASS set: that login is enforced on every start (a fixed, permanent login)
#  - not set, first install: the login is admin / admin (change it from the panel menu, or set the two variables)
#  - not set, later starts: your admin is never touched (a login changed from the panel menu stays forever)
#  - forgot it? RESET_ADMIN_PASSWORD=1 + restart -> back to AIZEN_ADMIN_USER/PASS (or admin / admin); remove the variable after
#  - the current login is kept in /var/lib/marzban/aizen_admin.txt (0600, readable only with shell access: install.sh info)
#  - creates a hidden internal admin for the support bots (random password, rotated every start)
import json, os, secrets, sys
from datetime import datetime, timezone
sys.path.insert(0, "/code")
import re
PW_FILE = "/var/lib/marzban/aizen_admin.txt"
ENV_U = (os.environ.get("AIZEN_ADMIN_USER") or "").strip()
ENV_P = os.environ.get("AIZEN_ADMIN_PASS") or ""
FIXED = bool(ENV_U and ENV_P)
if ENV_U and not re.fullmatch(r"[A-Za-z0-9_.@-]{3,32}", ENV_U):
    print("[admin] WARNING: AIZEN_ADMIN_USER must be 3-32 letters/digits/_ . @ - -> ignored", flush=True)
    ENV_U, FIXED = "", False
if (ENV_U or ENV_P) and not FIXED:
    print("[admin] WARNING: set BOTH AIZEN_ADMIN_USER and AIZEN_ADMIN_PASS for a fixed login -> ignored", flush=True)
    ENV_U, ENV_P = "", ""
ADMIN = ENV_U or "admin"
DEFAULT_PW = ENV_P or "admin"
def new_pw():
    return DEFAULT_PW
def save_pw(user, pw):
    try:
        tmp = PW_FILE + ".tmp"
        with open(tmp, "w") as f:
            f.write(f"username: {user}\npassword: {pw}\n")
        os.chmod(tmp, 0o600); os.replace(tmp, PW_FILE)
    except Exception as e:
        print(f"[admin] WARNING: could not save the password file: {e}", flush=True)
SHOW = []
SYSTEM = "aizen-system"
CRED = "/run/aizen/system.json"
RESET = os.environ.get("RESET_ADMIN_PASSWORD", "").strip().lower() in ("1", "true", "yes", "on")

from passlib.context import CryptContext
from app.db import GetDB
from app.db.models import Admin
pwd = CryptContext(schemes=["bcrypt"], deprecated="auto")

def set_pw(a, password):
    a.hashed_password = pwd.hash(password)
    a.is_sudo = True
    if hasattr(a, "password_reset_at"):
        a.password_reset_at = datetime.now(timezone.utc).replace(tzinfo=None, microsecond=0)  # whole second: tokens issued right after stay valid

RESELLERS = set()                                   # reseller panels are never promoted / reset
STORE_BROKEN = False                                # reseller file exists but can't be read -> touch no roles at all
_seen = False
for _p in ("/var/lib/marzban/aizen_resellers.json", "/var/lib/marzban/aizen_resellers.json.bak"):
    if not os.path.exists(_p):
        continue
    _seen = True
    try:
        with open(_p, encoding="utf-8") as _f:
            _d = json.load(_f)
        if not isinstance(_d, dict):
            raise ValueError("bad format")
        RESELLERS = set(_d)
        break
    except Exception:
        continue
else:
    STORE_BROKEN = _seen

with GetDB() as db:
    panel_admins = [a for a in db.query(Admin).all() if a.username != SYSTEM]
    owners = [a for a in panel_admins if a.username not in RESELLERS]      # reseller panels are never promoted
    sudo = [a for a in owners if a.is_sudo]
    if STORE_BROKEN:
        msg = "[admin] WARNING: reseller data unreadable -> admin roles left exactly as they are this start"
    elif not owners:
        if db.query(Admin).filter(Admin.username == ADMIN).first() is None:
            pw0 = new_pw()
            db.add(Admin(username=ADMIN, hashed_password=pwd.hash(pw0), is_sudo=True))
            SHOW.append((ADMIN, pw0))
            msg = "[admin] first install: admin created"
        else:                                                                  # 'admin' is a reseller's name
            msg = "[admin] WARNING: only reseller admins exist and one is named 'admin'; rename it to recover"
    elif RESET:
        a = next((x for x in owners if x.username == ADMIN), None) or (sudo or owners)[0]
        taken = any(x.username == ADMIN and x is not a for x in panel_admins)   # 'admin' used by a reseller
        if not taken:
            a.username = ADMIN
        pw0 = new_pw()
        set_pw(a, pw0)
        SHOW.append((a.username, pw0))
        msg = "[admin] RESET_ADMIN_PASSWORD -> login reset (remove the variable now)"
    elif FIXED:
        a = next((x for x in owners if x.username == ADMIN), None) or (sudo or owners)[0]
        taken = any(x.username == ADMIN and x is not a for x in panel_admins)
        if taken:
            msg = "[admin] WARNING: AIZEN_ADMIN_USER is the name of a reseller panel -> login left as it is"
        else:
            changed = a.username != ADMIN
            a.username = ADMIN
            try:
                same = pwd.verify(ENV_P, a.hashed_password)
            except Exception:
                same = False
            if changed or not same:
                set_pw(a, ENV_P)           # only when it really changed: open panel sessions stay valid otherwise
            a.is_sudo = True
            SHOW.append((ADMIN, ENV_P))
            msg = "[admin] fixed login from AIZEN_ADMIN_USER / AIZEN_ADMIN_PASS"
    else:
        if not sudo:
            owners[0].is_sudo = True
        msg = "[admin] your admin username/password kept (change them any time from the panel menu)"
    sys_pw = secrets.token_urlsafe(24)
    s = db.query(Admin).filter(Admin.username == SYSTEM).first()
    if s is None:
        db.add(Admin(username=SYSTEM, hashed_password=pwd.hash(sys_pw), is_sudo=True))
    else:
        set_pw(s, sys_pw)
    db.commit()
    print(msg, flush=True)
for _u, _p in SHOW:
    save_pw(_u, _p)                    # private file only, never the log

os.makedirs("/run/aizen", exist_ok=True)
_tmp = CRED + ".tmp"
with open(_tmp, "w") as f:
    json.dump({"username": SYSTEM, "password": sys_pw}, f); f.flush(); os.fsync(f.fileno())
os.chmod(_tmp, 0o600)
os.replace(_tmp, CRED)
print("[admin] support bots credentials ready", flush=True)
