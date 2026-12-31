#!/usr/bin/env python3
"""按 tools/kb/sources_map.json 把知识库构建源的维基来源升级为专业标准/手册/论文来源。

用法：
  python tools/upgrade_sources.py            # 应用映射并写回 base_kb.json 与 additions/*.json
  python tools/upgrade_sources.py --check    # 只校验映射覆盖与字段，不写文件

映射覆盖 197 条原维基条目：93 条专业条目 + 104 条品种条目。
脚本幂等：已升级的条目再次运行不会改变结果。
"""
import argparse
import glob
import io
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KB_DIR = os.path.join(ROOT, "tools", "kb")
MAP_PATH = os.path.join(KB_DIR, "sources_map.json")
BASE = os.path.join(KB_DIR, "base_kb.json")
ADD_DIR = os.path.join(KB_DIR, "additions")


def source_paths():
    return [BASE] + sorted(glob.glob(os.path.join(ADD_DIR, "*.json")))


def load_entries():
    out = []
    for p in source_paths():
        j = json.load(io.open(p, encoding="utf-8"))
        es = j["entries"] if isinstance(j, dict) else j
        out.append((p, j, es))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args()

    m = json.load(io.open(MAP_PATH, encoding="utf-8"))
    mapping = dict(m["entries"])
    # 专业条目映射只含来源字段；品种条目映射是完整字段
    docs = load_entries()
    all_ids = {e["id"] for _, _, es in docs for e in es}
    wiki_ids = {e["id"] for _, _, es in docs for e in es
                if "维基" in (e.get("source") or "") or "维基" in (e.get("license") or "")}
    map_ids = set(mapping) | set(m["breeds"])
    errs = []
    for eid in wiki_ids - map_ids:
        errs.append(f"维基条目缺来源映射：{eid}")
    for eid in map_ids - all_ids:
        errs.append(f"映射指向不存在的条目：{eid}")
    if errs:
        print("校验失败：")
        for x in errs:
            print("  -", x)
        sys.exit(1)

    changed = 0
    for p, j, es in docs:
        dirty = False
        for e in es:
            eid = e["id"]
            if eid in mapping:
                v = mapping[eid]
                e["source"] = v["src"]
                e["url"] = v["url"]
                e["ref"] = v["ref"]
                e["license"] = v["lic"]
                e["evidence_level"] = v["ev"]
                if "doi" in v:
                    e["doi"] = v["doi"]
                else:
                    e.pop("doi", None)
                dirty = True
                changed += 1
            elif eid in m["breeds"]:
                v = m["breeds"][eid]
                e["source"] = v["source"]
                e["url"] = v["url"]
                e["ref"] = v["ref"]
                e["license"] = v["license"]
                e["evidence_level"] = v["evidence_level"]
                dirty = True
                changed += 1
            s = e.get("source") or ""
            if not e.get("evidence_level"):
                if any(k in s for k in ("MSD", "ASPCA", "VCA", "PetMD", "American Lung", "International Cat Care", "Indoor Pet")):
                    e["evidence_level"] = "权威兽医手册／指南"
                elif "喻式法" in s or "饲疗" in s or "药疗" in s or "相牧" in s:
                    e["evidence_level"] = "喻式法原文"
                else:
                    e["evidence_level"] = "通用兽医常识"
                dirty = True
        if dirty and not a.check:
            text = json.dumps(j, ensure_ascii=False, indent=1) + "\n"
            io.open(p, "w", encoding="utf-8", newline="\n").write(text)
            print("wrote", os.path.relpath(p, ROOT))

    print(f"共应用 {changed} 条来源映射；剩余维基条目 {sum(1 for _, _, es in docs for e in es if '维基' in (e.get('source') or '') or '维基' in (e.get('license') or ''))}")
    if a.check:
        print("--check 通过，未写文件")


if __name__ == "__main__":
    main()
