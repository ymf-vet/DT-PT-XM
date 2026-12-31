# DT-PT-XM · 喻式法

**Related projects**: [QiyangAuto](https://github.com/ymf-vet/QiyangAuto) (animal microclimate engine) · [Xu-Qiyang-Guangxiang](https://github.com/ymf-vet/Xu-Qiyang-Guangxiang) (plant decision engine)

面向猫犬的公众养宠程序（吃 / 药 / 训）。理论来源：喻马分三张物种通用单——DT 饲疗（U-DTC）、PT 药疗（UPS）、XM 相牧（UXMC）。

> 当前版本 **v1.0.1**（2027-01-01）· 212 项测试全过 · Android release 签名 APK 已发布 · Web 版已在浏览器实测（含一键更新）
> 参数包 **`params-1.2.0`**（`kb-1.1.0` / **583 条 / 12 类，仅犬猫**；已移除家畜科普、知识库来源升级为权威兽医手册/FCI·CFA 品种标准与同行评审论文，已推送）
> **下载**：[v1.0.1 Release · APK](https://github.com/ymf-vet/DT-PT-XM/releases/tag/v1.0.1)（sha256 `26881409bc40a7e1391561b79be4dc8f2339675fdd728964459e21a410c5704f`）
> English: [README_EN.md](README_EN.md) · 使用手册：[中文](USAGE.md) / [English](USAGE_EN.md) · 更新记录见 [`CHANGELOG.md`](CHANGELOG.md) · 许可见 [`LICENSE`](LICENSE) / [`NOTICE.md`](NOTICE.md)

## 与喻马分的关系

「喻马分」（Yu Ma Fen，YMF）是一套面向马属与物种通用的饲疗 / 药疗 / 相牧理论体系，提供三张物种通用单：**U-DTC（饲疗）**、**UPS（药疗）**、**UXMC（相牧）**。本仓库的「喻式法」是这套理论**面向公众养宠场景（猫 / 犬）的落地实现**：

- **理论来源**：三册内核（DT 饲疗 / PT 药疗 / XM 相牧）与三册参数包由喻马分三张通用单演绎而来；公众端按剂量红线只给禁忌与方向，不提供具体用药剂量。
- **品牌与标识**：应用名「喻式法」及「人＋马」水墨方章图标源自喻马分（YMF），图标经喻马分项目授权使用，权利归喻马分项目所有（见 [`NOTICE.md`](NOTICE.md)）。
- **边界**：本项目是独立的科普参考应用，不替代执业兽医处方或诊断；考试预览与知识库内容各有独立来源与许可，不代表喻马分官方立场。

## 快速开始

**直接用（Android）**：到 [v1.0.1 Release](https://github.com/ymf-vet/DT-PT-XM/releases/tag/v1.0.1) 下载 `yushi-1.0.1-release.apk` 侧载安装
（允许「安装未知来源应用」；自 v1.0.1 起使用独立的 Android release 证书签名，无法直接覆盖 v1.0.0 的 debug 签名，升级前请先按 [使用手册](USAGE.md) 导出账本 JSON 备份再卸载旧版）。

**用浏览器**：`cd app && flutter pub get && flutter run -d chrome`，或 `flutter build web` 后托管 `build/web`。

**从源码跑**（需要 Flutter 3.50 / Dart 3.5+）：

```bash
cd app
flutter pub get
flutter test          # 212 项
dart test/run_golden.dart   # 35 项纯 Dart 内核校验
flutter build apk --release # Android（需 Android SDK / NDK）
flutter build web           # Web → build/web
```

> 仓库不含 `_toolchain/`（本机 Flutter / Android SDK / JDK 工具链）；如果目录里存在它，
> 把 `../_toolchain/flutter/bin` 加进 `PATH` 即可。

## 仓库结构

```
00_设计总纲.md   设计总纲（v0.4 + 增补）
USAGE.md        使用手册（中文）；USAGE_EN.md 为其英文版
docs/            01 架构 · 02 更新模块 · 03 远端存储接口 · 04 系统测试与验收报告
params/          三册参数包 + 知识库（dt/pt/xm/kb.json，打包进 app/assets）
schema/          SQLite / MySQL / PG 三套建表 SQL
tools/           知识库数据管线 · 参考远端后端 · 图标生成
app/             Flutter 工程（lib / test / assets / android / ios / web / tool）
update/          参数包热更托管目录（manifest.json + params-pack.json，App 从 GitHub raw 拉取）
dist/deploy/     自托管更新服务模板（占位地址，不含真实主机与凭据）
```

## 交付物

| 交付物 | 路径 | 状态 |
|---|---|---|
| 设计总纲（**v0.4** + 12-19 增补） | `00_设计总纲.md` | 已定稿（含 §7.5 知识库、§12 实测） |
| 总体架构 | `docs/01_架构.md` | 已写（v0.4 同步） |
| 更新模块说明 | `docs/02_更新模块.md` | 已写（含 A 通道闭环） |
| 数据层接口与远端存储（SQLite → MySQL/MariaDB/PG） | `docs/03_远端存储接口.md` | 已写 |
| 跨端工程（Flutter / Dart，**移动端为主 + Web**） | `app/` | 可编译、测试全过 |
| 三册参数包（版本化 JSON） | `params/`（打包进 `app/assets/params/`） | 已就绪 |
| 三套建表 SQL | `schema/{sqlite,mysql,pg}/schema.sql` | 已就绪 |
| 参考远端后端（REST + SQLite，Python 标准库） | `tools/ref_backend/server.py` | 可跑，端到端测试 6 项 |
| 应用图标生成脚本 | `tools/make_ymf_icons.py` | 喻马分「人＋马」水墨方章；源图 `app/assets/brand/ymf_logo.png`，Web/Android/iOS 全套已生成 |
| 养宠知识库（583 条 / 12 类，仅犬猫） | `app/assets/kb/kb.json`（同步 `params/kb.json`） | MSD 兽医手册等权威来源 + FCI/CFA 品种标准 + 同行评审论文（DOI）+ 喻式法原文 + 通用兽医常识；**无维基来源** |
| 知识库数据管线 | `tools/sources.json` · `tools/fetch_kb_sources.py` · `tools/build_kb.py` · `tools/kb/` | 源清单 → 抓取缓存 → 合并校验（剂量守门）→ 双写 kb.json；`tools/kb/build_breeds_life.py` 生成品种/生命周期条目 |
| 解释器（114 场景） | `app/lib/ui/geo_explain.dart` + 六个 part 场景文件 | 点·线·面·曲线·箭头图示，八类筛选 |
| 玩中学（游戏互动） | `app/lib/game/game_data.dart` · `app/lib/ui/games.dart` | 快问快答 / 阈值判断 / 滑块匹配 / 步骤排序，323 题带计分解析 |
| 执业兽医考试预览（真题 + 大纲） | `app/lib/game/exam_*.dart` · `app/lib/ui/exam_preview.dart` · `tools/build_exam_questions.py` · `tools/build_exam_syllabus.py` | 历年真题 337 题（2021/2023/2024，基础/预防/临床）+ 2025 版考试大纲 24 门课程 4313 条考点；连线配对 / 真题消消乐 / 太极八卦阵 / 答题贪吃蛇 + 大纲浏览页 |

## 平台（v0.4）

**以移动端为主**：Android / iOS / 鸿蒙 NEXT；**电脑端用 Web 代替**（`flutter build web`），不再出 Windows / macOS / Linux 原生包（面向公众的轻量应用，桌面原生必要性不足）。

## 数据层（v0.4：接口化，可换库）

业务只依赖接口 `LedgerStore`（`app/lib/data/ledger_store.dart`），两个实现可互换：

| 实现 | 何时用 |
|---|---|
| `SqliteLedgerStore`（默认） | 单用户本地、离线优先，端上 SQLite（sqflite），零运维 |
| `HttpLedgerStore`（可选） | 高并发 / 多端同步 / 多机构时，REST → 后端可接 **PostgreSQL / MySQL / MariaDB** |

```dart
// 默认 SQLite
final store = await createLedgerStore(sqlitePath: 'yushi_ledger.db');
// 切远端（业务零改动）
final store = await createLedgerStore(baseUrl: 'https://api.example.com', token: '...');
// 或构建期：flutter build apk --dart-define=YUSHI_STORE_BASE=https://api.example.com
```

REST 契约与三套 SQL 见 `docs/03_远端存储接口.md`、`schema/`。

## 一键验证

```bash
cd app
flutter pub get
flutter test          # 当前 212 项全过（分类明细以 flutter test 输出为准）
flutter run -d chrome # Web 运行
flutter build web     # Web 构建 → build/web
```

纯 Dart（不依赖 flutter 命令）即可校验内核：

```bash
cd app
dart test/run_golden.dart   # 35 项，需先 flutter pub get 生成 package_config
```

## 已实现

- **语言/框架**：Dart 3 + Flutter 3.50（一套代码 → Android / iOS / 鸿蒙 NEXT / Web）
- **三册内核**（`app/lib/core/`，纯函数无 IO）：饲疗 `dt.dart`、药疗 `pt.dart`、相牧 `xm.dart`
- **三册参数包 0.4.0 与内核扩充**（`params/*.json` 同步 `app/assets/params/`；`dist/params-pack.json` 包版本 `params-0.4.0`）：
  - **饲疗 DT**：年龄阶段系数（幼年 DMI×1.3–2.0/CP×1.2–1.4、老年 ×0.8–0.9 且 I_CH +0.2~+0.4，F.6.1）、体况/BCS（F.6.2/H18）、季节修正（春夏秋冬 δ 与日粮量，F.6.3）、五味目标向量（G6/G7/G8/G10/G10b/G11，甘 ±0.06/其余 ±0.04，F.5.5）、犬小/中/大型与猫食材库（D.1.2.1/D.1.3.1）、猫 CKD 分期参数（磷/蛋白/饮水）、饮水与能量（70×W^0.75）、禁忌食物表、换粮参考日程、妊娠/泌乳修正、监测节律；表单新增季节/妊娠/泌乳/皮肤/关节/泌尿/应激关切。
  - **药疗 PT**：禁忌表 17 → 73 条（B.7.3 总表 + 知识库毒物，带无剂量 `public` 文案与 `first_aid`）、新增 `pregnant` 条件（四环素/氟喹诺酮/地塞米松/米索前列醇等）、年龄阶段（<4 月/4–8 月/成年/>9 岁）、肝肾状态提示、误食/他人在喂急救步骤、F 标志位释义；内核按严重度取最高命中（X>W>Q），B3 守门全卡无剂量；表单月龄扩为四档并加肝病开关。
  - **相牧 XM**：新增准入闸 G03 泌乳 / G11 新到家·野生 / G14 药物影响期；老龄（≥108 月）L_att ×0.8（F.7.1）；季节负荷倍率（春 1.0/夏 0.8/秋 1.1/冬 0.8，F.7.3）；用途权重（F.7.4）；行为方案（咬手/乱叫/扑人/分离焦虑/如厕，步骤 + 禁止项）；学习敏感期（犬 3–14 周、猫 2–7 周）；负荷规则（周递增 ≤10%/康复幼龄 ≤5%、减载周、有效试次 10–60、正强化 1–4 次/分、标记延迟 ≤0.5 s、训练用食物 ≤10–15%、厌恶刺激默认 0、复评 1/7/30/90 日、T_macro=6×T_micro）；中止闸 W01–W09 常驻提醒；表单新增用途/季节/妊娠/泌乳/新到家/用药开关。
- **数据层**（`app/lib/data/`）：`LedgerStore` 接口 + `SqliteLedgerStore` + `HttpLedgerStore` + `createLedgerStore` 工厂；五表只增，导出/导入 `yushi-ledger` JSON
- **更新模块**（`app/lib/update/update.dart`）：A 参数包七步（manifest → sha256 → 验签 → 原子切换 → 回滚）；B 通道各平台分发（Web 本体刷新即新，参数包仍走 A 通道热更）。**新版本自动检测**（`app/lib/update/app_version*`）：启动时静默查 GitHub Releases（或构建期 `YUSHI_APP_RELEASE_URL`），24 小时节流，发现新版本在首页显示提示条；只提示不自动下载/安装，失败静默，`YUSHI_AUTO_VERSION_CHECK=false` 可关闭
- **界面**（`app/lib/`）：三入口表单（3–5 题）→ 一屏卡五段 → 四色处置（红/黄/绿/灰）+ 置信显示规则 + `#check` 自检页
- **账本已接 UI**（`app/lib/data/ledger_controller.dart` + `ui/history.dart`）：生成卡自动落库；历史账本页可列表/按宠物筛选/还原卡面/记反馈/导出导入 JSON；**Web 无远端时自动用浏览器 localStorage 本地账本**（`local_storage_ledger_store.dart` + `kv_store.dart` + `web_kv*.dart`，不上传）
- **更新模块生产实现**（`app/lib/update/prod.dart` + `prod_web.dart` + `app/tool/sign_manifest.dart` + `verify_manifest.dart`）：IO 端 DirectoryParamStore / Web 端 localStorage 两套 ParamStore，共用 HttpFetcher + Ed25519Verifier；离线签 manifest 与远端验 manifest 工具；**首页「检查更新」按钮已接**（未配置时明确提示不擅自联网）
- **远端存储运行期切换（可选，卸载重装不丢数据）**（`app/lib/data/remote_config*.dart` + `ledger_controller.dart::setRemoteConfig` + `ui/history.dart`）：历史账本页右上角云图标 →「数据存到服务器」填后端 REST 地址（MariaDB / PostgreSQL 均可，参考实现 `tools/ref_backend/server.py`）与可选 token，切到 `HttpLedgerStore`；留空保存 = 改回本机 SQLite / localStorage。切远端前先 `GET /pets` 探活，连不上则保持原存储并提示；切换成功后首页宠物缓存同步刷新；地址输入自动补 `http://`、纠正全角标点（`RemoteStoreConfig.normalizeBaseUrl`）。测试：`ref_backend_e2e_test.dart` 的 `setRemoteConfig` 三场景 + `remote_config_test.dart` 4 项。
- **宠物档案**（`app/lib/data/pet_controller.dart` + `ui/pets.dart`）：`pet` 表早已就绪但之前无 UI；现在可建档案（名字/品种/体重/月龄/绝育/既往病/当前粮），同一 id 再存走新 rev（只增不改，旧版保留）；「当前宠物」带入吃/药/训表单（物种/体重/月龄/绝育/当前粮），落卡写 `pet_id`，历史账本列表显示宠物名。**顺带修**：体重滑块步长改 0.1 kg，避免带入的 4.2 kg 被吸附成 4.6；XM 表单补上「今天能练多久」（`sessionMinutesInput`，V07 截断路径，回放同步该字段）。
- **A 通道热更新闭环**（`lib/core/param_pack.dart` + `lib/update/params_loader*.dart` + `tool/build_param_pack.dart`）：统一参数包 schema 2（format=yushi-params，含 dt/pt/xm/**kb** 四册；schema 1 旧三册包仍可读）；`ParamsBundle.load()` 启动先读 active 包（IO 为 `<应用文档目录>/yushi_params/active.json`，Web 为 localStorage `yushi_params/*`），读不到回退内置 assets；KB 与三册同源，`_reloadParams()` 更新/回滚时一起换；`_checkUpdate` 传真实 storeDir，更新成功后 `recordParamVersion` 记入 `param_meta` 并立刻重载生效，弹窗可「回滚到上一版」；首页显示 `参数包 params-1.2.0（热更/内置）` 与 `kb-1.1.0 · 583 条`。测试 `params_hot_test.dart` 8 项。
- **自托管更新服务（A 通道，可选）**：`dist/deploy/yushi-update.service` 用 `python3 -m http.server` 托管 Web 构建与 `/update/{manifest.json,params-pack.json}`；`dist/deploy/make_test_packs.py` 生成带可见 KB 标记的测试包；构建时注入 manifest 地址与公钥。实测：0.4.0 → 0.4.1 → 0.4.2 → 回滚 0.4.1，KB 版本与内容同步变化；详见 `docs/02_更新模块.md` §7。**模板里的主机、用户名、口令全是占位值，真实地址与凭据只通过环境变量 / 构建期注入，不入库。**
- **打包收尾**：应用名统一「喻式法」（Android label / iOS CFBundleDisplayName / Web manifest / apple title），pubspec `1.0.0+8`，`kAppVersion=1.0.0`。
- **复查提醒 + 上次同药**（`app/lib/core/recheck.dart` + `ui/recheck.dart`）：复查节点全部按原文口径推：XM 13-相牧 T_micro（犬 21 日/猫 14 日）、DT 12-饲疗 E.1.4 有效期 30 d、PT 08-药疗 A.5.1 首节点 0.5×τ治=1.5 日；红/灰卡不设提醒；首页提醒条（有到期卡才出现）+ 复查页 + 卡面底部「建议复查：日期」；参数包加 `recheck` 块（dt-0.4.0 / pt-0.4.0 / xm-0.4.0）。药表单输入/点选药名时按「当前宠物 + 药名归一」查历史卡，显示「上次同药结论」条（结论 + 看上次卡面 + 用上次条件重算，不串宠物）。
- **B3 剂量红线加固**（`app/lib/core/dose_guard.dart`）：全量探测发现 14/220 组合的 PT 卡面把参数包里的剂量文本（猫严格限制 0.05 mg/kg、细辛/甘草 mechanism）直接写上卡 → 参数包加 `public`（人话无剂量）并升 `pt-0.3.1`；内核 `publicDoseText` 三级兜底（public → 脱敏分句 → 固定兜底）；`#check` 新增 `B3-D` 全量矩阵自检；`dose_guard_test.dart` 5 项守门。
- **药名常见清单**（`main.dart::commonDrugNames`）：药表单加快捷芯片（参数包动态取：禁忌表短名 + 类别别名 + 猫严格限制表；不硬编码），点一下填入输入框。
- **养宠知识库**（`app/lib/ui/kb.dart` + `app/assets/kb/kb.json`，**583 条 / 12 类**，版本 `kb-1.1.0`）：品种 104、生命周期 22、毒物 80、传染病 28、寄生虫 29、急症 28、症状 52、疾病 87、营养 47、养护 37、行为 58、读卡 11（v1.0.0 曾有「家畜 12」，已移除）。**品种**覆盖 75 种犬 + 29 种猫（体型/寿命/易患倾向/护理要点）；**生命周期**从新生、断奶、社会化、幼年、绝育、成年、中年、老龄、临终到身后事，含疫苗/驱虫/口腔/体重管理。**默沙东来源如实标注**：人医版有官方中文（msdmanuals.cn），兽医版 MSD Veterinary Manual 无官方中文（用英文版摘要改写）。每条含摘要/常见表现/红线/可以做/不要做/来源/链接/依据/**许可（license）**。首页入口 + AppBar 图标；搜索 + 分类筛选 + 详情页；卡面底部按关键词自动挂「相关知识」直达条目。**来源构成**（按条目 `license` 字段，合计 583 条，**无维基来源**）：改写引用 **216 条**（FCI / CFA 官方品种标准 95、MSD Veterinary Manual 英文版摘要改写 108、ASPCA 6 / PetMD 3 / 美国肺脏协会 / VCA / Ohio State Indoor Pet Initiative / Cats Protection 专家访谈各 1，合计 13）；喻式法原文册（原文节号）**58 条**；常识 / 默沙东兽医手册英文版摘要改写 **288 条**；常识 **20 条**；CC BY 4.0（*Science Advances* 2021 论文，DOI `10.1126/sciadv.abd9135`）**1 条**。每条带 `evidence_level`，论文条目带 `doi`。**数据管线**：`tools/sources.json`（资料源清单与许可）→ `tools/kb/sources_map.json`（来源升级映射）→ `tools/upgrade_sources.py`（迁移）→ `tools/build_kb.py`（合并 `tools/kb/base_kb.json` + `tools/kb/additions/*.json`，去重、溯源与剂量守门）→ 双写 `params/kb.json` 与 `app/assets/kb/kb.json`。**注意：知识库是科普参考，不替代诊断；与三册内核的结论冲突时以内核卡面为准。** 知识库聚焦犬猫，不含家畜条目。
- **知识库 → 药疗表单联动**：毒物条目详情新增「症状自查 / 问药（跳药疗表单）」按钮，跳到药疗表单并带入该条名称（仍可改），卡面「相关知识」详情同样可用；`FormPage.initialDrug` 支持外部带入；`test/kb_link_ui_test.dart` 2 项验证按钮显示/回调与药名带入。
- **解释器**（`app/lib/ui/geo_explain.dart` + 六个 part 文件 `geo_scenes_extra*.dart` / `geo_scenes_life.dart`）：用**点·线·面·曲线·箭头**解释「为什么如此、怎么如此」——**114 个场景**，顶部按 `全部/吃/药/训/全/品/病/急` 八类筛选。核心 14 场景（三册原文）：对乙酰氨基酚 / 体重^0.75 / 热应激 28°C / 牛磺酸 200·400–600 / 换粮阶跃 vs 斜坡 / 洋葱大蒜 / 猫 CKD 60·80 / 大型犬 GDV / 五味 I_CH / 幼龄 8 月阈值 / 猫 NSAID / 课时长双约束 / 骨骼闭合 G01 / 恐惧脱敏。新增 100 场景：犬体型谱与异速曲线 / 猫干湿粮水账 / BCS 九分 / 半衰期衰减 / 首过效应 / 治疗窗 S 曲线 / 生长曲线 / PSI 倒 U；**全生命周期**（生命时间轴、新生期、断奶、社会化窗口、绝育时机、老龄起点、老龄衰退、生活质量 QOL、身后事）；**品种**（犬体型谱、猫品种被毛/体型/脸型）；**疾病**（猫传腹 FIP、犬细小、心丝虫、猫藓）；**急症**（中暑、低血糖、抽搐现场、呼吸困难、休克、过敏性休克、蛇咬伤、蜂蜇、电击、误食中毒急救）；**季节与体况**（四季修正、每日食量阶梯、体况修正）；**训练节律**（喂食间隔、中止闸 W01–W09、复评节律 1/7/30/90、季节负荷）；犬糖尿病、猫哮喘、犬胰腺炎。CustomPainter 画布 + 点/卡高亮；每卡含「为什么 + 怎么如此 + 来源」；首页入口 + 卡面「解释」按钮
- **执业兽医考试预览（真题 + 大纲驱动）**（`app/lib/ui/exam_preview.dart` + `app/lib/game/exam_data.dart` / `exam_logic.dart`）：内容来源改为**历年真题 + 官方考试大纲**，不再从科普知识库抽题（与「玩中学」区分开）。**真题题库** `tools/build_exam_questions.py` → `assets/exam/questions.json`：337 题（2021 年 174、2023 年 88、2024 年 75；基础 183 / 预防 44 / 临床 110），每题含年份、科目、对应课程、解析与来源，**整理自公开网络上的历年真题回忆版/整理版，非官方发布**。**考试大纲** `tools/build_exam_syllabus.py` 解析中国兽医协会《全国执业兽医资格考试大纲（兽医全科类）（2025 版）》PDF → `assets/exam/syllabus.json`：4 个科目 24 门课程、246 单元、1110 细目、4313 条要点。玩法：**连线配对**（真题考点↔正确答案）、**真题消消乐**（三连触发真题）、**太极八卦阵**（按科目选方位，答对点亮）、**答题贪吃蛇**（吃到节点须答对真题）、**大纲浏览页**（科目→课程→单元→细目→要点逐级展开）；顶部按科目筛选。`test/exam_preview_test.dart` 12 项。
- **玩中学**（`app/lib/game/game_data.dart` + `app/lib/ui/games.dart`）：把三册数学做成四类互动小游戏——**快问快答**（8 题四选一：RER 指数、猫饮水、BCS、绝对禁忌、半衰期、课时双约束、28°C、老龄用药）、**阈值判断**（6 题绿/黄/红三档）、**滑块匹配**（6 题：异速指数 0.75、停训 28°C、CKD 80 ml/kg、社会化 14 周、UGT 0.28、换粮 7 天）、**步骤排序**（4 题：误食急救、换粮、系统脱敏、猫减重）。带得分/连击/答错解析/原文依据/总成绩页；题库数值全来自三册原文，公众端不出剂量；`test/games_test.dart` 7 项。首页入口 + AppBar 手柄图标
- **golden T1–T8** 全绿（`app/test/golden_test.dart`）

## 边界（硬约束）

- 药疗公众端**永久不出剂量**（任何形式）；G1 法规禁用未被公众端存实体（如实标 `n/a`）
- 相牧准入闸/中止闸为硬约束（G01 幼龄、G04 短头、G06 心肺、G09 恐惧史禁洪水法、W04 热应激 T_a>28°C）
- 犬猫参数本地校准前为 C 级；体系无 A 级
- 不构成执业兽医处方；判断权在执业兽医

## 当前状态（2026-12-22）

- 版本：`1.0.1+9`（`kAppVersion=1.0.1`）；发布说明见 `CHANGELOG.md`。
- 测试：**212 项全过**（`flutter test`，含 8 项自动版本检测、12 项考试预览、6 项远端后端端到端、4 项地址归一化、升级重开数据保留）；golden 35 项全过（`dart test/run_golden.dart`）；`flutter analyze lib test tool` 无 error / warning（仅 Flutter 3.50 `material.dart` 弃用 info）。
- Android：**最终 APK 已构建并在 Android 16 / Android 15 真机实测**——安装、启动、首页知识库 `kb-1.0.0 · 595 条`（v1.0.0 当时含「家畜 12」分类，后续已移除）、SQLite 账本「已就绪」、新建宠物档案、杀进程重启后档案仍在；logcat 无异常。sha256 `4de6c1a0c70140730866941e8622c14a853353f34d0dd5aee56cfe2c8b0148a6`。
- Web 构建：`flutter build web` 成功（`app/build/web`）；无头 Chrome 实测首页渲染、宠物档案置顶、localStorage 本地账本；`?e2e=update` 钩子跑通一键更新全流程（`params-0.9.0` → `params-1.0.0`，二次运行幂等），详见 `docs/04_系统测试与验收报告.md`。
- 内核性能：三册中位 266–339 µs、PT 最坏路径 283 µs（阈值 5 ms）。
- 设计总纲 §12.3 七项验收已全部勾选并注明测试出处。

## 仍待（需要外部条件或拍板）

| # | 事项 | 状态 |
|---|---|---|
| 1 | 更新服务托管 | **已托管在仓库**：`update/manifest.json` + `update/params-pack.json`（`params-1.2.0`，含 `kb-1.1.0` / 583 条，Ed25519 签名；**已推送**），发布 APK 内置 `YUSHI_UPDATE_MANIFEST=https://raw.githubusercontent.com/ymf-vet/DT-PT-XM/main/update/manifest.json`。raw.githubusercontent.com 返回 `Access-Control-Allow-Origin: *`，Web 端也可直接跨域一键更新。**后续发参数包**：改 `params/` → `dart tool/build_param_pack.dart --out ../update/params-pack.json --version params-x.y.z` → `dart tool/sign_manifest.dart --key <私钥> --pkg ../update/params-pack.json --version params-x.y.z --url https://raw.githubusercontent.com/ymf-vet/DT-PT-XM/main/update/params-pack.json --min-app 1.0.0 --out ../update/manifest.json` → 提交并推送 `update/`，用户在 App 内点「一键更新」即可（约 1–2 分钟内生效） |
| 2 | Android / iOS / 鸿蒙安装包 | **Android release 签名已配好**：`app/android/app/build.gradle.kts` 读取本地 `app/android/key.properties`（gitignored）配置 release 签名；缺省时回退 debug 签名以便公开源码构建。本机已生成 RSA-4096 keystore（本地 `dist/deploy/keys/`，不入库）并产出 release 签名 APK（`1.0.1+9`，v2 签名，内置 `kb-1.1.0`；**已在 v1.0.1 Release 发布**）；已发布的 v1.0.0 包仍是 debug 签名，需注意签名证书不同，升级前须先导出账本 JSON 再卸载旧版（见 `USAGE.md`）。iOS IPA 需 macOS + Xcode；鸿蒙 HAP 需 OpenHarmony 工具链 |
| 3 | 首屏可交互计时 | **已实测**：Dart 入口到首屏约 469–508 ms（开关 `YUSHI_SHOW_TIMING`，默认关）；资源 TTFB ≈ 22 ms，JS 下载 ≈ 320 ms |
| 4 | 知识库热更 | **已完成**：`kb.json` 进入 schema 2 统一包，更新/回滚与三册同步；浏览器实测 KB 版本与首条摘要内容均随包变化 |

## 开源协议

- **代码**：Apache License 2.0，见 `LICENSE`（含专利授权；此前 MIT 版本仍按当时许可）。
- **养宠知识库数据**（`params/kb.json` / `app/assets/kb/kb.json`）：条目逐条标注 `source` / `url` / `ref` / `license` / `evidence_level`；数据整体按 CC BY-SA 4.0 分发，其中 CC BY 论文条目按单篇许可署名。第三方字体与资源许可见 `NOTICE.md`。
- **免责声明**：本项目为科普参考，不构成执业兽医处方或诊断；用药与治疗请咨询执业兽医。
