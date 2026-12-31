#!/usr/bin/env python3
"""抓取养宠知识库的外部参考资料（维基百科 / MSD 兽医手册 / ASPCA），只做缓存，不直接改 kb.json。

用法：
  python tools/fetch_kb_sources.py --wiki     # 按 tools/topics_legacy.json 抓中文维基摘要（历史工具，当前管线不用）
  python tools/fetch_kb_sources.py --pages    # 按 tools/sources.json 的 fetch_pages 抓 MSD/ASPCA 页面正文
  python tools/fetch_kb_sources.py --all

输出：
  tools/cache/wiki_extracts.json   {请求标题: {"title": 实际标题, "extract": 摘要, "missing": bool}}
  tools/cache/pages/<name>.txt     页面正文（去标签）
  tools/cache/pages/index.json      {url: {"file":..., "chars":...}}

只用标准库（urllib / json / re / html）。维基百科在部分沙箱内无法直连，
脚本会按 1.2 s 间隔请求；被限流（HTTP 429）时指数退避重试 3 次。
"""
import argparse
import html
import io
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, "tools", "cache")
UA = "YushiKbFetcher/0.2 (pet knowledge base; contact: local) Mozilla/5.0"


def _get(url: str, tries: int = 3, timeout: int = 25) -> bytes:
    last = None
    for i in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return r.read()
        except Exception as e:  # noqa: BLE001
            last = e
            time.sleep(2.0 * (i + 1))
    raise RuntimeError(f"GET failed: {url}: {last}")


def fetch_wiki() -> None:
    topics_path = os.path.join(ROOT, "tools", "topics_legacy.json")
    topics = json.load(io.open(topics_path, encoding="utf-8"))
    titles = [t["wiki_title"] for t in topics]
    out_path = os.path.join(CACHE, "wiki_extracts.json")
    old = {}
    if os.path.exists(out_path):
        old = json.load(io.open(out_path, encoding="utf-8"))
    for i in range(0, len(titles), 10):
        batch = titles[i : i + 10]
        q = urllib.parse.urlencode(
            {
                "action": "query",
                "format": "json",
                "prop": "extracts",
                "explaintext": "1",
                "exintro": "1",
                "exlimit": "max",
                "variant": "zh-cn",
                "redirects": "1",
                "titles": "|".join(batch),
            }
        )
        raw = _get("https://zh.wikipedia.org/w/api.php?" + q)
        j = json.loads(raw.decode("utf-8"))
        pages = (j.get("query") or {}).get("pages") or {}
        redirects = {r["to"]: r["from"] for r in (j.get("query") or {}).get("redirects") or []}
        for p in pages.values():
            t = p.get("title", "")
            req = redirects.get(t, t)
            old[req] = {
                "title": t,
                "missing": "missing" in p,
                "extract": (p.get("extract") or "")[:1200],
            }
        print(f"wiki batch {i // 10 + 1}: {len(pages)} pages")
        time.sleep(1.2)
    json.dump(old, io.open(out_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("saved", out_path, len(old))


def _html_to_text(raw: str) -> str:
    raw = re.sub(r"(?is)<(script|style|noscript)[^>]*>.*?</\1>", " ", raw)
    txt = html.unescape(re.sub(r"(?s)<[^>]+>", "\n", raw))
    lines = [l.strip() for l in txt.splitlines() if l.strip()]
    return "\n".join(lines)


def fetch_pages() -> None:
    src = json.load(io.open(os.path.join(ROOT, "tools", "sources.json"), encoding="utf-8"))
    pages_dir = os.path.join(CACHE, "pages")
    os.makedirs(pages_dir, exist_ok=True)
    index_path = os.path.join(pages_dir, "index.json")
    index = json.load(io.open(index_path, encoding="utf-8")) if os.path.exists(index_path) else {}
    for sid, urls in (src.get("fetch_pages") or {}).items():
        for url in urls:
            if url in index and os.path.exists(os.path.join(pages_dir, index[url]["file"])):
                continue
            name = sid + "__" + re.sub(r"[^a-zA-Z0-9]+", "-", urllib.parse.urlparse(url).path).strip("-")[:90] + ".txt"
            try:
                raw = _get(url).decode("utf-8", errors="replace")
            except Exception as e:  # noqa: BLE001
                print("FAIL", url, e)
                continue
            txt = _html_to_text(raw)
            io.open(os.path.join(pages_dir, name), "w", encoding="utf-8").write(txt)
            index[url] = {"file": name, "chars": len(txt), "source": sid}
            print("ok", name, len(txt))
            time.sleep(0.8)
    json.dump(index, io.open(index_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("saved", index_path, len(index))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--wiki", action="store_true")
    ap.add_argument("--pages", action="store_true")
    ap.add_argument("--all", action="store_true")
    a = ap.parse_args()
    os.makedirs(CACHE, exist_ok=True)
    if a.all or a.wiki:
        fetch_wiki()
    if a.all or a.pages:
        fetch_pages()
    if not (a.all or a.wiki or a.pages):
        ap.print_help()
        sys.exit(1)
