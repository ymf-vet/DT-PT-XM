# 更新日志

## v1.0.0（2026-12-22）

首个正式版。以 v0.4.0 为基准统一版本号，并补齐「一键」体验与数据可靠性：

- **版本统一**：pubspec `1.0.0+8`、`kAppVersion=1.0.0`；dist 只保留 `yushi-1.0.0-release.apk`。
- **一键安装**：APK 侧载，系统内点开即可安装（手册里写明「允许安装未知来源应用」步骤）。
- **一键更新**：
  - 首页右上角「检查参数包更新」+ 手册页同名入口；A 通道参数包热更（`manifest.json` + `params-pack.json`，Ed25519 签名，正式包 **`params-1.1.0`**），manifest 地址与公钥构建时注入（`YUSHI_UPDATE_MANIFEST` / `YUSHI_UPDATE_PUBKEY`）。**参数包托管在仓库 `update/` 目录**，发布 APK 内置 `https://raw.githubusercontent.com/ymf-vet/DT-PT-XM/main/update/manifest.json`；后续参数包更新直接替换 `update/` 下两个文件并推送即可，App 内「一键更新」生效（本机自测仍可用 `http://127.0.0.1:8933/update/manifest.json` + `adb reverse tcp:8933 tcp:8933`）。
  - 实测：已是最新（params-1.0.0）→ 更新到 params-1.0.0 → 回滚提示；Android 真机与 Web 浏览器均验证（Web 端要求托管端允许 CORS 或同源部署，建议 HTTPS）。
  - 程序本体：启动静默检查 GitHub Releases（`ymf-vet/DT-PT-XM`），发现新版本首页提示条 → 查看 → 下载覆盖安装。
- **一键卸载**：新增「使用手册」页 →「一键卸载」→ Android 原生通道 `yushi/uninstall` 调 `ACTION_DELETE` 跳到系统卸载确认界面；Web/其他平台复制包名 `com.yushi.yushi` 并给出手动路径。
- **一键手册**：新增 `app/lib/ui/manual.dart` 使用手册页（首页入口卡片），含：一键更新 / 一键卸载、安装、更新、卸载、三步用法、常见问题、免责声明；另附仓库文档版中英文使用手册 `USAGE.md` / `USAGE_EN.md`。
- **首页**：「宠物档案」卡片移到「先选一件事」之前，当前宠物一目了然。
- **数据可靠性**：
  - 升级不丢数据：SQLite 数据文件在应用数据目录，APK 覆盖安装不触碰；`onUpgrade` 只增不删；新增「升级重开同一数据文件：宠物档案与卡片保留」测试；真机 `adb install -r` 验证宠物与热更参数包均保留。
  - 卸载重装不丢数据（可选）：历史账本页「数据存到服务器」运行期切换远端存储（MariaDB / PostgreSQL 后端，`HttpLedgerStore`），支持探活、失败保持本地、地址归一化（自动补 `http://`、全角标点纠正）、切换后刷新首页缓存；也可用「导出 / 导入 JSON」备份迁移。
- **修复**：
  - release `AndroidManifest.xml` 补 `INTERNET` 权限与 `usesCleartextTraffic=true`（局域网 HTTP 更新）。
  - 更新请求对「连接被复用/对端提前关闭」这类瞬时错误自动重试一次（超时不重试）。
  - 构建清理后增量 `flutter build apk` 不再生成 `dart_plugin_registrant.dart` 的问题：全量清理中间产物或先跑一次 `flutter assemble` 重建。
