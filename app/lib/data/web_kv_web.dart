// Web 平台：真实浏览器 localStorage 适配（package:web；仅 web 编译时导入）。
// ignore_for_file: avoid_web_libraries_in_flutter
import 'package:web/web.dart' as web;

import 'kv_store.dart';

class _BrowserKvStore implements KvStore {
  @override
  String get kind => 'browser-localstorage';
  @override
  String? getString(String key) => web.window.localStorage.getItem(key);
  @override
  void setString(String key, String value) => web.window.localStorage.setItem(key, value);
  @override
  void remove(String key) => web.window.localStorage.removeItem(key);
  @override
  List<String> keys(String prefix) {
    final out = <String>[];
    final n = web.window.localStorage.length;
    for (var i = 0; i < n; i++) {
      final k = web.window.localStorage.key(i);
      if (k != null && k.startsWith(prefix)) out.add(k);
    }
    out.sort();
    return out;
  }
}

KvStore? createWebKvStore() => _BrowserKvStore();
