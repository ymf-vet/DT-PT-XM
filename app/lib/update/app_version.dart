// 新版本自动检测（B 通道：不热更程序本体，只提示去发布页下载）。
// 纯逻辑 + 可注入 Fetcher：测试无需联网；平台适配见 release_env*.dart。
// 数据源默认是 GitHub Releases latest（公开仓库），构建期可用
// --dart-define=YUSHI_APP_RELEASE_URL=<静态 JSON / Releases API> 覆盖。

import 'dart:convert';

import 'update.dart' show Fetcher, compareVersion;
import 'update_check.dart' show kAppVersion;

/// 默认检测地址：公开仓库的最新 Release。
const String kDefaultAppReleaseUrl =
    'https://api.github.com/repos/ymf-vet/DT-PT-XM/releases/latest';

/// 构建期覆盖：静态 JSON（单对象）或 GitHub Releases API（数组）均可。
const String kAppReleaseUrl = String.fromEnvironment(
  'YUSHI_APP_RELEASE_URL',
  defaultValue: kDefaultAppReleaseUrl,
);

/// 启动时自动检测开关（默认开；可用 --dart-define=YUSHI_AUTO_VERSION_CHECK=false 关）。
const bool kAutoVersionCheck = bool.fromEnvironment(
  'YUSHI_AUTO_VERSION_CHECK',
  defaultValue: true,
);

/// 默认 24 小时检查一次，避免每次启动都打接口。
const Duration kVersionCheckInterval = Duration(hours: 24);

enum AppUpdateStatus { upToDate, newVersion, skipped, failed }

class AppUpdateResult {
  final AppUpdateStatus status;
  final String message;
  final String? version;
  final String? url;
  final String? notes;

  const AppUpdateResult(
    this.status,
    this.message, {
    this.version,
    this.url,
    this.notes,
  });
}

/// 一条发布信息：兼容 GitHub Releases（tag_name/html_url/body）
/// 与静态 JSON（version/url/notes）。
class AppReleaseInfo {
  final String version;
  final String? url;
  final String? notes;
  final bool prerelease;

  const AppReleaseInfo({
    required this.version,
    this.url,
    this.notes,
    this.prerelease = false,
  });

  factory AppReleaseInfo.fromJson(Map<String, dynamic> j) {
    final raw = (j['version'] ?? j['tag_name'] ?? j['name'] ?? '').toString();
    // GitHub tag 常带前缀 v / pt-；界面只展示纯版本号。
    final m = RegExp(r'\d+\.\d+\.\d+').firstMatch(raw);
    return AppReleaseInfo(
      version: m?.group(0) ?? raw,
      url: (j['url'] ?? j['html_url'] ?? j['browser_download_url'])?.toString(),
      notes: (j['notes'] ?? j['body'])?.toString(),
      prerelease: j['prerelease'] == true,
    );
  }
}

/// 检测一次新版本；任何网络/解析失败都返回 failed，不抛给界面。
class AppVersionChecker {
  final Fetcher fetcher;
  final String url;
  final String currentVersion;

  const AppVersionChecker({
    required this.fetcher,
    required this.url,
    this.currentVersion = kAppVersion,
  });

  Future<AppUpdateResult> check() async {
    if (url.trim().isEmpty) {
      return const AppUpdateResult(AppUpdateStatus.skipped, '未配置版本检测地址');
    }
    try {
      final decoded = jsonDecode(await fetcher.fetchText(url));
      Map<String, dynamic> j;
      if (decoded is List) {
        if (decoded.isEmpty) {
          return const AppUpdateResult(AppUpdateStatus.skipped, '暂无已发布版本');
        }
        j = (decoded.first as Map).cast<String, dynamic>();
      } else if (decoded is Map) {
        j = decoded.cast<String, dynamic>();
      } else {
        return const AppUpdateResult(AppUpdateStatus.failed, '版本信息格式无法识别');
      }
      // GitHub 404 等错误响应：{"message": "Not Found"}
      if (j.containsKey('message') &&
          !j.containsKey('version') &&
          !j.containsKey('tag_name')) {
        return AppUpdateResult(AppUpdateStatus.failed, '版本服务返回：${j['message']}');
      }
      final info = AppReleaseInfo.fromJson(j);
      if (info.version.isEmpty) {
        return const AppUpdateResult(AppUpdateStatus.failed, '版本信息缺少版本号');
      }
      if (info.prerelease) {
        return const AppUpdateResult(AppUpdateStatus.skipped, '最新为预发布版本，跳过提示');
      }
      if (compareVersion(info.version, currentVersion) <= 0) {
        return AppUpdateResult(AppUpdateStatus.upToDate,
            '已是最新版本（$currentVersion）', version: info.version);
      }
      return AppUpdateResult(
        AppUpdateStatus.newVersion,
        '发现新版本 ${info.version}',
        version: info.version,
        url: info.url,
        notes: info.notes,
      );
    } catch (e) {
      return AppUpdateResult(AppUpdateStatus.failed, '版本检测失败：${e.toString()}');
    }
  }
}

/// 上次检测时间缓存（抽象；实现见 release_env*.dart，测试用 MemoryAppVersionCache）。
abstract class AppVersionCache {
  Future<String?> read();
  Future<void> write(String value);
}

class MemoryAppVersionCache implements AppVersionCache {
  String? _value;
  MemoryAppVersionCache([this._value]);
  @override
  Future<String?> read() async => _value;
  @override
  Future<void> write(String value) async => _value = value;
}

/// 节流闸门：距上次检测不足 interval 时跳过。
class AppVersionGate {
  final AppVersionCache cache;
  final Duration interval;

  const AppVersionGate({required this.cache, this.interval = kVersionCheckInterval});

  Future<bool> shouldCheck(DateTime now) async {
    final raw = await cache.read();
    if (raw == null || raw.isEmpty) return true;
    final last = DateTime.tryParse(raw);
    if (last == null) return true;
    return now.difference(last) >= interval;
  }

  Future<void> markChecked(DateTime now) => cache.write(now.toIso8601String());
}
