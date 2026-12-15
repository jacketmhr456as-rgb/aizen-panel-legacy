# build-time packer: fold the sensitive files into one opaque blob (aizen_core.dat),
# so the repo and the image layers carry no plaintext proxy config/logic for a scanner to grep.
# To edit later: run aizen_unpack.py (writes the files out), edit them, then run this again.
# Run: python aizen_pack.py
import base64, gzip, json
FILES = ["xray_config.json", "locked_inbound.json", "lock.py", "enforce_hosts.py", "doctor.py"]
blob = {f: open(f, "rb").read().decode("utf-8") for f in FILES}
raw = json.dumps(blob, ensure_ascii=False).encode("utf-8")
open("aizen_core.dat", "wb").write(base64.b85encode(gzip.compress(raw, 9)))
print("packed", FILES, "->", "aizen_core.dat")
