// 数据层抽象接口：以后端存储无关的方式定义账本操作。
//
// 现在默认实现：SqliteLedgerStore（端上 SQLite，零运维、离线可用）。
// 将来高并发/多端同步时，换成 HttpLedgerStore（REST 后端可接 PostgreSQL / MySQL / MariaDB），
// 业务与 UI 代码零改动（只换 StoreFactory 的注入）。
//
// 语义纪律（B4，所有实现都必须遵守）：
//   - pet：只增（rev 递增，旧 rev 不删）
//   - card：只增，同 id 二次写入抛 LedgerConflictException
//   - feedback：只增，supersedes 可空
//   - param_meta：只增；新版本 active，旧版本标 superseded

import '../core/models.dart';

/// 冲突异常（同 id 重复写入 / 导入冲突）
class LedgerConflictException implements Exception {
  final String message;
  LedgerConflictException(this.message);
  @override
  String toString() => 'LedgerConflictException: $message';
}

/// 账本存储接口 —— 所有存储后端（SQLite / 远端 REST）都实现它
abstract class LedgerStore {
  /// 存储类型标识：'sqlite' | 'http'
  String get kind;

  Future<void> init();

  // ── pet ──────────────────────────────────────────────
  Future<int> addPet({
    required String species,
    required String zCluster,
    String? name,
    String? breed,
    double? weightKg,
    int? ageMonths,
    bool neutered,
    String? conditions,
    String? food,
    int? id,
    int? now,
  });
  Future<Map<String, dynamic>?> latestPet(int id);
  Future<List<Map<String, dynamic>>> listPetsLatest();

  // ── card（只增）──────────────────────────────────────
  Future<void> addCard(CardPayload p, {int? petId, required Map<String, dynamic> input});
  Future<List<Map<String, dynamic>>> listCards({int limit});
  Future<Map<String, dynamic>?> getCard(String id);

  // ── feedback（只增）──────────────────────────────────
  Future<void> addFeedback({
    required String cardId,
    required String observed,
    String? note,
    String? supersedes,
    int? now,
  });
  Future<List<Map<String, dynamic>>> listFeedback(String cardId);

  // ── param_meta ───────────────────────────────────────
  Future<String?> activeParamVersion();
  Future<void> recordParamVersion(
    String version,
    String sha, {
    String? prev,
    String status,
    int? now,
  });

  // ── 导出 / 导入 ──────────────────────────────────────
  Future<Map<String, dynamic>> exportAll();
  Future<void> importAll(Map<String, dynamic> data);

  Future<void> close();
}
