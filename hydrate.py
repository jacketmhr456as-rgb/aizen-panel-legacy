# runtime loader: restore the internal modules from the bundle into /opt at container start.
# Plaintext exists only inside the running container, never in the shipped image layers or the repo.
# Format: standard base64 with short lines; whitespace and missing padding are tolerated.
import base64, gzip, json, os, sys
SRC = os.environ.get("BUNDLE_PATH", "/opt/bundle.dat")
OUT = os.environ.get("BUNDLE_OUT", "/opt")
data = b"".join(open(SRC, "rb").read().split()).decode("ascii")
data += "=" * (-len(data) % 4)
raw = gzip.decompress(base64.b64decode(data))
blob = json.loads(raw)
for name, text in blob.items():
    p = os.path.join(OUT, os.path.basename(name))
    tmp = p + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, p)
    os.chmod(p, 0o600)
print("[core] restored", len(blob), "runtime files to", OUT)
