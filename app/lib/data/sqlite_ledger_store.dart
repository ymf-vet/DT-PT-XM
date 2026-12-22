// SQLite 实现（sqflite / sqflite_common_ffi）：默认存储后端。
// 实现 LedgerStore 接口；与远端实现（HttpLedgerStore）可互换。

import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show sqfliteFfiInit, databaseFactoryFfi;

import '../core/models.dart';
import 'ledger_store.dart';

const int kDbVersion = 1;

/// 表名
class T {
  static const pet = 'pet';
  static const card = 'card';
  static const feedback = 'feedback';
  static const paramMeta = 'param_meta';
  static const meta = 'meta';
}

Future<Database> openSqliteDb(String path) async {
  // Android / iOS：用原生 sqflite 插件（带 libsqlite3，随插件打包）；
  // 桌面与单元测试：用 sqflite_common_ffi（需要本机 sqlite3）。
  final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  final DatabaseFactory factory;
  if (isMobile) {
    factory = databaseFactory; // 插件在 Android/iOS 自动注册，自带 sqlite3
  } else {
    sqfliteFfiInit();
    factory = databaseFactoryFfi;
  }
  return factory.openDatabase(path,
      options: OpenDatabaseOptions(
        version: kDbVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ));
}

Future<void> _onCreate(Database db, int v) async {
  // pet：档案，rev 递增，旧 rev 不删
  await db.execute('''
    CREATE TABLE pet (
      id        INTEGER NOT NULL,
      rev       INTEGER NOT NULL,
      name      TEXT,
      species   TEXT NOT NULL,
      z_cluster TEXT NOT NULL,
      breed     TEXT,
      weight_kg REAL,
      age_months INTEGER,
      neutered  INTEGER NOT NULL DEFAULT 0,
      conditions TEXT,
      food      TEXT,
      created_at INTEGER NOT NULL,
      PRIMARY KEY (id, rev)
    )''');
  // card：卡，一经生成不可改（append-only）
  await db.execute('''
    CREATE TABLE card (
      id            TEXT PRIMARY KEY,
      ts            INTEGER NOT NULL,
      module        TEXT NOT NULL,
      pet_id        INTEGER,
      input_json    TEXT NOT NULL,
      payload_json  TEXT NOT NULL,
      kernel_version TEXT NOT NULL,
      param_version  TEXT NOT NULL,
      schema_version TEXT NOT NULL,
      input_hash    TEXT NOT NULL,
      payload_hash  TEXT NOT NULL
    )''');
  await db.execute('CREATE INDEX idx_card_ts ON card(ts)');
  await db.execute('CREATE INDEX idx_card_module ON card(module, ts)');
  // feedback：反馈，只增；supersedes 指向旧记录
  await db.execute('''
    CREATE TABLE feedback (
      id         TEXT PRIMARY KEY,
      card_id    TEXT NOT NULL,
      ts         INTEGER NOT NULL,
      observed   TEXT NOT NULL,
      note       TEXT,
      supersedes TEXT
    )''');
  // param_meta：参数包版本
  await db.execute('''
    CREATE TABLE param_meta (
      version    TEXT PRIMARY KEY,
      sha256     TEXT NOT NULL,
      applied_at INTEGER NOT NULL,
      prev_version TEXT,
      status     TEXT NOT NULL DEFAULT 'active'
    )''');
  // meta：KV
  await db.execute('''
    CREATE TABLE meta (
      key    TEXT PRIMARY KEY,
      value  TEXT NOT NULL
    )''');
  await db.insert(T.meta, {'key': 'schema_version', 'value': kSchemaVersion});
  await db.insert(T.meta, {'key': 'kernel_version', 'value': kKernelVersion});
}

Future<void> _onUpgrade(Database db, int oldV, int newV) async {
  // 只增不删列；未来迁移在此追加
}

class SqliteLedgerStore implements LedgerStore {
  final Database db;
  SqliteLedgerStore(this.db);

  @override
  String get kind => 'sqlite';

  @override
  Future<void> init() async {}

