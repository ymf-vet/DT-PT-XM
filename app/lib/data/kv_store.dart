// 键值存储抽象：纯 Dart（无浏览器/平台依赖），供 LocalStorageLedgerStore 复用。
// 生产：浏览器 localStorage（app 层注入一个适配器）；测试：MemoryKvStore。
// 浏览器适配器见 lib/data/web_kv_stub.dart / web_kv_web.dart（条件导入，不污染 VM）。

import 'dart:convert';

abstract class KvStore {
  String get kind;
  String? getString(String key);
  void setString(String key, String value);
  void remove(String key);
  List<String> keys(String prefix);
}

class MemoryKvStore implements KvStore {
  final Map<String, String> _m = {};
  @override
  String get kind => 'memory';
  @override
  String? getString(String key) => _m[key];
  @override
  void setString(String key, String value) => _m[key] = value;
  @override
  void remove(String key) => _m.remove(key);
  @override
  List<String> keys(String prefix) =>
      _m.keys.where((k) => k.startsWith(prefix)).toList()..sort();
}

/// JSON 读写小工具
String kvJson(Object? v) => jsonEncode(v);
dynamic kvDecode(String? s) => s == null ? null : jsonDecode(s);
