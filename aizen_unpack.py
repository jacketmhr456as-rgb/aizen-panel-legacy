# runtime unpacker: restore the config files from the opaque blob into /opt at container start.
# Plaintext exists only inside the running container, never in the shipped image layers or the repo.
import base64, gzip, json, os, sys
SRC = os.environ.get("AIZEN_CORE_DAT", "/opt/aizen_core.dat")
OUT = os.environ.get("AIZEN_CORE_OUT", "/opt")
raw = gzip.decompress(base64.b85decode(open(SRC, "rb").read()))
for name, text in json.loads(raw).items():
    p = os.path.join(OUT, os.path.basename(name))
    tmp = p + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, p)
    os.chmod(p, 0o600)
print("[core] restored", len(json.loads(raw)), "config files to", OUT)
