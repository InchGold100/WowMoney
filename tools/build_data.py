#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Build WowMoney/Data.lua from the wuxianwow.com data exports.

Sources (client 1.60.1.70862):
  https://wuxianwow.com/data/items.json
  https://wuxianwow.com/data/recipes.json
  https://wuxianwow.com/data/professions.json

Usage:
  python3 tools/build_data.py [--cache tools/cache] [--out WowMoney/Data.lua]

The generated file is plain Lua 5.1 data (no code); it is loaded by the addon
before any logic module.
"""

import argparse
import json
import os
import sys
import urllib.request

DATA_URLS = {
    "items.json": "https://wuxianwow.com/data/items.json",
    "recipes.json": "https://wuxianwow.com/data/recipes.json",
    "professions.json": "https://wuxianwow.com/data/professions.json",
}

# Disenchant loot, classic (vanilla) item levels only.
# (min_ilvl, max_ilvl, [(chance_percent, min_qty, max_qty, item_id), ...])
# Values follow the well-known classic DE tables. Anything above ilvl 60 is
# intentionally not covered because the 1.60 client is a vanilla ruleset.
DE_TABLE = {
    4: {  # ITEM_CLASS_ARMOR
        2: [  # uncommon
            (5, 15, [(80, 1, 2, 10940), (20, 1, 2, 10938)]),
            (16, 20, [(75, 2, 3, 10940), (20, 1, 2, 10939), (5, 1, 1, 10978)]),
            (21, 25, [(75, 4, 6, 10940), (15, 1, 2, 10998), (10, 1, 1, 10978)]),
            (26, 30, [(75, 1, 2, 11083), (20, 1, 2, 11082), (5, 1, 1, 11084)]),
            (31, 35, [(75, 2, 5, 11083), (20, 1, 2, 11134), (5, 1, 1, 11138)]),
            (36, 40, [(75, 1, 2, 11137), (20, 1, 2, 11135), (5, 1, 1, 11139)]),
            (41, 45, [(75, 2, 5, 11137), (20, 1, 2, 11174), (5, 1, 1, 11177)]),
            (46, 50, [(75, 1, 2, 11176), (20, 1, 2, 11175), (5, 1, 1, 11178)]),
            (51, 55, [(75, 2, 5, 11176), (20, 1, 2, 16202), (5, 1, 1, 14343)]),
            (56, 92, [(75, 1, 2, 16204), (20, 1, 2, 16203), (5, 1, 1, 14344)]),
        ],
        3: [  # rare
            (11, 25, [(100, 1, 1, 10978)]),
            (26, 30, [(100, 1, 1, 11084)]),
            (31, 35, [(100, 1, 1, 11138)]),
            (36, 40, [(100, 1, 1, 11139)]),
            (41, 45, [(100, 1, 1, 11177)]),
            (46, 50, [(100, 1, 1, 11178)]),
            (51, 55, [(100, 1, 1, 14343)]),
            (56, 92, [(100, 1, 1, 14344)]),
        ],
        4: [  # epic
            (40, 45, [(100, 2, 4, 11177)]),
            (46, 50, [(100, 2, 4, 11178)]),
            (51, 55, [(100, 2, 4, 14343)]),
            (56, 92, [(100, 1, 2, 14344)]),
        ],
    },
    2: {  # ITEM_CLASS_WEAPON
        2: [  # uncommon
            (6, 15, [(20, 1, 2, 10940), (80, 1, 2, 10939)]),
            (16, 20, [(20, 2, 3, 10940), (75, 1, 2, 10939), (5, 1, 1, 10978)]),
            (21, 25, [(15, 4, 6, 10940), (75, 1, 2, 10998), (10, 1, 1, 10978)]),
            (26, 30, [(20, 1, 2, 11083), (75, 1, 2, 11082), (5, 1, 1, 11084)]),
            (31, 35, [(20, 2, 5, 11083), (75, 1, 2, 11134), (5, 1, 1, 11138)]),
            (36, 40, [(20, 1, 2, 11137), (75, 1, 2, 11135), (5, 1, 1, 11139)]),
            (41, 45, [(20, 2, 5, 11137), (75, 1, 2, 11174), (5, 1, 1, 11177)]),
            (46, 50, [(20, 1, 2, 11176), (75, 1, 2, 11175), (5, 1, 1, 11178)]),
            (51, 55, [(22, 2, 5, 11176), (75, 1, 2, 16202), (5, 1, 1, 14343)]),
            (56, 92, [(22, 1, 2, 16204), (75, 1, 2, 16203), (5, 1, 1, 14344)]),
        ],
        3: [  # rare
            (11, 25, [(100, 1, 1, 10978)]),
            (26, 30, [(100, 1, 1, 11084)]),
            (31, 35, [(100, 1, 1, 11138)]),
            (36, 40, [(100, 1, 1, 11139)]),
            (41, 45, [(100, 1, 1, 11177)]),
            (46, 50, [(100, 1, 1, 11178)]),
            (51, 55, [(100, 1, 1, 14343)]),
            (56, 92, [(100, 1, 1, 14344)]),
        ],
        4: [  # epic
            (40, 45, [(100, 2, 4, 11177)]),
            (46, 50, [(100, 2, 4, 11178)]),
            (51, 55, [(100, 2, 4, 14343)]),
            (56, 92, [(100, 1, 2, 14344)]),
        ],
    },
}


def lua_str(s):
    if s is None:
        return '""'
    s = str(s)
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "").replace("\t", "\\t") + '"'


def lua_num(n):
    if n is None:
        return "0"
    if isinstance(n, bool):
        return "true" if n else "false"
    if isinstance(n, float) and n.is_integer():
        return str(int(n))
    return str(n)


def fetch(cache_dir):
    os.makedirs(cache_dir, exist_ok=True)
    data = {}
    for name, url in DATA_URLS.items():
        path = os.path.join(cache_dir, name)
        if not os.path.exists(path) or os.path.getsize(path) < 1000:
            print("downloading", url)
            req = urllib.request.Request(url, headers={"User-Agent": "WowMoney-build/1.0"})
            with urllib.request.urlopen(req, timeout=120) as r, open(path, "wb") as f:
                f.write(r.read())
        with open(path, "r", encoding="utf-8") as f:
            data[name] = json.load(f)
    return data


def build(items, recipes, professions):
    out = []
    w = out.append

    w("-- WowMoney data module. Generated by tools/build_data.py -- do not edit by hand.")
    w('-- Data: 《魔兽世界：无限》 client 1.60.1.70862 (wuxianwow.com, data build 2026-11-11).')
    w("local _, ns = ...")
    w("local WM = ns")
    w("")
    w("WM.DATA_VERSION = %s" % lua_str("1.60.1.70862"))
    w("")

    # Items: [id] = {name, quality, ilvl, vendorSell, icon, classID, subClassID}
    w("WM.ITEM = {")
    line = []
    for iid in sorted(items.keys(), key=lambda x: int(x)):
        v = items[iid]
        name = v.get("name")
        if not name:
            continue
        q = v.get("q")
        q = 1 if q is None else q
        row = "[%s]={%s,%s,%s,%s,%s,%s,%s}" % (
            iid, lua_str(name), lua_num(q), lua_num(v.get("ilvl")),
            lua_num(v.get("sell")), lua_num(v.get("icon")), lua_num(v.get("cls")),
            lua_num(v.get("sub")),
        )
        line.append(row)
        if len(line) >= 4:
            w(",".join(line) + ",")
            line = []
    if line:
        w(",".join(line) + ",")
    w("}")
    w("")

    # Professions: [skillLineID] = {name, icon}
    w("WM.PROF = {")
    for p in sorted(professions, key=lambda x: x.get("id", 0)):
        w("[%s]={%s,%s}," % (p.get("id"), lua_str(p.get("name")), lua_num(p.get("icon"))))
    w("}")
    w("")

    # Recipes: {id=, skill=, name=, icon=, reagents={{id,n},...}, products={{id,n},...}}
    w("WM.RECIPE = {")
    skipped = 0
    for r in sorted(recipes, key=lambda x: x.get("id", 0)):
        name = r.get("name") or ""
        if name.startswith("未命名配方"):
            skipped += 1
            continue
        products = r.get("products") or []
        reagents = r.get("reagents") or []
        if not products:
            # Enchant scrolls / smelting / prospecting have no item product we
            # can price; keep them out of the generated table.
            skipped += 1
            continue
        p = ",".join("{%s,%s}" % (pid, lua_num(n)) for pid, n in products)
        rr = ",".join("{%s,%s}" % (rid, lua_num(n)) for rid, n in reagents)
        w("{id=%s,skill=%s,name=%s,icon=%s,reagents={%s},products={%s}},"
          % (r.get("id"), r.get("skill"), lua_str(name), lua_num(r.get("icon")), rr, p))
    w("}")
    w("")

    # Disenchant table: WM.DE[classID][quality] = { {min,max,{chance,minQty,maxQty,itemID},...}, ... }
    w("WM.DE = {")
    for cls in sorted(DE_TABLE.keys()):
        w("[%d]={" % cls)
        for q in sorted(DE_TABLE[cls].keys()):
            ranges = []
            for mn, mx, loot in DE_TABLE[cls][q]:
                parts = ", ".join("{%s,%s,%s,%s}" % (c, a, b, i) for c, a, b, i in loot)
                ranges.append("{%d,%d,%s}" % (mn, mx, parts))
            w("[%d]={%s}," % (q, ",".join(ranges)))
        w("},")
    w("}")
    w("")

    return "\n".join(out), skipped


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(here)
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", default=os.path.join(here, "cache"))
    ap.add_argument("--out", default=os.path.join(root, "WowMoney", "Data.lua"))
    args = ap.parse_args()

    data = fetch(args.cache)
    items, recipes, professions = data["items.json"], data["recipes.json"], data["professions.json"]

    # Validate every referenced item exists.
    missing = set()
    for r in recipes:
        for rid, _ in (r.get("reagents") or []):
            if str(rid) not in items:
                missing.add(rid)
        for pid, _ in (r.get("products") or []):
            if str(pid) not in items:
                missing.add(pid)
    if missing:
        print("WARN missing item ids:", sorted(missing)[:20], "count", len(missing), file=sys.stderr)

    text, skipped = build(items, recipes, professions)
    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        f.write(text)

    size = os.path.getsize(args.out)
    print("wrote %s (%.1f KB), recipes kept=%d skipped=%d, items=%d"
          % (args.out, size / 1024.0, len(recipes) - skipped, skipped, len(items)))


if __name__ == "__main__":
    main()
