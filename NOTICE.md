# 许可与第三方声明

## 代码

本仓库源代码（`app/`、`tools/`、`schema/`、`docs/` 等）自 v1.0.0 起采用 **Apache License 2.0**，见 `LICENSE`；Copyright 2026 Mark (Mark-ymf)。此前以 MIT 许可发布的版本仍按当时许可使用。

## 养宠知识库（`params/kb.json` / `app/assets/kb/kb.json`）

知识库为科普参考，**不替代执业兽医诊断**；与三册内核结论冲突时以内核卡面为准。
每条条目内都带 `source` / `source_url` / `license` 字段，逐条注明来源与许可：

| 来源（`license` 字段） | 条目数 | 许可 / 使用方式 |
|---|---|---|
| 维基百科摘编（CC BY-SA 4.0） | 93 | **CC BY-SA 4.0**：摘要改写并保留署名与原条目链接 |
| 品种条目（维基摘编 / 常识） | 104 | **CC BY-SA 4.0 / 常识**：品种标准 + 维基摘编，保留署名与链接 |
| MSD Veterinary Manual、ASPCA Animal Poison Control | 29 | 改写引用，附原页面链接（英文兽医版无官方中文，按英文摘要改写） |
| 喻式法原文册（DT / PT / XM） | 58 | 本项目原文，标注原文节号 |
| 常识 / 默沙东兽医手册英文版摘要改写 | 288 | 通用兽医常识整理，标注来源 |
| 常识条目（含家畜科普 12 条） | 23 | 本项目整理 |

合计 **595 条 / 13 类**（`kb-1.0.0`）。知识库数据整体按 **CC BY-SA 4.0** 共享：再分发或改编时请保留署名、原链接与相同许可。

「执业兽医考试预览」题库（`app/assets/exam/questions.json` / `params/exam-questions.json`）已改为**历年真题整理版**（见下节），不再由知识库条目改写。
维基百科条目原文版权归维基百科贡献者所有（CC BY-SA 4.0，
https://creativecommons.org/licenses/by-sa/4.0/ ）。


## 执业兽医考试预览（真题与大纲）

- **历年真题**（`app/assets/exam/questions.json`）：整理自公开网络上的历年真题回忆版/整理版，
  含 2021 年（基础/预防/临床）、2023 年（基础/预防/临床）、2024 年（基础），
  共 337 题。来源页面包括人人文库、搜狐、兽易通（syt126）、微信公众号「动检之声」等公开整理稿。
  真题本身为全国执业兽医资格考试官方试题，**并非官方发布**，答案为整理者标注，可能存在错漏；
  本项目仅作学习复习引用，不主张对其享有著作权。如权利人认为使用不当，请联系删除。
- **考试大纲**（`app/assets/exam/syllabus.json`）：解析自中国兽医协会 2025-01-04 发布的
  《全国执业兽医资格考试大纲（兽医全科类）（2025 版）》PDF
  （https://m.cvma.org.cn/6850/202501/67174.html ），版权归中国兽医协会所有，仅作学习参考引用。
  原始 PDF **不随本仓库分发**（已从仓库移除并在 `.gitignore` 中排除）；如需重新生成
  `syllabus.json`，请自行从上述官网下载到 `docs/exam/syllabus_2025.pdf` 后运行
  `python tools/build_exam_syllabus.py`。

## 品牌标识

应用图标使用喻马分（YMF）「人＋马」水墨方章，源图 `app/assets/brand/ymf_logo.png`，
由 `tools/make_ymf_icons.py` 生成全平台尺寸。该标识权利归喻马分项目所有，本项目经授权使用。

## 内置字体

- **Noto Sans SC Regular**（`app/assets/fonts/NotoSansSC-Regular.ttf`）
  © Google，**SIL Open Font License 1.1**（https://openfontlicense.org ）。

## 其他资源

- `app/assets/model-viewer.min.js`：Google `<model-viewer>`，**Apache License 2.0**
  （https://github.com/google/model-viewer ）。

## 免责声明

本项目面向公众提供猫犬饲养、用药禁忌与行为训练的科普参考，
**不构成执业兽医处方或诊断意见**；任何用药与治疗决定请咨询执业兽医。
