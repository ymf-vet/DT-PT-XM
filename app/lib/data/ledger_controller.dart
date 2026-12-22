// LedgerController：UI 与 LedgerStore 之间的薄胶水（ChangeNotifier）。
// 负责：初始化存储（移动端 SQLite / Web 或远端 HTTP）、落卡、反馈、列出历史、导出/导入。
// 任何失败都不阻塞出卡（出卡是纯函数，账本只是留痕）。

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/models.dart';
import 'kv_store.dart';
import 'ledger_store.dart';
import 'local_storage_ledger_store.dart';
import 'remote_config.dart';
import 'store_factory.dart';
import 'web_kv.dart';

class LedgerController extends ChangeNotifier {
  LedgerStore? _store;
  String _status = '未初始化';
  String? _lastError;
  RemoteStoreConfig _remote = const RemoteStoreConfig();
  String? _sqlitePath; // 显式传入的 SQLite 路径（测试/多实例隔离用）；切回本地时沿用

  LedgerStore? get store => _store;
  bool get ready => _store != null;
  String get status => _status;
  String? get lastError => _lastError;

  /// 当前生效的远端存储配置（服务器地址 + token）；未启用时 baseUrl 为空。
  RemoteStoreConfig get remoteConfig => _remote;

  /// 启动时调用一次。规则（按优先级）：
  ///  - 显式传入 baseUrl，或构建期 YUSHI_STORE_BASE → HttpLedgerStore
  ///  - 运行期配置里填了服务器地址（历史账本页「数据存到服务器」）→ HttpLedgerStore
  ///  - Web 且无远端 → 浏览器 localStorage 本地账本（LocalStorageLedgerStore）
  ///  - 移动端（非 Web）且无远端 → SqliteLedgerStore
  ///  - 任何一步失败 → 不落库但不阻塞出卡（status 说明原因）
  Future<void> init({String? baseUrl, String? sqlitePath, String? token, KvStore? kv}) async {
    if (sqlitePath != null) _sqlitePath = sqlitePath;
    try {
      // 运行期配置（可空）：历史账本页保存的服务器地址优先于本机存储。
      if (baseUrl == null && kStoreBaseUrl.isEmpty && kv == null) {
        _remote = await loadRemoteStoreConfig();
      }
      final base = baseUrl ?? (kStoreBaseUrl.isNotEmpty ? kStoreBaseUrl : _remote.baseUrl);
      final tok = token ?? (kStoreBaseUrl.isNotEmpty ? kStoreToken : _remote.token);
      if (base.isEmpty && kIsWeb) {
        final k = kv ?? createWebKvStore();
        if (k == null) {
          _store = null;
          _status = 'Web 无法访问本地存储：卡片可生成但不落账本';
          notifyListeners();
          return;
        }
        _store = LocalStorageLedgerStore(k);
        _status = '${_store!.kind} · 已就绪（本地账本，不上传）';
        _lastError = null;
        notifyListeners();
        return;
      }
      if (base.isEmpty && kv != null) {
        // 测试/注入：给定 KvStore 直接走本地账本实现
        _store = LocalStorageLedgerStore(kv);
        _status = '${_store!.kind} · 已就绪';
        _lastError = null;
        notifyListeners();
        return;
      }
      final path = sqlitePath ?? 'yushi_ledger.db';
      _store = await createLedgerStore(baseUrl: base, token: tok, sqlitePath: path);
      _status = base.isNotEmpty
          ? '${_store!.kind} · 已就绪（远端服务器，卸载不丢）'
          : '${_store!.kind} · 已就绪';
      _lastError = null;
    } catch (e) {
      // 初始化失败：不保留半个实例（_store 为 null），记录错误；出卡不受影响。
      _store = null;
      _lastError = '$e';
      _status = '存储不可用（出卡不受影响）：$e';
    }
    notifyListeners();
  }

  /// 运行期切换数据存储位置（历史账本页的「数据存到服务器」开关）。
  /// [config] 的 baseUrl 留空 = 回到本机存储（SQLite / localStorage）。
  /// 切换后会重新 init：连不上服务器时保持原状并返回错误信息（不丢本地数据）。
  static final http.Client _probeClient = http.Client();

