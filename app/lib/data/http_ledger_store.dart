// 远端实现（REST）：后端可以是 PostgreSQL / MySQL / MariaDB。
// 与 SqliteLedgerStore 实现同一接口 LedgerStore，切换只换构造注入。
//
// REST 契约（后端需实现，见 docs/03_远端存储接口.md）：
//   GET  {base}/pets                       → [{id,rev,...}]（每只宠物取最新 rev）
//   POST {base}/pets                       → {id,rev,...}  body: {species,z_cluster,...}
//   GET  {base}/pets/{id}/latest           → {..} | 404
//   POST {base}/cards                      → 201；409 表示同 id 冲突（LedgerConflictException）
//   GET  {base}/cards?limit=N              → [card...]
//   GET  {base}/cards/{id}                 → {..} | 404
//   POST {base}/feedback                   → 201
//   GET  {base}/feedback?card_id=...       → [feedback...]
//   GET  {base}/param_meta/active          → {version} | 404
//   POST {base}/param_meta                 → 201  body: {version,sha256,prev_version,status}
//   GET  {base}/export                     → yushi-ledger JSON
//   POST {base}/import                     → 200 | 409（冲突）
//
// 鉴权：可选 Bearer token（[token] 非空时带 Authorization 头）。

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/models.dart';
import 'ledger_store.dart';
import 'sqlite_ledger_store.dart' show T;

class HttpLedgerStore implements LedgerStore {
  final String baseUrl;
  final http.Client _client;
  final String? token;
  final Duration timeout;

  HttpLedgerStore(this.baseUrl,
      {http.Client? client, this.token, this.timeout = const Duration(seconds: 10)})
      : _client = client ?? http.Client();

  @override
  String get kind => 'http';

  @override
  Future<void> init() async {}

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  Uri _u(String path, [Map<String, String>? q]) =>
      Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path')
          .replace(queryParameters: q);

  Future<dynamic> _get(String path, [Map<String, String>? q]) async {
    final r = await _client.get(_u(path, q), headers: _headers).timeout(timeout);
    if (r.statusCode == 404) return null;
    if (r.statusCode >= 400) {
      throw StateError('远端存储错误 ${r.statusCode}：${r.body}');
    }
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<dynamic> _post(String path, Object body) async {
    final r = await _client
        .post(_u(path), headers: _headers, body: jsonEncode(body))
        .timeout(timeout);
    if (r.statusCode == 409) {
      throw LedgerConflictException('远端冲突：$path 已存在（${r.body}）');
    }
    if (r.statusCode >= 400) {
      throw StateError('远端存储错误 ${r.statusCode}：${r.body}');
    }
    if (r.bodyBytes.isEmpty) return null;
    return jsonDecode(utf8.decode(r.bodyBytes));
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
    final r = await _post('/pets', {
      if (id != null) 'id': id,
      'species': species,
      'z_cluster': zCluster,
      'name': name,
      'breed': breed,
      'weight_kg': weightKg,
      'age_months': ageMonths,
      'neutered': neutered,
      'conditions': conditions,
      'food': food,
      'created_at': now ?? DateTime.now().millisecondsSinceEpoch,
    });
    return (r as Map)['id'] as int;
  }

  @override
  Future<Map<String, dynamic>?> latestPet(int id) async {
    final r = await _get('/pets/$id/latest');
    return r == null ? null : (r as Map).cast<String, dynamic>();
  }

  @override
  Future<List<Map<String, dynamic>>> listPetsLatest() async {
    final r = await _get('/pets');
    return ((r as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  // ── card ─────────────────────────────────────────────
  @override
  Future<void> addCard(CardPayload p, {int? petId, required Map<String, dynamic> input}) async {
    await _post('/cards', {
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
    });
  }

  @override
  Future<List<Map<String, dynamic>>> listCards({int limit = 100}) async {
    final r = await _get('/cards', {'limit': '$limit'});
    return ((r as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  @override
  Future<Map<String, dynamic>?> getCard(String id) async {
    final r = await _get('/cards/$id');
    return r == null ? null : (r as Map).cast<String, dynamic>();
  }

  // ── feedback ─────────────────────────────────────────
  @override
  Future<void> addFeedback({
    required String cardId,
    required String observed,
    String? note,
    String? supersedes,
    int? now,
  }) async {
    await _post('/feedback', {
      'id': 'FB-${DateTime.now().microsecondsSinceEpoch}',
      'card_id': cardId,
      'ts': now ?? DateTime.now().millisecondsSinceEpoch,
      'observed': observed,
      'note': note,
      'supersedes': supersedes,
    });
  }

  @override
  Future<List<Map<String, dynamic>>> listFeedback(String cardId) async {
    final r = await _get('/feedback', {'card_id': cardId});
    return ((r as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  // ── param_meta ───────────────────────────────────────
  @override
  Future<String?> activeParamVersion() async {
    final r = await _get('/param_meta/active');
    return r == null ? null : (r as Map)['version'] as String?;
  }

  @override
  Future<void> recordParamVersion(
      String version, String sha, {String? prev, String status = 'active', int? now}) async {
    await _post('/param_meta', {
      'version': version,
      'sha256': sha,
      'applied_at': now ?? DateTime.now().millisecondsSinceEpoch,
      'prev_version': prev,
      'status': status,
    });
  }

  // ── 导出 / 导入 ──────────────────────────────────────
  @override
  Future<Map<String, dynamic>> exportAll() async {
    final r = await _get('/export');
    return (r as Map).cast<String, dynamic>();
  }

  @override
  Future<void> importAll(Map<String, dynamic> data) async {
    if (data['format'] != 'yushi-ledger') {
      throw FormatException('不是喻式法账本文件');
    }
    await _post('/import', data);
  }

  @override
  Future<void> close() async {
    _client.close();
  }
}

/// 占位引用，避免 analyzer 对 T 的未使用告警
const String kTableCard = T.card;
