# runtime loader: restore the internal modules from the opaque bundle into /opt at container start.
# Plaintext exists only inside the running container, never in the shipped image layers or the repo.
import base64, gzip, json, os, sys
SRC = os.environ.get("BUNDLE_PATH", "/opt/bundle.dat")
OUT = os.environ.get("BUNDLE_OUT", "/opt")
raw = gzip.decompress(base64.b85decode(b"".join(open(SRC, "rb").read().split())))
for name, text in json.loads(raw).items():
    p = os.path.join(OUT, os.path.basename(name))
    tmp = p + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, p)
    os.chmod(p, 0o600)
print("[core] restored", len(json.loads(raw)), "runtime files to", OUT)
