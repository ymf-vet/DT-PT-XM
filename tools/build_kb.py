#!/usr/bin/env python3
"""合并知识库：base_kb.json（v0.1.0 基线）+ additions/*.json → params/kb.json 与 app/assets/kb/kb.json。

用法：
  python tools/build_kb.py            # 校验并写出
  python tools/build_kb.py --check    # 只校验，不写文件

校验项：
  - 必填字段齐全（id/cat/title/aliases/species/summary/signs/red_flags/do/dont/source/url/ref/license）
  - id 唯一；cat 在 12 个分类内；species ∈ dog|cat|both
  - 溯源：source / license / evidence_level 必填；url 为 http(s)；doi 以 10. 开头；禁止维基百科来源
  - summary ≥ 10 字；aliases 非空；do/dont 至少一项
  - 剂量守门：summary/signs/red_flags/do/dont 不出现带数字的剂量单位（mg/kg、ml、片/粒/支 等）；ref 字段豁免
"""
import argparse
import glob
import io
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KB_DIR = os.path.join(ROOT, "tools", "kb")
BASE = os.path.join(KB_DIR, "base_kb.json")
ADD_DIR = os.path.join(KB_DIR, "additions")
OUT_PARAMS = os.path.join(ROOT, "params", "kb.json")
OUT_ASSETS = os.path.join(ROOT, "app", "assets", "kb", "kb.json")

VERSION = "kb-1.1.0"
CATS = ["品种", "生命周期", "毒物", "传染病", "寄生虫", "急症", "症状", "疾病", "营养", "养护", "行为", "读卡"]
SPECIES = {"dog", "cat", "both"}
REQUIRED = ["id", "cat", "title", "aliases", "species", "summary", "signs", "red_flags", "do", "dont", "source", "url", "ref", "license", "evidence_level"]
LICENSE_NOTE = (
    "专业条目以 MSD Veterinary Manual（默沙东兽医手册，英文版摘要改写）、"
    "ASPCA Animal Poison Control、美国肺脏协会、VCA Hospitals、PetMD 兽医撰写资料、"
    "International Cat Care、Ohio State Indoor Pet Initiative 等权威兽医来源为据，"
    "并纳入同行评审论文（如 Uenoyama et al., Science Advances 2021, DOI: 10.1126/sciadv.abd9135, CC BY 4.0）；"
    "品种条目以 FCI / CFA 官方品种标准为依据，寿命与健康倾向另标通用兽医常识；"
    "喻式法条目引自本仓库原文册（节号）。每条均保留 source / url / ref / license / evidence_level "
    "溯源字段；不采用维基百科作为知识库来源，不整篇搬运，不出现剂量。"
)

# 剂量守门：这些字段里不出现带数字的剂量（药疗公众端红线）
DOSE_PAT = re.compile(
    r"(?i)(\d+(?:\.\d+)?\s*(?:mg|ml|mcg|μg|ug|iu|g)\b)"
    r"|(\d+(?:\.\d+)?\s*(?:毫克|毫升|微克|国际单位|片|粒|支|滴))"
    r"|(mg\s*/\s*kg)|(ml\s*/\s*kg)"
)
DOSE_FIELDS = ["summary", "signs", "red_flags", "do", "dont"]

# 会被卡面常用词（干物质 DM、脂肪 fat、生肉 raw 等）误命中的短 ASCII 别名：
# 卡面匹配按"标题/别名子串"，这些键必须过滤，否则「CKD 饲疗」卡会命中糖尿病。
AMBIGUOUS_ALIASES = {"DM", "fat", "raw", "HD", "PL", "IBP", "CBD"}


def default_license(e):
    s = e.get("source", "")
    if any(k in s for k in ("饲疗", "药疗", "相牧", "设计总纲", "喻式法")):
        return "原文节号"
    if any(k in s for k in ("MSD", "ASPCA", "FCI", "CFA", "VCA", "PetMD", "Science Advances", "Indoor Pet", "International Cat Care", "肺脏协会")):
        return "改写引用"
    return "常识"


def load_additions():
    out = []
    for p in sorted(glob.glob(os.path.join(ADD_DIR, "*.json"))):
        j = json.load(io.open(p, encoding="utf-8"))
        es = j["entries"] if isinstance(j, dict) else j
        for e in es:
            e["_file"] = os.path.basename(p)
            out.append(e)
    return out


