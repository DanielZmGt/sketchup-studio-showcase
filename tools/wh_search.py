"""Shortlist lightweight 3D Warehouse models. Search needs no login.

    python tools/wh_search.py sofa="modern sectional sofa" car="sedan car" [--max-kb 1500] [--out shortlist.json]

Keeps results that have a SketchUp 2017-2022 binary between 30 KB and --max-kb,
ranked by downloads, top 5 per key.
"""
import argparse, json, urllib.parse, urllib.request, concurrent.futures as cf

API = "https://3dwarehouse.sketchup.com/warehouse/v1.0"
VERSIONS = ["s21", "s26", "s25", "s24", "s23", "s22"]  # s21 primero: es la que descarga docs/warehouse.md


def get(url):
    with urllib.request.urlopen(url, timeout=30) as r:
        return json.load(r)


def shortlist(key, query, max_kb):
    url = f"{API}/entities?" + urllib.parse.urlencode(
        {"q": query, "contentType": "3dw", "count": 30, "sortBy": "popularity DESC"})
    out = []
    for e in get(url).get("entries", []):
        ver = next((v for v in VERSIONS if v in (e.get("binaryNames") or [])), None)
        if not ver:
            continue
        try:
            size = (get(f"{API}/entities/{e['id']}/binaries").get(ver) or {}).get("fileSize") or 0
        except Exception:
            continue
        if 30_000 < size < max_kb * 1024:
            out.append({"key": key, "id": e["id"], "title": e.get("title"), "ver": ver,
                        "kb": size // 1024, "downloads": e.get("downloads", 0),
                        "url": f"https://3dwarehouse.sketchup.com/model/{e['id']}"})
    out.sort(key=lambda c: -c["downloads"])
    return key, out[:5]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("queries", nargs="+", help='key="search words"')
    ap.add_argument("--max-kb", type=int, default=1500)
    ap.add_argument("--out")
    a = ap.parse_args()
    pairs = [q.split("=", 1) for q in a.queries]
    with cf.ThreadPoolExecutor(8) as ex:
        res = dict(ex.map(lambda kv: shortlist(kv[0], kv[1], a.max_kb), pairs))
    if a.out:
        json.dump(res, open(a.out, "w"), indent=1)
    for k, v in res.items():
        print(k)
        for c in v:
            print(f"   {c['kb']:>5} KB  {c['downloads']:>7} dl  {c['ver']}  {c['id']}  {c['title']}")


if __name__ == "__main__":
    main()
