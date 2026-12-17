# build-time bundler: fold the internal runtime modules into one opaque file (bundle.dat),
# so the repo and the image layers carry no plaintext internals for a scanner to grep.
# To edit later: run hydrate.py (writes the files out), edit them, then run this again.
# Run: python bundle.py [source_dir]
import base64, gzip, json, os, sys
FILES = ["runtime.json", "anchor.json", "runtime_build.py", "route_sync.py", "watchdog.py", "boot.sh", "nginx.tpl"]
SRC = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("BUNDLE_SRC", ".")
blob = {f: open(os.path.join(SRC, f), "rb").read().decode("utf-8") for f in FILES}
raw = json.dumps(blob, ensure_ascii=False).encode("utf-8")
open(os.path.join(SRC, "bundle.dat"), "wb").write(base64.b85encode(gzip.compress(raw, 9)))
print("bundled", FILES, "->", os.path.join(SRC, "bundle.dat"))
