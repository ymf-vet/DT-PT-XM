# -*- coding: utf-8 -*-
"""把《全国执业兽医资格考试大纲（兽医全科类）（2025版）》PDF 解析为结构化 JSON。

来源：中国兽医协会 2025-01-04 发布
  https://m.cvma.org.cn/6850/202501/67174.html
  https://web.cvma.org.cn/html/shouyi/upload/shouyi/file/20250104/1735954783210136.pdf

用法：
    # 先自行从中国兽医协会官网下载 PDF 到 docs/exam/syllabus_2025.pdf（该 PDF 不随仓库分发）：
    #   https://web.cvma.org.cn/html/shouyi/upload/shouyi/file/20250104/1735954783210136.pdf
    python tools/build_exam_syllabus.py            # 需 pdftotext
    输出：app/assets/exam/syllabus.json

说明：PDF 是带版面列的三栏表格（单元 / 细目 / 要点），用 pdftotext -layout 保留列位，
再按每页的实际列起点切分。每页的列起点不同（页面缩进不同），所以逐页统计：
  - 要点列：该页所有「（n）」的起始位置，取最小的一簇
  - 细目列：该页所有「N.」的起始位置，取最小的一簇
"""
import io
import json
import os
import re
import subprocess
import sys
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PDF = os.path.join(ROOT, "docs", "exam", "syllabus_2025.pdf")
OUT = os.path.join(ROOT, "app", "assets", "exam", "syllabus.json")
PDF_URL = "https://web.cvma.org.cn/html/shouyi/upload/shouyi/file/20250104/1735954783210136.pdf"

# 课程名里含顿号（如「动物解剖学、组织学与胚胎学考试大纲」），字符集必须带「、」
COURSE_HEADER = re.compile(r"^\s*([\u4e00-\u9fa5、A-Za-z（）()]+考试大纲)\s*$")
# 大纲共 24 门课程：基础 6 + 预防 4 + 临床 5 + 综合应用 9（猪/禽/牛羊/犬猫/马/毛皮动物/蜂/蚕/鹿）
SUBJECT_SEQ = ["基础科目"] * 6 + ["预防科目"] * 4 + ["临床科目"] * 5 + ["综合应用科目"] * 9
SUBJECT_ORDER = ["基础科目", "预防科目", "临床科目", "综合应用科目"]


def page_columns(pg):
    """返回该页的 (细目列起点, 要点列起点)。要点列起点缺省为 None（该页非表格页）。"""
    ls = [l for l in pg.splitlines() if l.strip()]
    pt_pos = []
    for l in ls:
        for m in [re.search(r"[（(]\s*\d+\s*[)）]", l)]:
            if m and m.start() > 8:
                pt_pos.append(m.start())
    pt = None
    if pt_pos:
        mn = min(pt_pos)
        cluster = [p for p in pt_pos if p <= mn + 2]
        pt = Counter(cluster).most_common(1)[0][0]
    xm_pos = []
    for l in ls:
        m = re.search(r"(?:^|\s)(\d+\s*[.、])", l)
        if m and m.start(1) < 30:
            xm_pos.append(m.start(1))
    xm = 11
    if xm_pos:
        mn = min(xm_pos)
        cluster = [p for p in xm_pos if p <= mn + 2]
        xm = Counter(cluster).most_common(1)[0][0]
    return xm, pt


def is_page_header(s):
    return re.sub(r"\s+", "", s) in ("单元细目要点", "单元细目", "细目要点")