- **测试**：`flutter test` **212 项全过**（新增：升级重开数据保留 1、远端存储端到端 1、地址归一化 4、家畜 KB 1）；golden 35 项全过；`flutter analyze lib test tool` 无 error / warning；Android 16 / Android 15 真机与无头 Chrome 验收通过，详见 `docs/04_系统测试与验收报告.md`。
- **许可证**：代码由 MIT 改为 **Apache License 2.0**（含专利授权）；知识库数据仍按 CC BY-SA 4.0，字体/第三方资源声明见 `NOTICE.md`。此前以 MIT 发布的版本仍按当时许可使用。
- **家畜科普（新增）**：知识库新增「家畜」分类与 `livestock` 物种，12 条条目覆盖鸡/鸭/鹅/牛/羊/猪及反刍饲料红线、热应激、休药期与食品安全、蛋壳质量、日粮渐变、生物安全；**不出剂量、不替代执业兽医与休药期规定**。知识库 `kb-0.9.0`（583 条 / 12 类）→ `kb-1.0.0`（**595 条 / 13 类**），统一包 `params-1.0.0` → **`params-1.1.0`**（仓库 `update/` 已重签）。UI 对 `livestock` 显示「家畜」标签与绿色图标。
- **发布材料**：官方考试大纲 PDF 移出仓库（仅本地构建解析用，`.gitignore` 已排除），避免第三方版权风险；真题题库保留并保留 NOTICE 非官方声明。中英文 README 与使用手册补齐「与喻马分的关系」说明；测试设备与测试账号信息统一以 Android 版本 / 占位值表述，不点名具体机型。
- **文档定型**：使用说明统一命名 `USAGE.md` / `USAGE_EN.md`（不使用 "Manual"）；知识库来源构成按条目 `license` 字段校准为 197（CC BY-SA，含 104 品种）/ 29（改写引用）/ 58（原文节号）/ 288（常识·MSD 英文改写）/ 23（常识，含家畜 12）= **595 条**；解释器 part 场景文件数更正为 6 个。

## v1.0.0 发布上线（2026-12-22）

