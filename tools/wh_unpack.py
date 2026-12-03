"""Unpack a wh_bundle.bin (made by the browser snippet in docs/warehouse.md) into a components folder.

    python tools/wh_unpack.py D:/Downloads/wh_bundle.bin projects/<slug>/components

Bundle format: uint32 LE header length, JSON index [{k, off, len}], then the concatenated .skp bytes.
The bundle is deleted after a successful unpack.
"""
import json, os, struct, sys

src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
data = open(src, "rb").read()
n = struct.unpack("<I", data[:4])[0]
index = json.loads(data[4:4 + n])
base = 4 + n
for e in index:
    if "err" in e:
        print(f"{e['k']}: download failed (HTTP {e['err']})")
        continue
    path = os.path.join(dst, e["k"] + ".skp")
    with open(path, "wb") as f:
        f.write(data[base + e["off"]: base + e["off"] + e["len"]])
    print(f"{e['k']}.skp  {e['len'] // 1024} KB")
os.remove(src)
