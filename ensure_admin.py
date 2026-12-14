# AIZEN admin manager (runs on every start)
#  - first install (no panel admin yet): creates "admin" with a RANDOM password (never admin/admin on a public address)
#    the password is printed once in the deploy log and kept in /var/lib/marzban/aizen_admin.txt (0600)
#  - after that it NEVER touches your admin: a username/password changed from the panel menu stays forever
#  - forgot it? set RESET_ADMIN_PASSWORD=1 + redeploy -> a NEW random password (printed in the log), then remove the variable
#  - creates a hidden internal admin for the support bots (random password, rotated every start)
import json, os, secrets, sys
from datetime import datetime, timezone
sys.path.insert(0, "/code")
ADMIN = "admin"
PW_FILE = "/var/lib/marzban/aizen_admin.txt"
def new_pw():
    return secrets.token_urlsafe(12)
def save_pw(user, pw):
    try:
        tmp = PW_FILE + ".tmp"
        with open(tmp, "w") as f:
            f.write(f"username: {user}\npassword: {pw}\n(change it from the panel menu, then delete this file)\n")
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
            msg = "[admin] first install: admin created with a random password"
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
        msg = f"[admin] RESET_ADMIN_PASSWORD -> new random password for {a.username} (remove the variable now)"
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
    save_pw(_u, _p)
    print("[admin] ==================================================", flush=True)
    print(f"[admin]  panel login   username: {_u}   password: {_p}", flush=True)
    print("[admin]  (also saved in /var/lib/marzban/aizen_admin.txt)", flush=True)
    print("[admin] ==================================================", flush=True)

os.makedirs("/run/aizen", exist_ok=True)
_tmp = CRED + ".tmp"
with open(_tmp, "w") as f:
    json.dump({"username": SYSTEM, "password": sys_pw}, f); f.flush(); os.fsync(f.fileno())
os.chmod(_tmp, 0o600)
os.replace(_tmp, CRED)
print("[admin] support bots credentials ready", flush=True)
