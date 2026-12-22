// StoreFactory：决定用哪个 LedgerStore 实现（SQLite 默认 / 远端 HTTP）。
// 切换只改这里（或 --dart-define=YUSHI_STORE_BASE=http://...）；业务与 UI 代码零改动。
//
// 注：本文件不 import dart:io，避免 Web 构建被文件系统库打断；
// 移动端 SQLite 的打开放在 createLedgerStore 内（移动端平台可用 sqflite_common_ffi）。

import 'ledger_store.dart';
import 'sqlite_ledger_store.dart';
import 'http_ledger_store.dart';

const String kStoreBaseUrl = String.fromEnvironment('YUSHI_STORE_BASE', defaultValue: '');
const String kStoreToken = String.fromEnvironment('YUSHI_STORE_TOKEN', defaultValue: '');

/// 异步工厂：返回已 init 好的 store（移动端 SQLite，或远端 HTTP）。
/// [baseUrl] 非空 → HttpLedgerStore（后端可接 PostgreSQL / MySQL / MariaDB）；
/// 否则 → SqliteLedgerStore（本地文件）。
Future<LedgerStore> createLedgerStore({
  String? baseUrl,
  String? token,
  String? sqlitePath,
}) async {
  final base = baseUrl ?? kStoreBaseUrl;
  if (base.isNotEmpty) {
    final s = HttpLedgerStore(base, token: token ?? kStoreToken);
    await s.init();
    return s;
  }
  final db = await openSqliteDb(sqlitePath ?? 'yushi_ledger.db');
  final s = SqliteLedgerStore(db);
  await s.init();
  return s;
}
