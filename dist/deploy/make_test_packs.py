"""生成内网热更实测用的两个测试包（不改正式 params/ 与 dist/params-pack.json）。

产物：dist/deploy/test/params-pack-{0.4.1,0.4.2}.json
每个包只改 version、kb.version，并给首条 KB 摘要加可见标记，便于浏览器里验证"新 KB 已生效"。
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "params-pack.json"
OUT = ROOT / "deploy" / "test"
OUT.mkdir(parents=True, exist_ok=True)

source = json.loads(BASE.read_text(encoding="utf-8"))
for ver, kbver, marker in [
    ("params-0.4.1", "kb-0.2.1", "[内网热更测试 v1] "),
    ("params-0.4.2", "kb-0.2.2", "[内网热更测试 v2] "),
]:
    pack = json.loads(json.dumps(source, ensure_ascii=False))
    pack["version"] = ver
    pack["kb"]["version"] = kbver
    entry = pack["kb"]["entries"][0]
    entry["summary"] = marker + entry["summary"]
    target = OUT / f"params-pack-{ver}.json"
    target.write_text(
        json.dumps(pack, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(f"{target.name}: {target.stat().st_size} bytes · {kbver} · {len(pack['kb']['entries'])} 条")