- **GitHub 发布**：仓库 [`ymf-vet/DT-PT-XM`](https://github.com/ymf-vet/DT-PT-XM) 已推送；Release **[v1.0.0](https://github.com/ymf-vet/DT-PT-XM/releases/tag/v1.0.0)** 已创建，附件 `yushi-1.0.0-release.apk`（61,092,784 字节，sha256 `4de6c1a0c70140730866941e8622c14a853353f34d0dd5aee56cfe2c8b0148a6`）。
  - 本机 `git push` 受代理 TLS 限制不通，改用 GitHub REST API（Git Data API 逐文件还原仓库 + 建 tag + 建 Release + 上传附件）；远端提交 `093daee5…` 与本地 `69b9502…` 文件树一致。
- **可发现性优化**：`ymf-vet` 下三个仓库（DT-PT-XM / Xu-Qiyang-Guangxiang / QiyangAuto）统一补齐全英文描述、各 12 个 topics、README 顶部 Related projects 互链；描述不写死会随版本变化的条目数。许可证 GitHub 均已正确识别（Apache-2.0 / AGPL-3.0 / AGPL-3.0）。
- **已知限制**：真机所在网络无法直连 `raw.githubusercontent.com`，一键更新在此时会给出明确失败提示并继续使用旧包；仓库文件已就位，换可访问 GitHub 的网络即可正常热更。

## v0.4.0（2026-12-21）

- **执业兽医考试预览改用「历年真题 + 考试大纲」**，不再从科普知识库抽题（避免与「玩中学」重复）：
  - 真题题库：`tools/build_exam_questions.py` → `assets/exam/questions.json`，**337 题**（2021 年 174、2023 年 88、2024 年 75；基础 183 / 预防 44 / 临床 110），含年份、科目、对应课程、解析与来源。整理自公开网络历年真题回忆版/整理版，**非官方发布**，保留出处与免责声明。
  - 考试大纲：`tools/build_exam_syllabus.py` 解析中国兽医协会《2025 版兽医全科类考试大纲》PDF → `assets/exam/syllabus.json`，**4 科目 24 门课程、246 单元、1110 细目、4313 条要点**。
  - 界面：新增按科目筛选、真题来源/年份展示，新增**大纲浏览页**（科目→课程→单元→细目→要点）。
  - 四种玩法全部改为真题驱动：连线配对（考点↔正确答案）、真题消消乐、太极八卦阵（按科目方位答真题点亮）、答题贪吃蛇（答对真题才继续）。
  - 测试：`test/exam_preview_test.dart` 8 → **12 项**（题库结构、科目覆盖、大纲解析、大纲无页眉残留、真题连线对、页面加载），总数 201 → **205**。
- 版本统一 `0.4.0+7`。

## v0.3.5（2026-12-21）

- **Android 原生自适应图标**：新增前景层（图案占画布 92%）+ 米色背景层与 `roundIcon`，解决启动器把普通位图再缩小一圈的问题。
- **执业兽医考试预览（非官方模拟）**：新增 `tools/build_exam_questions.py` 从知识库生成 64 题 / 40 连线对（覆盖 12 类，附来源，不出现剂量）；四种游戏化玩法：连线配对、知识消消乐、太极八卦阵、答题贪吃蛇；首页新增入口卡片；新增 8 项测试（总数 193 → 201）。
- 修复消消乐判定：未形成三连的格子不再被误消除。
- 版本统一 `0.3.5+6`。

## v0.3.4（2026-12-21）

- 应用图标改为喻马分水墨方章**铺满整个图标**（裁掉源图留白后缩放）。
- 首页顶栏移除与下方卡片重复的知识库 / 宠物档案 / 解释器 / 玩中学入口，只保留检查更新、复查提醒、历史账本、自检。
- 版本统一 `0.3.4+5`。

## v0.3.3（2026-12-21）· 首个公开版本

### 新增
- **新版本自动检测**（`app/lib/update/app_version*.dart`）：启动时静默查询 GitHub Releases
  （可用 `YUSHI_APP_RELEASE_URL` 改成静态 JSON，或用 `YUSHI_AUTO_VERSION_CHECK=false` 关闭）；
  默认 24 小时一次，结果缓存在应用文档目录 / 浏览器 localStorage；发现新版本只在首页显示提示条，
  点击跳发布页，**不自动下载、不自动安装**，网络失败静默降级。新增 8 项测试。
- **喻马分品牌图标**：应用图标换成「人＋马」水墨方章（源图 `app/assets/brand/ymf_logo.png`），
  由 `tools/make_ymf_icons.py` 生成 Android / iOS / Web 全平台尺寸。
- **英文 README**：`README_EN.md`，中文 README 顶部互链。

### 变更
- 版本统一 `0.3.3+4`（`pubspec.yaml` 与三处 `kAppVersion`）；测试数 185 → **193**。
- 新增 `url_launcher` 依赖，用于打开发布页。

## v0.3.2（2026-12-21，未公开的中间版本）

### 修复
- **Android 真机存储初始化失败**：`openSqliteDb` 在 Android 上误用桌面端 `sqflite_common_ffi`
  （依赖不存在的 `libsqlite3.so`），导致首页底部报「账本：存储不可用」。
  现按平台分支：Android / iOS 用原生 `sqflite`，桌面与测试用 `sqflite_common_ffi`。
  已在 Android 16 真机实测：建档案 → 杀进程重启 → 档案仍在。
- 版本常量 `kAppVersion` 与 `pubspec.yaml` 统一为 `0.3.2`。

### 发布内容
- 三册内核：饲疗 DT（`dt.dart`）/ 药疗 PT（`pt.dart`）/ 相牧 XM（`xm.dart`），纯函数无 IO。
- 参数包 schema 2：`params-0.11.0`（dt / pt / xm / kb 四册）+ 内置兜底。
- 养宠知识库 `kb-0.9.0`：583 条 / 12 类（品种 104、生命周期 22、毒物 80、传染病 28、
  寄生虫 29、急症 28、症状 52、疾病 87、营养 47、养护 37、行为 58、读卡 11）。
- 解释器 114 个场景（点·线·面·曲线·箭头，八类筛选）；玩中学四类互动小游戏 24 题。
- 账本：`LedgerStore` 接口 + SQLite（移动端/桌面）+ localStorage（Web）+ HTTP 远端三种实现；
  历史账本、宠物档案（只增 rev）、复查提醒、上次同药。
- A 通道热更新：manifest → sha256 → Ed25519 验签 → 原子切换 → 回滚；Web 与 IO 两套实现。
- 平台：Android（APK）、Web；iOS 工程已生成待签名构建；鸿蒙 NEXT 待接入。
- 测试：185 项（`flutter test`）+ 35 项 golden（`dart test/run_golden.dart`）；
  `flutter analyze lib test tool` 无 error / warning。

### 构建产物
- Android：`yushi-0.3.2-release.apk`（56.0 MB，包名 `com.yushi.yushi`，minSdk 24 / targetSdk 36，
  debug 证书签名，可直接侧载；正式上架需换 release 签名）。
- 知识库 / 参数包：`dist/params-pack.json` 与 `dist/manifest.json` 为本地打包产物，不入库。