  Future<String?> setRemoteConfig(RemoteStoreConfig config) async {
    final wantRemote = config.enabled;
    final prev = _remote;
    if (wantRemote) {
      // 先探活：远端不可用时不切，避免账本变“存储不可用”。
      // HttpLedgerStore.init() 是空实现，所以这里直接发一次 GET /pets 确认服务器可达；
      // 有 token 时一并验证鉴权（401/403 视为不可用）。
      try {
        final r = await _probeClient
            .get(Uri.parse('${config.baseUrl.replaceAll(RegExp(r'/+$'), '')}/pets'),
                headers: {
                  if (config.token.isNotEmpty) 'Authorization': 'Bearer ${config.token}',
                })
            .timeout(const Duration(seconds: 8));
        if (r.statusCode >= 400) {
          throw StateError('服务器返回 ${r.statusCode}');
        }
      } catch (e) {
        _lastError = '$e';
        notifyListeners();
        return '连接服务器失败：$e';
      }
    }
    // 保留切换前的存储实例：切换失败时原样恢复，本地数据不丢。
    final oldStore = _store;
    try {
      // 先把新配置落盘：init() 在未显式传 baseUrl 时会从磁盘重读配置，
      // 不先写盘会导致「改回本机存储」时 init 又把旧的远端地址读回来。
      await saveRemoteStoreConfig(wantRemote ? config : const RemoteStoreConfig());
      if (wantRemote) {
        _remote = config;
        await init(baseUrl: config.baseUrl, token: config.token);
        // init 失败会置 _store=null 并写 _lastError
      } else {
        _remote = const RemoteStoreConfig();
        await init(sqlitePath: _sqlitePath);
      }
      if (_store == null) {
        // 切换失败：恢复原存储实例与配置（含磁盘配置），返回错误
        _store = oldStore;
        _remote = prev;
        await saveRemoteStoreConfig(prev);
        _status = oldStore == null
            ? '存储不可用（出卡不受影响）：$_lastError'
            : '${oldStore.kind} · 已就绪（切换失败，保持原存储）';
        notifyListeners();
        return _lastError ?? '切换存储失败';
      }
      // 成功：关闭旧存储（新存储已就绪，不影响数据）
      try {
        await oldStore?.close();
      } catch (_) {}
      _lastError = null;
      notifyListeners();
      return null;
    } catch (e) {
      _store = oldStore;
      _remote = prev;
      await saveRemoteStoreConfig(prev);
      notifyListeners();
      return '$e';
    }
  }

  Future<void> saveCard(CardPayload p, {int? petId, required Map<String, dynamic> input}) async {
    final s = _store;
    if (s == null) return;
    try {
      await s.addCard(p, petId: petId, input: input);
      _lastError = null;
    } on LedgerConflictException {
      // 同卡重复生成（同输入同 ts 概率极低；或用户再次回放）——不视为错误
    } catch (e) {
      _lastError = '$e';
    }
    notifyListeners();
  }

  Future<void> addFeedback({
    required String cardId,
    required String observed,
    String? note,
    String? supersedes,
  }) async {
    final s = _store;
    if (s == null) return;
    try {
      await s.addFeedback(
          cardId: cardId, observed: observed, note: note, supersedes: supersedes);
      _lastError = null;
    } catch (e) {
      _lastError = '$e';
    }
    notifyListeners();
  }

  Future<List<Map<String, dynamic>>> listCards({int limit = 200}) async {
    final s = _store;
    if (s == null) return const [];
    try {
      return await s.listCards(limit: limit);
    } catch (e) {
      _lastError = '$e';
      return const [];
    }
  }

  /// 记录参数包版本（param_meta：active 唯一，旧版 superseded）
  Future<void> recordParamVersion(String version, String sha, {String? prev}) async {
    final s = _store;
    if (s == null) return;
    try {
      await s.recordParamVersion(version, sha, prev: prev);
      _lastError = null;
    } catch (e) {
      _lastError = '$e';
    }
    notifyListeners();
  }

  Future<String?> activeParamVersion() async {
    final s = _store;
    if (s == null) return null;
    try {
      return await s.activeParamVersion();
    } catch (e) {
      _lastError = '$e';
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> listPetsLatest() async {
    final s = _store;
    if (s == null) return const [];
    try {
      return await s.listPetsLatest();
    } catch (e) {
      _lastError = '$e';
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> listFeedback(String cardId) async {
    final s = _store;
    if (s == null) return const [];
    try {
      return await s.listFeedback(cardId);
    } catch (e) {
      _lastError = '$e';
      return const [];
    }
  }

  Future<String?> exportJson() async {
    final s = _store;
    if (s == null) return null;
    try {
      return jsonEncode(await s.exportAll());
    } catch (e) {
      _lastError = '$e';
      return null;
    }
  }

  Future<bool> importJson(String json) async {
    final s = _store;
    if (s == null) return false;
    try {
      final data = (jsonDecode(json) as Map).cast<String, dynamic>();
      await s.importAll(data);
      _lastError = null;
      notifyListeners();
      return true;
    } catch (e) {
      _lastError = '$e';
      notifyListeners();
      return false;
    }
  }

  /// 显式异步关闭（测试/退出时用；dispose 里也会尽力关）
  Future<void> close() async {
    try {
      await _store?.close();
    } catch (_) {}
    _store = null;
  }

  @override
  void dispose() {
    _store?.close();
    super.dispose();
  }
}
