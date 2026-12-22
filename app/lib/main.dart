import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'core/dt.dart';
import 'core/hash.dart';
import 'core/models.dart';
import 'core/param_pack.dart';
import 'core/recheck.dart';
import 'core/pt.dart';
import 'core/xm.dart';
import 'data/ledger_controller.dart';
import 'data/pet_controller.dart';
import 'update/params_loader.dart';
import 'update/update_check.dart';
import 'update/update.dart' show UpdateStatus;
import 'update/app_version.dart' show AppUpdateResult, AppUpdateStatus, kAutoVersionCheck;
import 'update/app_version_check.dart' show checkAppVersionAutomatically;
import 'update/release_env.dart' show isFlutterTest;
import 'update/e2e_hook.dart' show runWebE2eIfRequested;
import 'ui/app_update_banner.dart';
import 'ui/exam_preview.dart';
import 'ui/geo_explain.dart';
import 'ui/games.dart';
import 'ui/card.dart';
import 'ui/check.dart';
import 'ui/history.dart';
import 'ui/kb.dart';
import 'ui/pets.dart';
import 'ui/recheck.dart';
import 'ui/manual.dart';

/// 内网实测用：构建时 --dart-define=YUSHI_SHOW_TIMING=true 才显示首屏耗时。
const bool kShowTiming = bool.fromEnvironment('YUSHI_SHOW_TIMING', defaultValue: false);

/// Dart 代码开始执行的时间点（近似 JS 入口；不含 HTML/JS 下载时间）。
/// 用 late final + main() 里赋值，避免 Dart 顶层变量惰性初始化导致测出 0 ms。
late final DateTime kAppStart;

void main() {
  kAppStart = DateTime.now();
  WidgetsFlutterBinding.ensureInitialized();
  // Web 端快速验证钩子：URL 带 ?e2e=update 时在浏览器里跑一遍真实「一键更新」流程，
  // 结果写进 DOM，供无头浏览器读取（其它平台为空操作，不影响正常启动）。
  runWebE2eIfRequested();
  runApp(const YushiApp());
}

class ParamsBundle {
  final Map<String, dynamic> dt;
  final Map<String, dynamic> pt;
  final Map<String, dynamic> xm;
  /// 知识库原始 JSON（schema 2 包内自带；旧调用方可不传 → 回退 assets）
  final Map<String, dynamic> kb;
  final String sha256Hexes;
  /// true = 来自 A 通道热更落盘包；false = 安装包内置参数包
  final bool fromHotPack;
  /// 统一包版本（params-x.y.z）；内置包为 null（用 derivePackVersion 推）
  final String? packVersion;
  const ParamsBundle(this.dt, this.pt, this.xm, this.sha256Hexes,
      {this.kb = const <String, dynamic>{}, this.fromHotPack = false, this.packVersion});

  /// 当前生效的包版本：热更包用自己的 version，内置包从各册版本推最大（含 kb）。
  String get effectiveVersion => packVersion ?? derivePackVersion(dt, pt, xm, kb: kb.isEmpty ? null : kb);

  /// 当前生效的知识库：包内 kb 优先；空包回退 assets（兼容旧调用/旧 schema 1 包）。
  Future<KbData> kbData() async =>
      kb.isEmpty ? KbData.load() : KbData.fromJson(kb);

  /// 加载顺序：① A 通道热更落盘的 active 包（IO 端）→ ② 安装包内置 assets。
  /// dt/pt/xm/kb 来自同一包，避免"新参数 + 旧知识库"的错配。
  static Future<ParamsBundle> load() async {
    try {
      final root = await paramStoreRoot();
      final pack = await loadActiveParamPack(root: root);
      if (pack != null) {
        return ParamsBundle(pack.dt, pack.pt, pack.xm, sha256Hex(pack.encodePretty()),
            kb: pack.kb, fromHotPack: true, packVersion: pack.version);
      }
    } catch (_) {
      // 热更包读失败：静默回退内置包（不阻断启动）
    }
    final dts = await rootBundle.loadString('assets/params/dt.json');
    final pts = await rootBundle.loadString('assets/params/pt.json');
    final xms = await rootBundle.loadString('assets/params/xm.json');
    final kbs = await rootBundle.loadString('assets/kb/kb.json');
    return ParamsBundle(
      (jsonDecode(dts) as Map).cast<String, dynamic>(),
      (jsonDecode(pts) as Map).cast<String, dynamic>(),
      (jsonDecode(xms) as Map).cast<String, dynamic>(),
      sha256Hex('$dts|$pts|$xms|$kbs'),
      kb: (jsonDecode(kbs) as Map).cast<String, dynamic>(),
    );
  }
}

