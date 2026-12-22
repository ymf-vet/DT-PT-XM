// 检查更新封装：把生产件（HttpFetcher / Ed25519Verifier / DirectoryParamStore）
// 与 update.dart 的七步流程接起来，供界面"检查更新"按钮调用。
// 配置走构建期注入（--dart-define）：
//   YUSHI_UPDATE_MANIFEST = https://.../manifest.json
//   YUSHI_UPDATE_PUBKEY   = base64(Ed25519 公钥)
//   （参数包存放目录由调用方传 storeDir；移动端用 path_provider 的文档目录）

import 'dart:io';

import 'prod.dart';
import 'update.dart';

const String kUpdateManifestUrl = String.fromEnvironment('YUSHI_UPDATE_MANIFEST', defaultValue: '');
const String kUpdatePubKey = String.fromEnvironment('YUSHI_UPDATE_PUBKEY', defaultValue: '');
const String kAppVersion = '1.0.0';

bool get updateConfigured => kUpdateManifestUrl.isNotEmpty && kUpdatePubKey.isNotEmpty;

class UpdateCheckOutcome {
  final bool configured;
  final UpdateStatus status;
  final String message;
  final String? version; // 更新后的版本（updated 时）
  const UpdateCheckOutcome({
    required this.configured,
    required this.status,
    required this.message,
    this.version,
  });
}

/// 执行参数包更新检查。
/// [storeDir] 为参数包存放目录（`DirectoryParamStore` 的根）；[currentVersion] 为当前参数包版本。
Future<UpdateCheckOutcome> runParamUpdateCheck({
  required String currentVersion,
  Directory? storeDir,
  String? manifestUrl,
  String? publicKeyB64,
  String appVersion = kAppVersion,
  Fetcher? fetcher,
  Verifier? verifier,
  bool offline = false,
}) async {
  final murl = manifestUrl ?? kUpdateManifestUrl;
  final pub = publicKeyB64 ?? kUpdatePubKey;
  if (murl.isEmpty || pub.isEmpty) {
    return const UpdateCheckOutcome(
      configured: false,
      status: UpdateStatus.skipped,
      message: '未配置更新服务：需要构建时注入 YUSHI_UPDATE_MANIFEST 与 YUSHI_UPDATE_PUBKEY（本程序不会擅自联网）',
    );
  }
  final dir = storeDir ?? Directory.systemTemp.createTempSync('yushi_params_');
  final store = DirectoryParamStore(dir);
  final r = await checkParamUpdate(
    manifestUrl: murl,
    currentVersion: currentVersion,
    appVersion: appVersion,
    fetcher: fetcher ?? HttpFetcher(),
    verifier: verifier ?? Ed25519Verifier(),
    store: store,
    publicKeyB64: pub,
    sha256Hex: (b) async => sha256HexBytes(b),
    offline: offline,
  );
  return UpdateCheckOutcome(
    configured: true,
    status: r.status,
    message: r.message,
    version: r.version,
  );
}