def parse_course(pgs):
    units = []
    cur_unit = None
    cur_item = None
    for pg in pgs:
        xm, pt = page_columns(pg)
        if pt is None:
            continue
        for l in pg.splitlines():
            s = l.strip()
            if not s:
                continue
            if re.match(r"^\s*\d+\s*$", l):
                continue
            if is_page_header(s):
                continue
            if re.fullmatch(r"(基础|预防|临床|综合应用)科目", s):
                continue
            if COURSE_HEADER.match(l):
                continue
            a = l[:xm].strip()
            b = l[xm:pt].strip()
            c = l[pt:].strip()
            if not a and not b:
                # 要点续行
                if c and cur_item is not None:
                    if cur_item["points"] and not re.match(r"^[（(]\s*\d+", c):
                        cur_item["points"][-1] += c
                    else:
                        cur_item["points"].append(c)
                continue
            if a:
                if re.match(r"^[一二三四五六七八九十]+、", a) or cur_unit is None:
                    cur_unit = {"name": a, "items": []}
                    units.append(cur_unit)
                    cur_item = None
                elif not re.match(r"^\d", a):
                    # 单元名换行续接
                    cur_unit["name"] += a
            if b:
                if cur_unit is None:
                    cur_unit = {"name": "", "items": []}
                    units.append(cur_unit)
                if re.match(r"^\d+[.、]", b) or cur_item is None:
                    cur_item = {"name": b, "points": []}
                    cur_unit["items"].append(cur_item)
                else:
                    cur_item["name"] += b
            if c:
                if cur_item is None:
                    if cur_unit is None:
                        cur_unit = {"name": "", "items": []}
                        units.append(cur_unit)
                    cur_item = {"name": "", "points": []}
                    cur_unit["items"].append(cur_item)
                cur_item["points"].append(c)
    return units


def main():
    if not os.path.exists(PDF):
        sys.exit(f"找不到大纲 PDF：{PDF}（可用 curl 下载，见文件头注释）")
    raw = subprocess.run(["pdftotext", "-layout", PDF, "-"], capture_output=True).stdout.decode("utf-8", errors="replace")
    pages = raw.split("\f")

    headers = []
    for pi, pg in enumerate(pages):
        if pi < 2:
            continue  # 第 1 页封面、第 2 页目录
        for l in pg.splitlines():
            if COURSE_HEADER.match(l):
                name = l.strip().replace("考试大纲", "")
                if name == "全国执业兽医资格考试":  # 封面标题，不是课程
                    continue
                headers.append((pi, name))

    # 去重保护：同名课程只保留首次出现
    seen = set()
    dedup = []
    for pi, name in headers:
        if name in seen:
            continue
        seen.add(name)
        dedup.append((pi, name))
    headers = dedup
    courses = []
    for k, (pi, name) in enumerate(headers):
        end = headers[k + 1][0] if k + 1 < len(headers) else len(pages)
        courses.append({"course": name, "units": parse_course(pages[pi:end])})
    for k, c in enumerate(courses):
        c["subject"] = SUBJECT_SEQ[k] if k < len(SUBJECT_SEQ) else "综合应用科目"

    out = {
        "source": "全国执业兽医资格考试大纲（兽医全科类）（2025版）",
        "publisher": "中国兽医协会",
        "url": "https://m.cvma.org.cn/6850/202501/67174.html",
        "pdf": "https://web.cvma.org.cn/html/shouyi/upload/shouyi/file/20250104/1735954783210136.pdf",
        "fetched": "2026-12-21",
        "subjects": [
            {"name": s, "courses": [c["course"] for c in courses if c["subject"] == s]}
            for s in SUBJECT_ORDER
        ],
        "courses": courses,
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    io.open(OUT, "w", encoding="utf-8").write(json.dumps(out, ensure_ascii=False, indent=1))
    nu = sum(len(c["units"]) for c in courses)
    ni = sum(len(u["items"]) for c in courses for u in c["units"])
    np_ = sum(len(i["points"]) for c in courses for u in c["units"] for i in u["items"])
    print(f"写入：{OUT}")
    print(f"课程 {len(courses)} · 单元 {nu} · 细目 {ni} · 要点 {np_}")


if __name__ == "__main__":
    if not os.path.exists(PDF):
        print(f"找不到 PDF：{PDF}\n请先从中国兽医协会官网下载（该 PDF 不随仓库分发）：\n  {PDF_URL}")
        sys.exit(2)
    main()
