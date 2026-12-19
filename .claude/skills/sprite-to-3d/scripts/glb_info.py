"""One line per .glb: triangles, size, bones, clips with their lengths, embedded pictures.

    python -I glb_info.py <file.glb> ...

Reads only the file's header and JSON, so it is safe on a file that was just downloaded.
"""
import hashlib
import json
import struct
import sys


def load(path):
    with open(path, "rb") as f:
        f.read(12)
        n, _ = struct.unpack("<I4s", f.read(8))
        doc = json.loads(f.read(n))
        rest = f.read()
    size = struct.unpack("<I4s", rest[:8])[0] if rest else 0
    return doc, rest[8:8 + size]


def describe(path):
    doc, data = load(path)
    acc = doc["accessors"]
    tris = sum(acc[p["indices"] if "indices" in p else p["attributes"]["POSITION"]]["count"] // 3   # unindexed: 3 corners each
               for m in doc.get("meshes", []) for p in m["primitives"])
    lo, hi = [1e9] * 3, [-1e9] * 3
    for m in doc.get("meshes", []):
        for p in m["primitives"]:
            a = acc[p["attributes"]["POSITION"]]
            lo, hi = [min(x, y) for x, y in zip(lo, a["min"])], [max(x, y) for x, y in zip(hi, a["max"])]
    pictures = []
    for i in doc.get("images", []):
        v = doc["bufferViews"][i["bufferView"]]
        raw = data[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        pictures.append(f"{i.get('mimeType', '?')} {len(raw) // 1024} kB {hashlib.md5(raw).hexdigest()[:8]}")
    return dict(
        triangles=tris, size=[round(h - l, 3) for l, h in zip(lo, hi)], lowest=round(lo[1], 3),
        bones=[len(s["joints"]) for s in doc.get("skins", [])],
        bone_names=[doc["nodes"][j].get("name", "") for s in doc.get("skins", []) for j in s["joints"]],
        clips=[(a.get("name", ""), round(max(acc[s["input"]]["max"][0] for s in a["samplers"]), 3))
               for a in doc.get("animations", [])],
        pictures=pictures)


if __name__ == "__main__":
    for path in sys.argv[1:]:
        d = describe(path)
        print(f"{path.split('/')[-1]}: {d['triangles']} triangles, size {d['size']} (x, y up, z front), "
              f"lowest point {d['lowest']}, bones {d['bones'] or 'none'}, clips {d['clips'] or 'none'}, "
              f"pictures {d['pictures']}")
