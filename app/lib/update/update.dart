// 更新模块（v0.3 §8）
// A 通道：参数包（manifest + sha256 + Ed25519 验签 + 原子切换 + 回滚）
// B 通道：程序本体（各平台分发入口；iOS 不做二进制热更）
// 纯可注入依赖：fetcher / verifier / storage 均接口化，便于单测无网络跑。

import 'dart:convert';
import 'dart:typed_data';

/// manifest.json 结构（服务端静态文件）
class UpdateManifest {
  final String channel; // A
  final String version;
  final int schemaVersion;
  final String sha256; // 包内容 sha256 hex
  final String signature; // Ed25519(base64) over sha256 字节 + version
  final String url;
  final String minAppVersion;
  final String? notes;

  const UpdateManifest({
    required this.channel,
    required this.version,
    required this.schemaVersion,
    required this.sha256,
    required this.signature,
    required this.url,
    required this.minAppVersion,
    this.notes,
  });

  factory UpdateManifest.fromJson(Map<String, dynamic> j) => UpdateManifest(
        channel: j['channel'] as String,
        version: j['version'] as String,
        schemaVersion: (j['schema_version'] as num).toInt(),
        sha256: j['sha256'] as String,
        signature: j['signature'] as String,
        url: j['url'] as String,
        minAppVersion: j['min_app_version'] as String,
        notes: j['notes'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'channel': channel,
        'version': version,
        'schema_version': schemaVersion,
        'sha256': sha256,
        'signature': signature,
        'url': url,
        'min_app_version': minAppVersion,
        if (notes != null) 'notes': notes,
      };
}

/// 依赖接口
abstract class Fetcher {
  Future<String> fetchText(String url);
  Future<Uint8List> fetchBytes(String url);
}

abstract class Verifier {
  /// verify(message, signatureBase64, publicKeyBase64) → bool
  Future<bool> verify(Uint8List message, String signatureB64, String publicKeyB64);
}

abstract class ParamStore {
  Future<String?> activeVersion();
  /// 原子切换：写入新版本后切换 active，旧版本保留可回滚
  Future<void> apply(String version, Uint8List content, String sha, {String? prev});
  Future<void> rollback(String toVersion);
  Future<Uint8List?> read(String version);
}

enum UpdateStatus { upToDate, updated, failed, skipped }

class UpdateResult {
  final UpdateStatus status;
  final String? version;
  final String message;
  const UpdateResult(this.status, this.message, {this.version});
}

/// 版本比较：支持 "0.3.1" 与 "pt-0.3.1" 两种写法（取数字段）；返回 a>b → 1
List<int> _verNums(String v) {
  final m = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(v);
  if (m == null) return const [0, 0, 0];
  return [int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!)];
}

int compareVersion(String a, String b) {
  final pa = _verNums(a);
  final pb = _verNums(b);
  for (var i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i] > pb[i] ? 1 : -1;
  }
  return 0;
}

/// A 通道主流程（七步，见 00_设计总纲 §8.2）
Future<UpdateResult> checkParamUpdate({
  required String manifestUrl,
  required String currentVersion, // 当前参数包版本
  required String appVersion, // 当前 App 版本
  required Fetcher fetcher,
  required Verifier verifier,
  required ParamStore store,
  required String publicKeyB64,
  required Future<String> Function(Uint8List bytes) sha256Hex,
  bool offline = false,
}) async {
  if (offline) {
    return const UpdateResult(UpdateStatus.skipped, '离线模式：已跳过更新检查');
  }
  try {
    // 1. 拉 manifest
    final raw = await fetcher.fetchText(manifestUrl);
    final m = UpdateManifest.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());

    // 2. 版本门槛
    if (compareVersion(m.version, currentVersion) <= 0) {
      return UpdateResult(UpdateStatus.upToDate, '已是最新参数包', version: currentVersion);
    }
    if (compareVersion(appVersion, m.minAppVersion) < 0) {
      return UpdateResult(UpdateStatus.failed,
          '需要先升级 App 到 ${m.minAppVersion}（当前 $appVersion）才能使用新参数包');
    }
    if (m.schemaVersion < kParamSchemaVersionMin || m.schemaVersion > kParamSchemaVersion) {
      return UpdateResult(UpdateStatus.failed,
          '更新协议 schema ${m.schemaVersion} 不在支持范围（$kParamSchemaVersionMin–$kParamSchemaVersion），拒绝应用');
    }

    // 3. 下载
    final bytes = await fetcher.fetchBytes(m.url);

    // 4. sha256 校验（内容 + manifest 声明一致）
    final gotSha = await sha256Hex(bytes);
    if (gotSha != m.sha256) {
      return const UpdateResult(UpdateStatus.failed, 'sha256 校验失败：包内容被改动或下载不完整，已丢弃');
    }

    // 5. Ed25519 验签（签的是 "sha256:version" 的字节）
    final msg = Uint8List.fromList(utf8.encode('${m.sha256}:${m.version}'));
    final ok = await verifier.verify(msg, m.signature, publicKeyB64);
    if (!ok) {
      return const UpdateResult(UpdateStatus.failed, '签名校验失败：manifest 非官方签发，拒绝安装');
    }

    // 6. 原子切换（store 实现：写新版本 → 切 active；失败回滚由 store 保证）
    final prev = await store.activeVersion() ?? currentVersion;
    await store.apply(m.version, bytes, gotSha, prev: prev);

    return UpdateResult(UpdateStatus.updated, '参数包已更新到 ${m.version}', version: m.version);
  } catch (e) {
    // 7. 任何异常：不切换，旧版继续可用
    return UpdateResult(UpdateStatus.failed, '更新失败：$e（旧版本继续可用）');
  }
}

/// B 通道：按平台给出分发方式
enum AppPlatform { android, ios, harmony, web }

class AppUpdateInfo {
  final AppPlatform platform;
  final String action; // 说明
  final String? url; // 跳转/下载地址
  const AppUpdateInfo(this.platform, this.action, {this.url});
}

AppUpdateInfo appUpdateChannel(AppPlatform p, String latestVersion) {
  switch (p) {
    case AppPlatform.android:
      return AppUpdateInfo(p, '应用内下载 APK 并校验签名后安装（或跳转应用商店）',
          url: 'apk:$latestVersion');
    case AppPlatform.ios:
      return AppUpdateInfo(p, '跳转 App Store 更新（iOS 不做二进制热更）',
          url: 'appstore://');
    case AppPlatform.harmony:
      return AppUpdateInfo(p, '跳转华为应用市场更新', url: 'appgallery://');
    case AppPlatform.web:
      return AppUpdateInfo(p, '刷新即新（静态资源带 hash 可缓存；参数包走 A 通道）',
          url: 'web:$latestVersion');
  }
}

/// A 通道 manifest / 参数包协议 schema 版本（与 00_设计总纲 §4 对齐）。
/// 2 = 包内含 kb（四册）；1 = 旧三册包，仍可读但不含知识库热更。
/// 高于当前版本拒绝应用；低于最低版本亦拒绝，防止旧端无法识别新字段。
const int kParamSchemaVersion = 2;
const int kParamSchemaVersionMin = 1;
