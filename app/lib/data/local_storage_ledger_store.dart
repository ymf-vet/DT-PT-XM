// LocalStorageLedgerStore：浏览器端本地账本实现（走 KvStore 抽象，VM 测试用 MemoryKvStore）。
// 与 SqliteLedgerStore / HttpLedgerStore 同语义：
//   - pet 只增（rev 递增）；card 只增（同 id 冲突 → LedgerConflictException）
//   - feedback 只增；param_meta 新版本 active、旧版 superseded
//   - exportAll/importAll 走 yushi-ledger JSON 格式，三实现可互导
//
// 存储布局（KvStore）：
//   yushi:pet:<id>        → JSON  [rev1, rev2, ...]（数组，只追加）
//   yushi:card:<id>       → JSON  {id, ts, module, ...}
//   yushi:feedback:<id>   → JSON  {id, card_id, ts, observed, note, supersedes}
//   yushi:param:<version> → JSON  {version, sha256, applied_at, prev_version, status}
//   yushi:meta:<key>      → 原样字符串

import 'dart:convert';

import '../core/models.dart';
import 'kv_store.dart';
import 'ledger_store.dart';

class LocalStorageLedgerStore implements LedgerStore {
  static const _p = 'yushi:';
  static int _fbSeq = 0;
  final KvStore kv;
  LocalStorageLedgerStore(this.kv);

  @override
  String get kind => 'localstorage(${kv.kind})';

  @override
  Future<void> init() async {}

  List<Map<String, dynamic>> _parseList(String? s) {
    if (s == null) return [];
    final d = jsonDecode(s);
    return (d as List).map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  Map<String, dynamic>? _parseMap(String? s) {
    if (s == null) return null;
    return (jsonDecode(s) as Map).cast<String, dynamic>();
  }

  // ── pet ──────────────────────────────────────────────
  @override
  Future<int> addPet({
    required String species,
    required String zCluster,
    String? name,
    String? breed,
    double? weightKg,
    int? ageMonths,
    bool neutered = false,
    String? conditions,
    String? food,
    int? id,
    int? now,
  }) async {
    final ids = kv
        .keys('${_p}pet:')
        .map((k) => int.tryParse(k.substring(('${_p}pet:').length)) ?? 0)
        .toList();
    final pid = id ?? ((ids.isEmpty ? 0 : ids.reduce((a, b) => a > b ? a : b)) + 1);
    final key = '${_p}pet:$pid';
    final list = _parseList(kv.getString(key));
    final rev = list.isEmpty ? 1 : ((list.last['rev'] as num).toInt()) + 1;
    list.add({
      'id': pid,
      'rev': rev,
      'name': name,
      'species': species,
      'z_cluster': zCluster,
      'breed': breed,
      'weight_kg': weightKg,
      'age_months': ageMonths,
      'neutered': neutered ? 1 : 0,
      'conditions': conditions,
      'food': food,
      'created_at': now ?? DateTime.now().millisecondsSinceEpoch,
    });
    kv.setString(key, jsonEncode(list));
    return pid;
  }

  @override
  Future<Map<String, dynamic>?> latestPet(int id) async {
    final list = _parseList(kv.getString('${_p}pet:$id'));
    return list.isEmpty ? null : list.last;
  }

  @override
  Future<List<Map<String, dynamic>>> listPetsLatest() async {
    final out = <Map<String, dynamic>>[];
    for (final k in kv.keys('${_p}pet:')) {
      final list = _parseList(kv.getString(k));
      if (list.isNotEmpty) out.add(list.last);
    }
    out.sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
    return out;
  }

  // ── card（只增）──────────────────────────────────────
  @override
  Future<void> addCard(CardPayload p, {int? petId, required Map<String, dynamic> input}) async {
    final key = '${_p}card:${p.cardId}';
    if (kv.getString(key) != null) {
      throw LedgerConflictException('卡 ${p.cardId} 已存在（账本只增不改）');
    }
    kv.setString(
        key,
        jsonEncode({
          'id': p.cardId,
          'ts': p.ts,
          'module': p.module,
          'pet_id': petId,
          'input_json': jsonEncode(input),
          'payload_json': jsonEncode(p.toJson()),
          'kernel_version': p.kernelVersion,
          'param_version': p.paramVersion,
          'schema_version': p.schemaVersion,
          'input_hash': p.inputHash,
          'payload_hash': p.payloadHash,
        }));
  }

  @override
  Future<List<Map<String, dynamic>>> listCards({int limit = 100}) async {
    final out = <Map<String, dynamic>>[];
    for (final k in kv.keys('${_p}card:')) {
      final m = _parseMap(kv.getString(k));
      if (m != null) out.add(m);
    }
    out.sort((a, b) => ((b['ts'] as num).toInt()).compareTo((a['ts'] as num).toInt()));
    return out.take(limit).toList();
  }

  @override
  Future<Map<String, dynamic>?> getCard(String id) async => _parseMap(kv.getString('${_p}card:$id'));

  // ── feedback（只增）──────────────────────────────────
  @override
  Future<void> addFeedback({
    required String cardId,
    required String observed,
    String? note,
    String? supersedes,
    int? now,
  }) async {
    // 同毫秒连续调用会撞微秒 → 追加本 store 的序号保证唯一
    final id = 'FB-${DateTime.now().microsecondsSinceEpoch}-${_fbSeq++}';
    kv.setString(
        '${_p}feedback:$id',
        jsonEncode({
          'id': id,
          'card_id': cardId,
          'ts': now ?? DateTime.now().millisecondsSinceEpoch,
          'observed': observed,
          'note': note,
          'supersedes': supersedes,
        }));
  }

  @override
  Future<List<Map<String, dynamic>>> listFeedback(String cardId) async {
    final out = <Map<String, dynamic>>[];
    for (final k in kv.keys('${_p}feedback:')) {
      final m = _parseMap(kv.getString(k));
      if (m != null && m['card_id'] == cardId) out.add(m);
    }
    out.sort((a, b) => ((b['ts'] as num).toInt()).compareTo((a['ts'] as num).toInt()));
    return out;
  }

  // ── param_meta ───────────────────────────────────────
  @override
  Future<String?> activeParamVersion() async {
    for (final k in kv.keys('${_p}param:')) {
      final m = _parseMap(kv.getString(k));
      if (m != null && m['status'] == 'active') return m['version'] as String?;
    }
    return null;
  }

  @override
  Future<void> recordParamVersion(
      String version, String sha, {String? prev, String status = 'active', int? now}) async {
    kv.setString(
        '${_p}param:$version',
        jsonEncode({
          'version': version,
          'sha256': sha,
          'applied_at': now ?? DateTime.now().millisecondsSinceEpoch,
          'prev_version': prev,
          'status': status,
        }));
    if (status == 'active') {
      for (final k in kv.keys('${_p}param:')) {
        final m = _parseMap(kv.getString(k));
        if (m != null && m['version'] != version && m['status'] == 'active') {
          m['status'] = 'superseded';
          kv.setString(k, jsonEncode(m));
        }
      }
    }
  }

  // ── 导出 / 导入（与 SQLite / HTTP 同格式）────────────
  @override
  Future<Map<String, dynamic>> exportAll() async {
    final pet = <Map<String, dynamic>>[];
    for (final k in kv.keys('${_p}pet:')) {
      pet.addAll(_parseList(kv.getString(k)));
    }
    final card = <Map<String, dynamic>>[];
    for (final k in kv.keys('${_p}card:')) {
      final m = _parseMap(kv.getString(k));
      if (m != null) card.add(m);
    }
    final fb = <Map<String, dynamic>>[];
    for (final k in kv.keys('${_p}feedback:')) {
      final m = _parseMap(kv.getString(k));
      if (m != null) fb.add(m);
    }
    final pm = <Map<String, dynamic>>[];
    for (final k in kv.keys('${_p}param:')) {
      final m = _parseMap(kv.getString(k));
      if (m != null) pm.add(m);
    }
    final meta = <Map<String, dynamic>>[];
    for (final k in kv.keys('${_p}meta:')) {
      meta.add({'key': k.substring(('${_p}meta:').length), 'value': kv.getString(k)});
    }
    return {
      'format': 'yushi-ledger',
      'schema_version': kSchemaVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': {
        'pet': pet,
        'card': card,
        'feedback': fb,
        'param_meta': pm,
        'meta': meta,
      },
    };
  }