def validate(entries):
    errs = []
    seen = {}
    for e in entries:
        eid = e.get("id", "?")
        src = e.get("_file", "base")
        for k in REQUIRED:
            if k not in e:
                errs.append(f"{src}:{eid} 缺字段 {k}")
        if eid in seen:
            errs.append(f"{src}:{eid} id 重复（另见 {seen[eid]}）")
        seen[eid] = src
        if e.get("cat") not in CATS:
            errs.append(f"{src}:{eid} 分类非法 {e.get('cat')}")
        if e.get("species") not in SPECIES:
            errs.append(f"{src}:{eid} species 非法 {e.get('species')}")
        if len(e.get("summary", "")) < 10:
            errs.append(f"{src}:{eid} summary 太短")
        if not e.get("aliases"):
            errs.append(f"{src}:{eid} aliases 为空")
        if not (e.get("do") or e.get("dont")):
            errs.append(f"{src}:{eid} do/dont 均为空")
        if not e.get("source"):
            errs.append(f"{src}:{eid} source 为空")
        if "维基" in (e.get("source") or "") or "维基" in (e.get("license") or ""):
            errs.append(f"{src}:{eid} 仍引用维基百科（来源升级红线）")
        if not e.get("license"):
            errs.append(f"{src}:{eid} 缺 license")
        if not e.get("evidence_level"):
            errs.append(f"{src}:{eid} 缺 evidence_level")
        u = e.get("url")
        if u is not None and not (isinstance(u, str) and (u.startswith("http://") or u.startswith("https://"))):
            errs.append(f"{src}:{eid} url 非法 {u}")
        if e.get("doi") and not str(e["doi"]).startswith("10."):
            errs.append(f"{src}:{eid} doi 非法 {e['doi']}")
        for f in DOSE_FIELDS:
            v = e.get(f, "")
            txt = v if isinstance(v, str) else " ".join(v or [])
            m = DOSE_PAT.search(txt)
            if m:
                errs.append(f"{src}:{eid} 字段 {f} 出现疑似剂量「{m.group(0)}」：{txt[:60]}")
    return errs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args()

    base = json.load(io.open(BASE, encoding="utf-8"))
    entries = []
    for e in base["entries"]:
        e = dict(e)
        e.setdefault("url", None)
        e.setdefault("license", default_license(e))
        e["_file"] = "base"
        entries.append(e)
    for e in load_additions():
        e.setdefault("url", None)
        entries.append(e)

    errs = validate(entries)
    if errs:
        print("校验失败：")
        for x in errs:
            print("  -", x)
        sys.exit(1)

    # 别名冲突清理：若某别名恰好是另一条目的标题，则从该条目别名中移除（避免搜索时两条同时命中）
    title_owner = {}
    for e in entries:
        title_owner.setdefault(e["title"], e["id"])
    for e in entries:
        e["aliases"] = [
            a for a in e.get("aliases", [])
            if a == e["title"] or title_owner.get(a, e["id"]) == e["id"]
        ]
    order = {c: i for i, c in enumerate(CATS)}
    entries.sort(key=lambda e: order.get(e["cat"], 99))  # 稳定排序：同分类内保持基线在前、新增在后
    clean = []
    for e in entries:
        e = {k: v for k, v in e.items() if not k.startswith("_")}
        if "url" not in e:
            e["url"] = None
        # 过滤歧义短别名（避免 DM 干物质误命中糖尿病）
        al = [x for x in e.get("aliases", []) if x not in AMBIGUOUS_ALIASES]
        e["aliases"] = al
        clean.append(e)

    doc = {
        "version": VERSION,
        "title": base.get("title", "喻式法 · 养宠知识库"),
        "disclaimer": base.get(
            "disclaimer", "本知识库为科普参考，不构成诊断或处方；任何治疗决定请由执业兽医作出。"
        ),
        "license_note": LICENSE_NOTE,
        "entries": clean,
    }
    stats = {}
    for e in clean:
        stats[e["cat"]] = stats.get(e["cat"], 0) + 1
    print(f"共 {len(clean)} 条：", " / ".join(f"{c} {stats.get(c, 0)}" for c in CATS))
    by_license = {}
    for e in clean:
        by_license[e["license"]] = by_license.get(e["license"], 0) + 1
    print("许可分布：", by_license)
    if a.check:
        print("--check 通过，未写文件")
        return
    text = json.dumps(doc, ensure_ascii=False, indent=1) + "\n"
    for p in (OUT_PARAMS, OUT_ASSETS):
        os.makedirs(os.path.dirname(p), exist_ok=True)
        io.open(p, "w", encoding="utf-8", newline="\n").write(text)
        print("wrote", os.path.relpath(p, ROOT), len(text.encode("utf-8")), "bytes")


if __name__ == "__main__":
    main()