class YushiApp extends StatelessWidget {
  const YushiApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '喻式法 · 吃 药 训',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D6B)),
        useMaterial3: true,
        fontFamily: 'NotoSansSC',
        fontFamilyFallback: const ['NotoSansSC', 'Microsoft YaHei', 'PingFang SC', 'sans-serif'],
      ),
      // 宽屏（Web/平板）居中限宽，模拟手机版面；窄屏无影响
      builder: (context, child) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: child,
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  ParamsBundle? _params;
  KbData? _kb;
  int? _firstInteractiveMs;
  final _ledger = LedgerController();
  late final _pets = PetController(_ledger);
  int _recheckTick = 0;
  AppUpdateResult? _appUpdate;

  @override
  void initState() {
    super.initState();
    // 参数包与知识库同源加载：热更包里的 kb 与 dt/pt/xm 一起生效。
    ParamsBundle.load().then((p) {
      if (!mounted) return;
      if (kShowTiming) _firstInteractiveMs ??= DateTime.now().difference(kAppStart).inMilliseconds;
      setState(() => _params = p);
      p.kbData().then((k) {
        if (mounted) setState(() => _kb = k);
      }).catchError((_) {});
    }).catchError((_) {});
    _ledger.init().then((_) => _pets.load());
    // 启动时静默检查新版本：离线/失败都不打扰；widget 测试里跳过联网。
    if (kAutoVersionCheck && !isFlutterTest) _autoCheckAppVersion();
  }

  /// 自动版本检测：只在发现更新时显示提示条，不下载、不安装。
  Future<void> _autoCheckAppVersion() async {
    final r = await checkAppVersionAutomatically();
    if (!mounted || r.status != AppUpdateStatus.newVersion) return;
    setState(() => _appUpdate = r);
  }

  @override
  void dispose() {
    _pets.dispose();
    _ledger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_params == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final p = _params!;
    return Scaffold(
      appBar: AppBar(
        title: const Text('喻式法'),
        // 顶部只留不与首页卡片重复的入口，避免拥挤。
        actions: [
          IconButton(
            tooltip: '检查参数包更新',
            icon: const Icon(Icons.system_update_alt),
            onPressed: () => _checkUpdate(p),
          ),
          IconButton(
            tooltip: '复查提醒',
            icon: const Icon(Icons.event_repeat),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => RecheckPage(ledger: _ledger, pets: _pets, dt: p.dt, pt: p.pt, xm: p.xm)),
            ),
          ),
          IconButton(
            tooltip: '历史账本',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => HistoryPage(ledger: _ledger, pets: _pets)),
            ),
          ),
          IconButton(
            tooltip: '自检（golden T1–T8）',
            icon: const Icon(Icons.fact_check_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => CheckPage(params: p)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_appUpdate != null) AppUpdateBanner(result: _appUpdate!),
          RecheckBanner(
            ledger: _ledger,
            pets: _pets,
            dt: p.dt,
            pt: p.pt,
            xm: p.xm,
            refreshTick: _recheckTick,
          ),
          ListenableBuilder(
            listenable: _pets,
            builder: (_, __) {
              final cur = _pets.current;
              final label = cur == null
                  ? '还没有宠物档案：建一个，表单会自动带入'
                  : '当前宠物：${(_pets.nameOf(_pets.currentId) ?? '未命名')} · ${cur['species'] == 'cat' ? '猫' : '犬'}'
                      '${cur['weight_kg'] != null ? ' · ${cur['weight_kg']} kg' : ''}';
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(
                      backgroundColor: Color(0x1F2E7D6B), child: Icon(Icons.pets, color: Color(0xFF2E7D6B))),
                  title: Text('宠物档案', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  subtitle: Text(label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => PetsPage(pets: _pets)),
                  ).then((_) => _pets.load()),
                ),
              );
            },
          ),
          const Text('先选一件事：', style: TextStyle(fontSize: 14, color: Colors.black54)),
          const SizedBox(height: 8),
          _entry(context, '吃', '今天怎么喂', Icons.restaurant_outlined, const Color(0xFF2E7D6B),
              () => _openForm('DT')),
          _entry(context, '药', '这个能不能给它吃', Icons.medication_outlined, Colors.red.shade700,
              () => _openForm('PT')),
          _entry(context, '训', '不听话怎么教', Icons.pets_outlined, Colors.indigo,
              () => _openForm('XM')),
          const SizedBox(height: 6),
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: const CircleAvatar(
                  backgroundColor: Color(0x1F6A1B9A), child: Icon(Icons.change_history, color: Colors.purple)),
              title: const Text('解释器', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              subtitle: const Text('用点·线·面看"为什么如此、怎么如此"'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const GeoExplainPage()),
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: const CircleAvatar(
                  backgroundColor: Color(0x1F2E7D6B), child: Icon(Icons.sports_esports_outlined, color: Color(0xFF2E7D6B))),
              title: const Text('玩中学', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              subtitle: const Text('快问快答 · 阈值判断 · 滑块匹配 · 步骤排序'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const GamesPage()),
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: const CircleAvatar(
                  backgroundColor: Color(0x1F2E7D6B), child: Icon(Icons.school_outlined, color: Color(0xFF2E7D6B))),
              title: const Text('执业兽医考试预览', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              subtitle: const Text('历年真题 + 考试大纲 · 连线 / 消消乐 / 八卦阵 / 贪吃蛇'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ExamPreviewPage()),
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: const CircleAvatar(
                  backgroundColor: Color(0x1F2E7D6B), child: Icon(Icons.menu_book_outlined, color: Color(0xFF2E7D6B))),
              title: const Text('养宠知识库', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              subtitle: Text(_kb == null
                  ? '品种 · 全生命周期 · 毒物 · 急症（加载中…）'
                  : '${_kb!.version} · ${_kb!.entries.length} 条：品种 / 生命周期 / 毒物 / 传染病 / 疾病 / 养护…'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _kb == null
                  ? null
                  : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => KbPage(
                                  data: _kb!,
                                  onOpenDetail: (e) => _openKbDetail(context, e),
                                )),
                      ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: const CircleAvatar(
                  backgroundColor: Color(0x1F2E7D6B), child: Icon(Icons.help_outline, color: Color(0xFF2E7D6B))),
              title: const Text('使用手册', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              subtitle: const Text('一键更新 / 一键卸载 · 安装 · 更新 · 卸载 · 使用步骤 · 免责声明'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ManualPage(onCheckUpdate: () => _checkUpdate(p))),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text('内核 ${kKernelVersion} · 参数包 ${p.effectiveVersion}${p.fromHotPack ? '（热更）' : '（内置）'} · sha ${p.sha256Hexes.substring(0, 12)}…',
              style: const TextStyle(fontSize: 11, color: Colors.black45)),
          if (kShowTiming && _firstInteractiveMs != null)
            Text('首屏可交互 ~$_firstInteractiveMs ms（Dart 入口起算，不含 HTML/JS 下载）',
                style: const TextStyle(fontSize: 11, color: Colors.black45)),
          const SizedBox(height: 4),
          ListenableBuilder(
            listenable: _ledger,
            builder: (_, __) => Text('账本：${_ledger.status}',
                style: const TextStyle(fontSize: 11, color: Colors.black45)),
          ),
          const SizedBox(height: 4),
          const Text('离线可用 · 无账号 · 只查禁忌与方向，不替代执业兽医',
              style: TextStyle(fontSize: 11, color: Colors.black45)),
        ],
      ),
    );
  }

  Future<void> _checkUpdate(ParamsBundle p) async {
    if (!updateConfigured) {
      final msg = '尚未配置更新服务。\n\n'
          '本程序不会擅自联网：需要在构建时注入\n'
          'YUSHI_UPDATE_MANIFEST（manifest 地址）与\n'
          'YUSHI_UPDATE_PUBKEY（Ed25519 公钥）。\n\n'
          '配置后这里会检查参数包更新（验签 + sha256 + 原子切换 + 可回滚）；'
          'Web 端热更包存浏览器 localStorage，移动端存应用文档目录。';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('检查更新'),
          content: Text(msg),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了'))],
        ),
      );
      return;
    }
    final root = await paramStoreRoot();
    if (root == null) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('检查更新'),
          content: const Text('无法定位参数包存储目录（应用文档目录不可用），本次不检查更新。'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了'))],
        ),
      );
      return;
    }
    final current = p.effectiveVersion;
    final r = await runParamUpdateCheck(currentVersion: current, storeDir: root);
    if (!mounted) return;
    final label = switch (r.status) {
      UpdateStatus.updated => '已更新到 ${r.version}',
      UpdateStatus.upToDate => '已是最新（$current）',
      UpdateStatus.skipped => '已跳过',
      UpdateStatus.failed => '更新失败',
    };
    if (r.status == UpdateStatus.updated && r.version != null) {
      // 记录到账本 param_meta（active 唯一，旧版 superseded）+ 立刻重载参数包生效
      final sha = await activeParamPackSha(root: root) ?? '';
      await _ledger.recordParamVersion(r.version!, sha, prev: current);
      await _reloadParams();
    }
    if (!mounted) return;
    final canRollback = r.status == UpdateStatus.updated;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('检查更新 · $label'),
        content: Text(r.message),
        actions: [
          if (canRollback)
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await _rollbackParams();
              },
              child: const Text('回滚到上一版'),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('好')),
        ],
      ),
    );
  }

  /// 重载参数包（热更/回滚后调用）：三册 + 知识库一起换，避免出现新旧错配。
  Future<void> _reloadParams() async {
    final p = await ParamsBundle.load();
    KbData? k;
    try {
      k = await p.kbData();
    } catch (_) {
      // KB 解析失败不影响三册参数生效：保留当前 KB。
    }
    if (mounted) setState(() {
      _params = p;
      if (k != null) _kb = k;
    });
  }

  /// 回滚到上一版参数包
  Future<void> _rollbackParams() async {
    final root = await paramStoreRoot();
    final to = await rollbackParamPack(root: root);
    if (!mounted) return;
    if (to == null) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('回滚'),
          content: const Text('没有可回滚的上一版参数包（或上一版文件缺失）。'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了'))],
        ),
      );
      return;
    }
    await _reloadParams();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已回滚到 $to')));
  }

  Widget _entry(BuildContext c, String t, String sub, IconData icon, Color col, VoidCallback onTap) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(backgroundColor: col.withValues(alpha: 0.12), child: Icon(icon, color: col)),
        title: Text(t, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: col)),
        subtitle: Text(sub),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  void _openForm(String module) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => FormPage(module: module, params: _params!, ledger: _ledger, pets: _pets, kb: _kb)),
    ).then((_) {
      if (mounted) setState(() => _recheckTick++);
    });
  }

  /// 知识库详情 → 毒物条目可跳药疗表单（带入该条名称，药名仍可改）
  void _openKbDetail(BuildContext context, KbEntry e) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KbDetailPage(
          entry: e,
          data: _kb!,
          onAskDrug: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FormPage(
                module: 'PT',
                params: _params!,
                ledger: _ledger,
                pets: _pets,
                kb: _kb,
                initialDrug: e.title,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 三入口选项式表单（每模块 3–5 题，30 秒）

/// 常见药/食物清单（设计文档 §7.4）：从参数包动态取，不硬编码。
/// 禁忌表用短名（drug），猫严格限制表用 key；去重保序。
List<String> commonDrugNames(Map<String, dynamic> pt) {
  final out = <String>[];
  void add(String n) {
    final t = n.trim();
    if (t.isEmpty) return;
    // 先去括号，再把 "洋葱、大蒜（大量）" 这类条目拆成用户会说的短名
    final stripped = t.replaceAll(RegExp(r'[（(].*?[）)]'), '').trim();
    for (final piece in stripped.split(RegExp(r'[、，,]'))) {
      final x = piece.trim();
      if (x.isEmpty) continue;
      if (!out.contains(x)) out.add(x);
    }
  }

  for (final c in (pt['contraindications'] as List? ?? const [])) {
    final drug = (c as Map)['drug'] as String? ?? '';
    // 先去掉括号再拆：'含马兜铃酸的中药（关木通、广防己、马兜铃）' 保留为一条
    add(drug);
    // 类别条目（"…类" / "中药" / 多项并列）把成员别名也列出来：用户说的是"恩诺沙星"而不是"氟喹诺酮类"
    final isClassEntry = drug.contains('类') || drug.contains('中药') || drug.contains('、');
    if (isClassEntry) {
      for (final a in (c['aliases'] as List? ?? const [])) {
        final t = a.toString().trim();
        if (t.length >= 2 && t.length <= 8) add(t);
      }
    }
  }
  for (final k in ((pt['cat_strict_limits'] as Map?) ?? const {}).keys) {
    add(k.toString());
  }
  return out;
}

class FormPage extends StatefulWidget {
  final String module; // DT | PT | XM
  final ParamsBundle params;
  final LedgerController ledger;
  final PetController? pets;
  final KbData? kb;
  /// 从知识库「症状自查 / 问药」跳进来时带入的药名（可改）
  final String? initialDrug;
  const FormPage({super.key, required this.module, required this.params, required this.ledger, this.pets, this.kb, this.initialDrug});

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  String _species = 'cat';
  double _weight = 4;
  String _ageStage = 'adult';
  bool _neutered = false;
  String _condition = 'ideal';
  String _food = 'kibble';
  String _concern = 'none';

  // PT
  final _drugCtrl = TextEditingController();
  String _situation = 'want_to_ask';
  int? _ageMonths;
  bool _mdr1 = false;
  bool _pregnant = false;
  bool _kidney = false;
  bool _liver = false;

  // DT 扩展
  String _dtSeason = 'none';
  bool _dtPregnant = false;
  bool _dtLactating = false;

  // XM 扩展
  String _xmPurpose = 'companion';
  String _xmSeason = 'none';
  bool _xmPregnant = false;
  bool _xmLactating = false;
  bool _xmWild = false;
  bool _xmOnMed = false;

  // 上次同药结论（按当前宠物 + 当前药名查账本）
  Map<String, dynamic>? _lastSame;
  bool _sameLoading = false;

  // XM
  int _ageMonthsXm = 24;
  int? _sessionMinutes; // 用户打算练多久（可空；V07 截断）

  bool _prefilled = false;

  @override
  void initState() {
    super.initState();
    _prefillFromPet();
    if (widget.initialDrug != null && widget.initialDrug!.isNotEmpty) {
      _drugCtrl.text = widget.initialDrug!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookupLastSame());
    }
  }

  /// 查「当前宠物 + 当前药名」的最近一张 PT 卡（用于"上次同药结论"）。
  Future<void> _lookupLastSame() async {
    if (widget.module != 'PT') return;
    final drug = _drugCtrl.text.trim();
    if (drug.isEmpty || drug == '（未填）') {
      if (mounted) setState(() => _lastSame = null);
      return;
    }
    if (mounted) setState(() => _sameLoading = true);
    final rows = await widget.ledger.listCards(limit: 500);
    if (!mounted) return;
    final hit = findLastSameDrug(rows, petId: widget.pets?.currentId, drugName: drug);
    setState(() {
      _lastSame = hit;
      _sameLoading = false;
    });
  }

  /// 用上次同药卡的条件重算（把上次的 情况/月龄/旗标 回填后重新生成）
  void _reuseLastSame() {
    final r = _lastSame;
    if (r == null) return;
    try {
      final raw = r['input_json'];
      final inp = ((raw is String ? jsonDecode(raw) : raw) as Map? ?? const {}).cast<String, dynamic>();
      setState(() {
        _situation = (inp['situation'] as String?) ?? _situation;
        _ageMonths = (inp['age_months'] as num?)?.toInt();
        _mdr1 = inp['mdr1_defect'] == true;
        _pregnant = inp['pregnant'] == true;
        _kidney = inp['kidney_disease'] == true;
        _liver = inp['liver_disease'] == true;
      });
    } catch (_) {}
    _compute();
  }

  /// 当前档案存在时，把物种/体重/月龄/绝育/当前粮带入表单（用户仍可改）。
  void _prefillFromPet() {
    final p = widget.pets?.current;
    if (p == null) return;
    _species = (p['species'] as String?) == 'dog' ? 'dog' : 'cat';
    final w = (p['weight_kg'] as num?)?.toDouble();
    if (w != null) {
      final min = _species == 'cat' ? 1.0 : 2.0;
      final max = _species == 'cat' ? 10.0 : 70.0;
      _weight = w.clamp(min, max).toDouble();
    }
    final am = (p['age_months'] as num?)?.toInt();
    if (am != null) {
      _ageMonthsXm = am.clamp(1, 120);
      _ageMonths = am < 4 ? 2 : (am < 8 ? 6 : (am < 108 ? 24 : 120)); // 药疗表单：<4 / 4–8 / 成年 / 老龄 四档
    }
    _neutered = (p['neutered'] == 1 || p['neutered'] == true);
    final food = (p['food'] as String?)?.trim() ?? '';
    if (food.contains('干粮')) _food = 'kibble';
    if (food.contains('自制')) _food = 'homemade';
    if (food.contains('混')) _food = 'mixed';
    _prefilled = true;
  }
  String _behavior = 'none';
  bool _fear = false;
  bool _brachy = false;
  bool _heart = false;
  bool _ortho = false;
  bool _surgery = false;
  bool _aggr = false;
  double? _temp = 22;

  @override
  Widget build(BuildContext context) {
    final m = widget.module;
    final title = m == 'DT' ? '吃 · 饲疗（U-DTC）' : (m == 'PT' ? '药 · 药疗（UPS）' : '训 · 相牧（UXMC）');
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_prefilled)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0x142E7D6B),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '已带入当前宠物档案：${widget.pets?.nameOf(widget.pets?.currentId) ?? '未命名'}（物种/体重/月龄/绝育/当前粮，可改）',
                style: const TextStyle(fontSize: 12, color: Color(0xFF2E7D6B)),
              ),
            ),
          _seg('物种', _species, {'dog': '犬', 'cat': '猫'}, (v) => setState(() => _species = v!)),
          _weightField(),
          if (m == 'DT') ..._dtFields(),
          if (m == 'PT') ..._ptFields(),
          if (m == 'XM') ..._xmFields(),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _compute,
            icon: const Icon(Icons.bolt),
            label: const Text('生成卡片'),
          ),
        ],
      ),
    );
  }

  Widget _weightField() {
    final min = _species == 'cat' ? 1.0 : 2.0;
    final max = _species == 'cat' ? 10.0 : 70.0;
    final v = _weight.clamp(min, max).toDouble();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          const SizedBox(width: 90, child: Text('体重（kg）')),
          Expanded(
            child: Slider(
              min: min,
              max: max,
              // 步长 0.1 kg：保证档案带入的体重（如 4.2）不被吸附到别的刻度
              divisions: ((max - min) * 10).round(),
              value: v,
              label: '${v.toStringAsFixed(1)} kg',
              onChanged: (x) => setState(() => _weight = double.parse(x.toStringAsFixed(1))),
            ),
          ),
          SizedBox(width: 52, child: Text(v.toStringAsFixed(1))),
        ],
      ),
    );
  }

  List<Widget> _dtFields() => [
        _seg('年龄阶段', _ageStage, {'juvenile': '幼年', 'adult': '成年', 'senior': '老年'},
            (v) => setState(() => _ageStage = v!)),
        _seg('体况', _condition, {'thin': '偏瘦', 'ideal': '理想', 'overweight': '偏胖'},
            (v) => setState(() => _condition = v!)),
        _seg('现在吃什么', _food, {'kibble': '干粮', 'homemade': '自制', 'mixed': '混喂'},
            (v) => setState(() => _food = v!)),
        _seg('最担心什么', _concern, {
          'none': '没什么',
          'stool': '软便/消化',
          'weight': '体重',
          'picky': '挑食',
          'stone': '结石史',
          'urinary': '泌尿异常',
          'kidney': '肾病（猫）',
          'skin': '皮肤/被毛',
          'joint': '关节',
          'stress': '应激/情志',
        }, (v) => setState(() => _concern = v!)),
        _seg('当前季节', _dtSeason, {
          'none': '不分季节',
          'spring': '春',
          'summer': '夏',
          'autumn': '秋',
          'winter': '冬',
        }, (v) => setState(() => _dtSeason = v!)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('已绝育'),
            value: _neutered,
            onChanged: (v) => setState(() => _neutered = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('妊娠期（犬/猫）'),
            value: _dtPregnant,
            onChanged: (v) => setState(() => _dtPregnant = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('泌乳期（犬/猫）'),
            value: _dtLactating,
            onChanged: (v) => setState(() => _dtLactating = v)),
      ];

  List<Widget> _ptFields() {
    final allNames = commonDrugNames(widget.params.pt);
    const prio = [
      '对乙酰氨基酚',
      '扑热息痛',
      '洋葱',
      '大蒜',
      '美洛昔康',
      '恩诺沙星',
      '木糖醇',
      '百合',
      '葡萄',
      '伊维菌素',
      '四环素',
      '地塞米松',
      '氯胺酮',
      '甲硝唑',
      '含马兜铃酸的中药',
    ];
    final chipNames = <String>[
      ...prio.where(allNames.contains),
      ...allNames.where((n) => !prio.contains(n)),
    ].take(24).toList();
    return [
        TextField(
          controller: _drugCtrl,
          onChanged: (_) {
            setState(() {});
            _lookupLastSame();
          },
          decoration: const InputDecoration(
            labelText: '要问的药名 / 食物名',
            hintText: '例如：对乙酰氨基酚、葡萄、洋葱、恩诺沙星',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 6),
        // 常见清单（点一下填入，也可自己打字）
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            const Padding(
              padding: EdgeInsets.only(right: 2, top: 6),
              child: Text('常见：', style: TextStyle(fontSize: 12, color: Colors.black54)),
            ),
            ...chipNames.map((name) {
              final on = _drugCtrl.text.trim() == name;
              return ChoiceChip(
                label: Text(name, style: const TextStyle(fontSize: 12)),
                selected: on,
                visualDensity: VisualDensity.compact,
                onSelected: (_) {
                  setState(() {
                    _drugCtrl.text = name;
                    _drugCtrl.selection = TextSelection.collapsed(offset: name.length);
                  });
                  _lookupLastSame();
                },
              );
            }),
          ],
        ),
        const SizedBox(height: 4),
        Text('清单来自参数包禁忌表与猫严格限制表（共 ${allNames.length} 项，此处显示常用 ${chipNames.length} 项）；表内未收录 ≠ 安全，不确定请直接填药名。',
            style: const TextStyle(fontSize: 11, color: Colors.black45)),
        if (_sameLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text('正在查上次同药记录…', style: TextStyle(fontSize: 11, color: Colors.black45)),
          ),
        if (_lastSame != null) _lastSameCard(_lastSame!),
        const SizedBox(height: 8),
        _seg('什么情况', _situation, {
          'want_to_ask': '想问问',
          'ingestion': '已经误食',
          'someone_feeding': '他人在喂',
        }, (v) => setState(() => _situation = v!)),
        _seg(
            '月龄（可空）',
            _ageMonths == null
                ? 'na'
                : (_ageMonths! < 4
                    ? 'infant'
                    : (_ageMonths! < 8 ? 'juvenile' : (_ageMonths! < 108 ? 'adult' : 'senior'))),
            {
              'na': '不清楚',
              'infant': '<4 个月',
              'juvenile': '4–8 个月',
              'adult': '8 月–9 岁',
              'senior': '>9 岁',
            },
            (v) => setState(() => _ageMonths = switch (v) {
                  'infant' => 2,
                  'juvenile' => 6,
                  'adult' => 24,
                  'senior' => 120,
                  _ => null,
                })),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('犬 MDR1 缺陷品系（柯利等）'),
            value: _mdr1,
            onChanged: (v) => setState(() => _mdr1 = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('猫有慢性肾病'),
            value: _kidney,
            onChanged: (v) => setState(() => _kidney = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('有肝脏疾病'),
            value: _liver,
            onChanged: (v) => setState(() => _liver = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('怀孕/哺乳期'),
            value: _pregnant,
            onChanged: (v) => setState(() => _pregnant = v)),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('注：公众端只查禁忌与红线，不出任何用量。', style: TextStyle(fontSize: 12, color: Colors.black54)),
        ),
      ];
  }

  List<Widget> _xmFields() => [
        Row(children: [
          const SizedBox(width: 90, child: Text('月龄')),
          Expanded(
            child: Slider(
                min: 1,
                max: 120,
                divisions: 119,
                value: _ageMonthsXm.toDouble().clamp(1, 120),
                label: '$_ageMonthsXm 月',
                onChanged: (v) => setState(() => _ageMonthsXm = v.round())),
          ),
          SizedBox(width: 56, child: Text('$_ageMonthsXm 月')),
        ]),
        _seg('想解决的行为', _behavior, {
          'none': '没啥问题',
          'bite': '咬手/乱咬',
          'bark': '乱叫',
          'jump': '扑人',
          'separation': '分离焦虑',
          'toilet': '乱尿/如厕',
          'fear_water': '怕水/不敢下水',
        }, (v) => setState(() => _behavior = v!)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('有恐惧/创伤史（救助犬猫）'),
            value: _fear,
            onChanged: (v) => setState(() => _fear = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('短头品种（法斗/巴哥/加菲等）'),
            value: _brachy,
            onChanged: (v) => setState(() => _brachy = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('心肺疾病'),
            value: _heart,
            onChanged: (v) => setState(() => _heart = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('跛行/骨关节病'),
            value: _ortho,
            onChanged: (v) => setState(() => _ortho = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('术后/伤病恢复期'),
            value: _surgery,
            onChanged: (v) => setState(() => _surgery = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('有攻击/危险行为'),
            value: _aggr,
            onChanged: (v) => setState(() => _aggr = v)),
        _seg('训练用途', _xmPurpose, {
          'companion': '伴侣',
          'work': '工作/教学',
          'sport': '竞技/展示',
          'rehab': '康复',
          'juvenile': '幼育',
          'breeding': '繁殖',
        }, (v) => setState(() => _xmPurpose = v!)),
        _seg('当前季节', _xmSeason, {
          'none': '不分季节',
          'spring': '春',
          'summer': '夏',
          'autumn': '秋',
          'winter': '冬',
        }, (v) => setState(() => _xmSeason = v!)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('怀孕（G02 妊娠）'),
            value: _xmPregnant,
            onChanged: (v) => setState(() => _xmPregnant = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('泌乳期（G03）'),
            value: _xmLactating,
            onChanged: (v) => setState(() => _xmLactating = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('新到家/野生个体（G11）'),
            value: _xmWild,
            onChanged: (v) => setState(() => _xmWild = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('正在用药/药物影响期（G14）'),
            value: _xmOnMed,
            onChanged: (v) => setState(() => _xmOnMed = v)),
        Row(children: [
          const SizedBox(width: 90, child: Text('今天能练多久')),
          Expanded(
            child: Slider(
                min: 0,
                max: 60,
                divisions: 12,
                value: (_sessionMinutes ?? 0).toDouble().clamp(0, 60),
                label: _sessionMinutes == null ? '不填' : '$_sessionMinutes 分钟',
                onChanged: (v) => setState(() => _sessionMinutes = v.round() == 0 ? null : v.round())),
          ),
          SizedBox(width: 56, child: Text(_sessionMinutes == null ? '不填' : '$_sessionMinutes 分')),
        ]),
        Row(children: [
          const SizedBox(width: 90, child: Text('今日气温°C')),
          Expanded(
            child: Slider(
                min: -10,
                max: 42,
                divisions: 52,
                value: (_temp ?? 22).clamp(-10, 42).toDouble(),
                label: '${(_temp ?? 22).round()}°C',
                onChanged: (v) => setState(() => _temp = v)),
          ),
          SizedBox(width: 44, child: Text('${(_temp ?? 22).round()}')),
        ]),
      ];

  /// 上次同药结论条：显示上次日期 + 结论 + 两个动作（看上次卡面 / 用上次条件重算）
  Widget _lastSameCard(Map<String, dynamic> row) {
    final ts = (row['ts'] as num?)?.toInt() ?? 0;
    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    String date = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    String level = '—';
    String headline = '';
    try {
      final pj = (jsonDecode(row['payload_json'] as String) as Map).cast<String, dynamic>();
      final v = (pj['verdict'] as Map?)?.cast<String, dynamic>() ?? {};
      level = (v['level'] as String?) ?? '—';
      headline = (v['headline'] as String?) ?? '';
    } catch (_) {}
    final color = switch (level) {
      'RED' => Colors.red.shade700,
      'YELLOW' => Colors.amber.shade800,
      'GREEN' => Colors.green.shade700,
      _ => Colors.grey.shade600,
    };
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.history, size: 16, color: color),
            const SizedBox(width: 4),
            Text('上次同药结论（$date）',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
          ]),
          const SizedBox(height: 4),
          Text('$level · $headline', style: const TextStyle(fontSize: 13, height: 1.35)),
          const SizedBox(height: 6),
          Row(children: [
            OutlinedButton.icon(
              onPressed: () {
                try {
                  final pj = (jsonDecode(row['payload_json'] as String) as Map).cast<String, dynamic>();
                  openHistoryCard(context, payload: CardPayload.fromJson(pj), ledger: widget.ledger);
                } catch (_) {}
              },
              icon: const Icon(Icons.article_outlined, size: 15),
              label: const Text('看上次卡面', style: TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              onPressed: _reuseLastSame,
              icon: const Icon(Icons.replay, size: 15),
              label: const Text('用上次条件重算', style: TextStyle(fontSize: 12)),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _seg(String title, String value, Map<String, String> opts, ValueChanged<String?> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13, color: Colors.black54)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: opts.entries.map((e) {
              final sel = e.key == value;
              return ChoiceChip(
                label: Text(e.value),
                selected: sel,
                onSelected: (_) => onChanged(e.key),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  void _compute() {
    final p = widget.params;
    final ts = DateTime.now().millisecondsSinceEpoch;
    CardPayload card;
    Map<String, dynamic> input;
    if (widget.module == 'DT') {
      final inp = DtInput(
        species: _species,
        weightKg: _weight,
        ageStage: _ageStage,
        neutered: _neutered,
        bodyCondition: _condition,
        currentFood: _food,
        concern: _concern,
        season: _dtSeason,
        pregnant: _dtPregnant,
        lactating: _dtLactating,
      );
      card = dtCompute(inp, p.dt, ts: ts).payload;
      input = inp.toJson();
    } else if (widget.module == 'PT') {
      final inp = PtInput(
        species: _species,
        weightKg: _weight,
        drugName: _drugCtrl.text.trim().isEmpty ? '（未填）' : _drugCtrl.text.trim(),
        situation: _situation,
        ageMonths: _ageMonths,
        mdr1Defect: _mdr1,
        pregnant: _pregnant,
        kidneyDisease: _kidney,
        liverDisease: _liver,
      );
      card = ptCompute(inp, p.pt, ts: ts);
      input = inp.toJson();
    } else {
      final inp = XmInput(
        species: _species,
        weightKg: _weight,
        ageMonths: _ageMonthsXm,
        behavior: _behavior,
        fearTraumaHistory: _fear,
        brachycephalic: _brachy,
        heartLungDisease: _heart,
        orthopedicProblem: _ortho,
        postSurgery: _surgery,
        aggression: _aggr,
        pregnant: _xmPregnant,
        todayTempC: _temp,
        sessionMinutesInput: _sessionMinutes,
        purpose: _xmPurpose,
        season: _xmSeason,
        lactating: _xmLactating,
        wildOrNew: _xmWild,
        onMedication: _xmOnMed,
      );
      card = xmCompute(inp, p.xm, ts: ts).payload;
      input = inp.toJson();
    }
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => CardPage(
              card: card,
              input: input,
              params: p,
              ledger: widget.ledger,
              petId: widget.pets?.currentId,
              petName: widget.pets?.nameOf(widget.pets?.currentId),
              kb: widget.kb)),
    );
  }
}

class CardPage extends StatefulWidget {
  final CardPayload card;
  final Map<String, dynamic> input;
  final ParamsBundle params;
  final LedgerController ledger;
  final int? petId;
  final String? petName;
  /// 可选：知识库（用于卡面「相关知识」）
  final KbData? kb;
  const CardPage(
      {super.key,
      required this.card,
      required this.input,
      required this.params,
      required this.ledger,
      this.petId,
      this.petName,
      this.kb});

  @override
  State<CardPage> createState() => _CardPageState();
}

class _CardPageState extends State<CardPage> {
  @override
  void initState() {
    super.initState();
    // 自动落卡（只增；失败不阻塞出卡）；带上当前宠物 id
    widget.ledger.saveCard(widget.card, input: widget.input, petId: widget.petId).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.petName != null ? '结果 · ${card.module} · ${widget.petName}' : '结果 · ${card.module}')),
      body: CardView(
        payload: card,
        recheck: recheckFor(card, widget.input,
            dt: widget.params.dt, pt: widget.params.pt, xm: widget.params.xm),
        onReplay: () {
          final again = _replay(card.module, widget.input, widget.params, card.ts);
          final ok = again != null && again == card.payloadHash;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(ok ? '回放一致：payload 哈希一致 ✓' : '回放不一致：本卡应标灰，请重新生成')),
          );
        },
        onFeedback: () => _showFeedback(context),
        onExplain3D: () => _openGeoExplain(context, card),
        relatedTitles: _relatedKbTitles(card),
        onOpenKb: _relatedKbTitles(card).isEmpty ? null : () => _openKbRelated(context, card),
      ),
    );
  }

  /// 卡面文本（结论 + 依据 + 红线 + 行动）→ 知识库相关条目
  List<KbEntry> _relatedKb(CardPayload c) {
    final kb = widget.kb;
    if (kb == null) return const [];
    // 输入代码（concern/behavior）翻成中文标签再参与匹配：英文代码会误命中短别名。
    const concernLabel = {
      'stool': '软便 消化 腹泻', 'weight': '体重', 'picky': '挑食',
      'stone': '结石', 'urinary': '泌尿', 'kidney': '肾病',
      'skin': '皮肤 被毛', 'joint': '关节', 'stress': '应激',
    };
    const behaviorLabel = {
      'bite': '咬人 乱咬', 'bark': '乱叫 吠叫', 'jump': '扑人',
      'separation': '分离焦虑', 'toilet': '乱尿 如厕', 'fear_water': '怕水 游泳 入水',
    };
    final text = [
      c.headline,
      ...c.redlines,
      ...c.basis.map((b) => '${b.param} ${b.value ?? ''}'),
      ...c.actions.map((a) => a.doThis),
      if (widget.input['drug_name'] != null) '${widget.input['drug_name']}',
      if (widget.input['behavior'] != null)
        '${behaviorLabel[widget.input['behavior']] ?? widget.input['behavior']}',
      if (widget.input['concern'] != null)
        '${concernLabel[widget.input['concern']] ?? widget.input['concern']}',
    ].join(' ');
    return kbRelatedFor(kb.entries, text, limit: 3);
  }

  List<String> _relatedKbTitles(CardPayload c) =>
      _relatedKb(c).map((e) => e.title).toList(growable: false);

  void _openKbRelated(BuildContext context, CardPayload c) {
    final kb = widget.kb;
    if (kb == null) return;
    final first = _relatedKb(c);
    if (first.isEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => KbPage(data: kb, onOpenDetail: (e) => _openKbEntry(context, e))),
      );
      return;
    }
    _openKbEntry(context, first.first);
  }

  /// 卡面「相关知识」详情 → 毒物条目同样可跳药疗表单
  void _openKbEntry(BuildContext context, KbEntry e) {
    final kb = widget.kb;
    if (kb == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KbDetailPage(
          entry: e,
          data: kb,
          onAskDrug: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FormPage(
                module: 'PT',
                params: widget.params,
                ledger: widget.ledger,
                pets: null,
                kb: kb,
                initialDrug: e.title,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 按卡面内容映射到最相关的解释场景（只看结论/红线/依据里的关键词）
  void _openGeoExplain(BuildContext context, CardPayload c) {
    final text =
        '${c.headline} ${c.redlines.join(' ')} ${c.basis.map((b) => '${b.param} ${b.value ?? ''}').join(' ')}';
    String? scene;
    if (text.contains('对乙酰氨基酚') || text.contains('F01') || text.contains('UGT')) {
      scene = 'acetaminophen';
    } else if (text.contains('洋葱') || text.contains('大蒜') || text.contains('Heinz')) {
      scene = 'onion';
    } else if (text.contains('美洛昔康') || text.contains('NSAID') || text.contains('猫严格限制')) {
      scene = 'nsaid_cat';
    } else if (text.contains('F11') || text.contains('软骨') || text.contains('氟喹诺酮') || text.contains('恩诺沙星')) {
      scene = 'age_threshold';
    } else if (text.contains('GDV') || text.contains('胃扭转')) {
      scene = 'gdv';
    } else if (text.contains('CKD') || text.contains('慢性肾病') || text.contains('尿闭') || text.contains('猫慢性肾病')) {
      scene = 'ckd';
    } else if (text.contains('牛磺酸') || text.contains('饮水') || text.contains('湿粮')) {
      scene = 'taurine';
    } else if (text.contains('五味') || text.contains('I_CH') || text.contains('G6') || text.contains('G7') || text.contains('G8')) {
      scene = 'flavor';
    } else if (text.contains('热应激') || text.contains('T_a') || text.contains('28')) {
      scene = 'heat';
    } else if (text.contains('G01') || text.contains('骨骼未闭合')) {
      scene = 'growth_plate';
    } else if (text.contains('G09') || text.contains('洪水法') || text.contains('脱敏')) {
      scene = 'fear';
    } else if (text.contains('L_att') || text.contains('L_phys') || text.contains('T_micro') || text.contains('课时')) {
      scene = 'session';
    } else if (c.module == 'DT') {
      scene = 'switch';
    }
    // 没命中专属场景：打开解释器默认页，由用户点标签切换
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GeoExplainPage(sceneKey: scene)),
    );
  }

  void _showFeedback(BuildContext context) {
    final ctrl = TextEditingController();
    final noteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('记录反馈'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: ctrl, decoration: const InputDecoration(hintText: '观察到了什么（必填）')),
            TextField(controller: noteCtrl, decoration: const InputDecoration(hintText: '补充（可空）')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              final observed = ctrl.text.trim();
              Navigator.pop(ctx);
              if (observed.isEmpty) return;
              await widget.ledger.addFeedback(
                cardId: widget.card.cardId,
                observed: observed,
                note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(widget.ledger.ready ? '反馈已记录' : '反馈已记录（账本未启用，未持久化）')),
                );
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  static String? _replay(String module, Map<String, dynamic> inp, ParamsBundle p, int ts) {
    try {
      if (module == 'DT') {
        final i = DtInput(
          species: inp['species'],
          weightKg: (inp['weight_kg'] as num).toDouble(),
          ageStage: inp['age_stage'],
          neutered: inp['neutered'] == true,
          bodyCondition: inp['body_condition'],
          currentFood: inp['current_food'],
          concern: inp['concern'],
          season: (inp['season'] as String?) ?? 'none',
          pregnant: inp['pregnant'] == true,
          lactating: inp['lactating'] == true,
        );
        return dtCompute(i, p.dt, ts: ts).payload.payloadHash;
      } else if (module == 'PT') {
        final i = PtInput(
          species: inp['species'],
          weightKg: (inp['weight_kg'] as num).toDouble(),
          drugName: inp['drug_name'],
          situation: inp['situation'],
          ageMonths: inp['age_months'] as int?,
          mdr1Defect: inp['mdr1_defect'] == true,
          pregnant: inp['pregnant'] == true,
          kidneyDisease: inp['kidney_disease'] == true,
          liverDisease: inp['liver_disease'] == true,
        );
        return ptCompute(i, p.pt, ts: ts).payloadHash;
      } else {
        final i = XmInput(
          species: inp['species'],
          weightKg: (inp['weight_kg'] as num).toDouble(),
          ageMonths: inp['age_months'] as int,
          behavior: inp['behavior'],
          fearTraumaHistory: inp['fear_trauma_history'] == true,
          brachycephalic: inp['brachycephalic'] == true,
          heartLungDisease: inp['heart_lung_disease'] == true,
          orthopedicProblem: inp['orthopedic_problem'] == true,
          postSurgery: inp['post_surgery'] == true,
          aggression: inp['aggression'] == true,
          pregnant: inp['pregnant'] == true,
          todayTempC: (inp['today_temp_c'] as num?)?.toDouble(),
          sessionMinutesInput: inp['session_minutes_input'] as int?,
          purpose: (inp['purpose'] as String?) ?? 'companion',
          season: (inp['season'] as String?) ?? 'none',
          lactating: inp['lactating'] == true,
          wildOrNew: inp['wild_or_new'] == true,
          onMedication: inp['on_medication'] == true,
        );
        return xmCompute(i, p.xm, ts: ts).payload.payloadHash;
      }
    } catch (_) {
      return null;
    }
  }
}