  @override
  Future<void> importAll(Map<String, dynamic> data) async {
    if (data['format'] != 'yushi-ledger') {
      throw FormatException('不是喻式法账本文件');
    }
    final tables = (data['tables'] as Map).cast<String, dynamic>();
    final cards = (tables['card'] as List?) ?? const [];
    for (final c in cards) {
      final m = (c as Map).cast<String, dynamic>();
      if (kv.getString('${_p}card:${m['id']}') != null) {
        throw LedgerConflictException('导入冲突：卡 ${m['id']} 已存在（账本只增不改，拒绝覆盖）');
      }
      kv.setString('${_p}card:${m['id']}', jsonEncode(m));
    }
    for (final r in (tables['pet'] as List?) ?? const []) {
      final m = (r as Map).cast<String, dynamic>();
      final key = '${_p}pet:${m['id']}';
      final list = _parseList(kv.getString(key));
      if (!list.any((e) => (e['rev'] as num) == (m['rev'] as num))) list.add(m);
      kv.setString(key, jsonEncode(list));
    }
    for (final r in (tables['feedback'] as List?) ?? const []) {
      final m = (r as Map).cast<String, dynamic>();
      final key = '${_p}feedback:${m['id']}';
      if (kv.getString(key) == null) kv.setString(key, jsonEncode(m));
    }
    for (final r in (tables['param_meta'] as List?) ?? const []) {
      final m = (r as Map).cast<String, dynamic>();
      final key = '${_p}param:${m['version']}';
      if (kv.getString(key) == null) kv.setString(key, jsonEncode(m));
    }
  }

  @override
  Future<void> close() async {}
}
