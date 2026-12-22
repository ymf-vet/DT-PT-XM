// Web 端版本检测依赖：浏览器 HTTP + localStorage 缓存。
import '../data/kv_store.dart' show MemoryKvStore;
import '../data/web_kv.dart' show createWebKvStore;
import 'app_version.dart';
import 'prod_web.dart' show WebFetcher;
import 'update.dart' show Fetcher;

Fetcher createReleaseFetcher() => WebFetcher();

bool get isFlutterTest => false;

class BrowserAppVersionCache implements AppVersionCache {
  static const String _key = 'yushi_app_last_version_check';
  final dynamic _kv = createWebKvStore() ?? MemoryKvStore();

  @override
  Future<String?> read() async => _kv.getString(_key) as String?;

  @override
  Future<void> write(String value) async {
    (_kv as dynamic).setString(_key, value);
  }
}

AppVersionCache createAppVersionCache() => BrowserAppVersionCache();
