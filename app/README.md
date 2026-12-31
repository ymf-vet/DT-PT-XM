# 喻式法 · 吃 药 训（Flutter 客户端）

猫犬养宠本地程序：**吃**（DT 饲疗）/ **药**（PT 药疗）/ **训**（XM 相牧）。
本目录是 Flutter 工程；设计、参数包、建表 SQL 在仓库根目录与 `../docs/`、`../params/`、`../schema/`。

## 跑起来

```bash
# 仓库根目录下
export PATH="$PWD/../_toolchain/flutter/bin:$PATH"   # 如果使用本地自带工具链
cd app
flutter pub get
flutter run -d chrome          # Web
flutter test                   # 212 项
flutter build web              # 产物在 build/web
flutter build apk --release    # Android APK → build/app/outputs/flutter-apk
```

## 构建期注入（`--dart-define`）

| 变量 | 作用 | 不配时 |
|---|---|---|
| `YUSHI_STORE_BASE` | 远端账本地址（REST，见 `../docs/03_远端存储接口.md`） | 端上 SQLite（Web 为浏览器 localStorage） |
| `YUSHI_STORE_TOKEN` | 远端 Bearer token（可空） | 不带 Authorization |
| `YUSHI_UPDATE_MANIFEST` | 参数包 manifest 地址（A 通道） | 「检查更新」只提示、不联网 |
| `YUSHI_UPDATE_PUBKEY` | Ed25519 公钥（base64） | 同上 |
| `YUSHI_SHOW_TIMING` | `true` 时页脚显示「Dart 入口 → 首屏可交互」耗时 | 不显示（正式构建默认关） |
| `YUSHI_APP_RELEASE_URL` | 新版本检测地址（GitHub Releases API 或静态 JSON） | GitHub 仓库最新 Release |
| `YUSHI_AUTO_VERSION_CHECK` | `false` 关闭启动时的自动版本检测 | 开启，24 小时一次 |

```bash
flutter build web --dart-define=YUSHI_STORE_BASE=http://127.0.0.1:8933

# 正式构建（更新服务托管在仓库 update/ 目录，地址用 GitHub raw）
flutter build apk --release \
  --dart-define=YUSHI_UPDATE_MANIFEST=https://raw.githubusercontent.com/ymf-vet/DT-PT-XM/main/update/manifest.json \
  --dart-define=YUSHI_UPDATE_PUBKEY=puRpFACpDAqnjt1oZTsW/L51DTQvubMEjNyi1B9wSBg=

# 自托管 / 本地测试构建
flutter build web \
  --dart-define=YUSHI_UPDATE_MANIFEST=http://<intranet-host>/update/manifest.json \
  --dart-define=YUSHI_UPDATE_PUBKEY=<base64-public-key>

# 打包 / 签名 / 远端校验（发布到仓库 update/ 时用 --out ../update/... 与 raw url）
dart run tool/build_param_pack.dart --out ../update/params-pack.json --version params-1.0.0
dart run tool/sign_manifest.dart --key ../dist/deploy/keys/yushi-update.key --pkg ../update/params-pack.json \
  --version params-1.0.0 --url https://raw.githubusercontent.com/ymf-vet/DT-PT-XM/main/update/params-pack.json \
  --min-app 1.0.0 --out ../update/manifest.json
dart run tool/verify_manifest.dart --manifest ../update/manifest.json --pubkey ../dist/deploy/keys/yushi-update.key.pub
```

## 目录

```
lib/core/      三册内核（dt/pt/xm）+ 模型 + 哈希 + 剂量守门 + 复查节点 + 参数包格式（纯函数）
lib/data/      LedgerStore 接口：SQLite / HTTP / localStorage 三实现 + 控制器
lib/ui/        一屏卡、自检页、历史账本、宠物档案、复查提醒、解释器、养宠知识库、玩中学
lib/update/    参数包热更新（七步：manifest/验签/原子切换/回滚）+ 落盘加载
assets/params/ 内置参数包（与 ../params 同步）
assets/kb/     养宠知识库 kb.json（与 ../params/kb.json 同步，583 条 / kb-1.1.0 / 12 类（品种 104 / 生命周期 22）；权威兽医手册 + FCI/CFA 品种标准 + 论文，无维基来源）
test/          212 项单测 + widget 测试 + 参考后端端到端 + 性能基准 + 知识库 + 自动版本检测 + 考试预览
tool/          打参数包（含 kb）/ 签 manifest / 验 manifest
```

## 本地参考后端（验证远端账本契约）

```bash
python ../tools/ref_backend/server.py --port 8933 --db /tmp/yushi_ref.db
# 另开终端
flutter test test/ref_backend_e2e_test.dart
```

## 四条底线（别动）

- 药疗公众端**永久不出剂量**（`core/dose_guard.dart` 兜底 + `#check` 的 `B3-D` 自检）。
- 卡只增不改（同 `card_id` 冲突即拒）；宠物档案 `rev` 只增。
- 断网可用：除「检查更新」外全部功能不依赖网络。
- 不替代执业兽医；卡面永久带免责声明。
