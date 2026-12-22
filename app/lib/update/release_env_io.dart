// IO 端（Android / iOS / 桌面）版本检测依赖：HTTP + 文件缓存。
import 'dart:io';
import 'package:path_provider/path_provider.dart';

import 'app_version.dart';
import 'prod.dart' show HttpFetcher;
import 'update.dart' show Fetcher;

Fetcher createReleaseFetcher() => HttpFetcher();

/// flutter test 里没有平台通道，自动检测必须跳过（否则 widget 测试会联网）。
bool get isFlutterTest => Platform.environment['FLUTTER_TEST'] == 'true';

/// 上次检测时间写在参数包同目录，重启后仍保留；读写失败静默降级。
class FileAppVersionCache implements AppVersionCache {
  static const String _fileName = 'app_version_check.txt';

  Future<File?> _file() async {
    try {
      final docs = await getApplicationDocumentsDirectory().timeout(const Duration(seconds: 3));
      final dir = Directory('${docs.path}${Platform.pathSeparator}yushi_params');
      return File('${dir.path}${Platform.pathSeparator}$_fileName');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> read() async {
    final f = await _file();
    if (f == null || !f.existsSync()) return null;
    try {
      return f.readAsStringSync().trim();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String value) async {
    final f = await _file();
    if (f == null) return;
    try {
      if (!f.parent.existsSync()) await f.parent.create(recursive: true);
      await f.writeAsString(value);
    } catch (_) {
      // 缓存失败不影响本次检测
    }
  }
}

AppVersionCache createAppVersionCache() => FileAppVersionCache();