  // ── pet ──────────────────────────────────────────────
  Future<int> _nextPetRev(int id) async {
    final rows = await db.query(T.pet,
        columns: ['rev'], where: 'id=?', whereArgs: [id], orderBy: 'rev DESC', limit: 1);
    return rows.isEmpty ? 1 : (rows.first['rev'] as int) + 1;
  }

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
    final pid =
        id ?? ((await db.query(T.pet, columns: ['MAX(id) as m'])).first['m'] as int? ?? 0) + 1;
    final rev = await _nextPetRev(pid);
    await db.insert(T.pet, {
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
    return pid;
  }

  @override
  Future<Map<String, dynamic>?> latestPet(int id) async {
    final rows =
        await db.query(T.pet, where: 'id=?', whereArgs: [id], orderBy: 'rev DESC', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Future<List<Map<String, dynamic>>> listPetsLatest() async {
    final rows = await db.query(T.pet, orderBy: 'id ASC, rev DESC');
    final seen = <int>{};
    final out = <Map<String, dynamic>>[];
    for (final r in rows) {
      final id = r['id'] as int;
      if (seen.add(id)) out.add(r);
    }
    return out;
  }

  // ── card（append-only）────────────────────────────────
  @override
  Future<void> addCard(CardPayload p, {int? petId, required Map<String, dynamic> input}) async {
    try {
      await db.insert(
          T.card,
          {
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
          },
          conflictAlgorithm: ConflictAlgorithm.abort);
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw LedgerConflictException('卡 ${p.cardId} 已存在（账本只增不改）');
      }
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> listCards({int limit = 100}) async {
    return db.query(T.card, orderBy: 'ts DESC', limit: limit);
  }

  @override
  Future<Map<String, dynamic>?> getCard(String id) async {
    final rows = await db.query(T.card, where: 'id=?', whereArgs: [id]);
    return rows.isEmpty ? null : rows.first;
  }

  // ── feedback（append-only，supersedes 链）──────────────
  @override
  Future<void> addFeedback({
    required String cardId,
    required String observed,
    String? note,
    String? supersedes,
    int? now,
  }) async {
    final fbId = 'FB-${DateTime.now().microsecondsSinceEpoch}';
    await db.insert(T.feedback, {
      'id': fbId,
      'card_id': cardId,
      'ts': now ?? DateTime.now().millisecondsSinceEpoch,
      'observed': observed,
      'note': note,
      'supersedes': supersedes,
    });
  }

  @override
  Future<List<Map<String, dynamic>>> listFeedback(String cardId) async {
    return db.query(T.feedback, where: 'card_id=?', whereArgs: [cardId], orderBy: 'ts DESC');
  }

  // ── param_meta ───────────────────────────────────────
  @override
  Future<String?> activeParamVersion() async {
    final rows = await db.query(T.paramMeta,
        where: 'status=?', whereArgs: ['active'], orderBy: 'applied_at DESC', limit: 1);
    return rows.isEmpty ? null : rows.first['version'] as String;
  }

  @override
  Future<void> recordParamVersion(
      String version, String sha, {String? prev, String status = 'active', int? now}) async {
    await db.insert(T.paramMeta, {
      'version': version,
      'sha256': sha,
      'applied_at': now ?? DateTime.now().millisecondsSinceEpoch,
      'prev_version': prev,
      'status': status,
    });
    if (status == 'active' && prev != null) {
      await db.update(T.paramMeta, {'status': 'superseded'},
          where: 'version=? AND version<>?', whereArgs: [prev, version]);
    }
  }

  // ── 导出 / 导入 ──────────────────────────────────────
  @override
  Future<Map<String, dynamic>> exportAll() async {
    return {
      'format': 'yushi-ledger',
      'schema_version': kSchemaVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': {
        T.pet: await db.query(T.pet),
        T.card: await db.query(T.card),
        T.feedback: await db.query(T.feedback),
        T.paramMeta: await db.query(T.paramMeta),
        T.meta: await db.query(T.meta),
      },
    };
  }

  /// 导入：校验 format；card_id 冲突拒绝（不覆盖旧卡，B4）
  @override
  Future<void> importAll(Map<String, dynamic> data) async {
    if (data['format'] != 'yushi-ledger') {
      throw FormatException('不是喻式法账本文件');
    }
    final tables = (data['tables'] as Map).cast<String, dynamic>();
    await db.transaction((tx) async {
      final cards = (tables[T.card] as List?) ?? const [];
      for (final c in cards) {
        final m = (c as Map).cast<String, dynamic>();
        final exists = await tx.query(T.card, where: 'id=?', whereArgs: [m['id']], limit: 1);
        if (exists.isNotEmpty) {
          throw LedgerConflictException('导入冲突：卡 ${m['id']} 已存在（账本只增不改，拒绝覆盖）');
        }
        await tx.insert(T.card, m);
      }
      for (final key in [T.pet, T.feedback, T.paramMeta]) {
        for (final r in (tables[key] as List?) ?? const []) {
          final m = (r as Map).cast<String, dynamic>();
          try {
            await tx.insert(key, m);
          } catch (_) {
            // 已存在则跳过（只增，不覆盖）
          }
        }
      }
    });
  }

  @override
  Future<void> close() async {
    await db.close();
  }
}

/// 兼容旧名字：Ledger 即 SqliteLedgerStore 的构造入口
class Ledger {
  final Database db;
  Ledger(this.db);
  SqliteLedgerStore get store => SqliteLedgerStore(db);
}
