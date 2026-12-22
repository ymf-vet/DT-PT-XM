// Web 端检查更新：与 IO 端同样的七步（manifest → 版本/门槛 → sha256 → Ed25519 → localStorage 原子切换），
// 只是把 ParamStore 换成 localStorage。配置同样走构建期 --dart-define。
//   例：flutter build web \
//        --dart-define=YUSHI_UPDATE_MANIFEST=https://updates.example.com/update/manifest.json \
//        --dart-define=YUSHI_UPDATE_PUBKEY=<base64 公钥>

import 'update.dart';
import 'prod_web.dart';

const String kUpdateManifestUrl = String.fromEnvironment('YUSHI_UPDATE_MANIFEST', defaultValue: '');
const String kUpdatePubKey = String.fromEnvironment('YUSHI_UPDATE_PUBKEY', defaultValue: '');
const String kAppVersion = '1.0.0';

bool get updateConfigured => kUpdateManifestUrl.isNotEmpty && kUpdatePubKey.isNotEmpty;

class UpdateCheckOutcome {
  final bool configured;
  final UpdateStatus status;
  final String message;
  final String? version;
  const UpdateCheckOutcome({
    required this.configured,
    required this.status,
    required this.message,
    this.version,
  });
}

/// [storeDir] 在 Web 端忽略（localStorage 无目录概念），保留同名参数以对齐 IO 端调用方。
Future<UpdateCheckOutcome> runParamUpdateCheck({
  required String currentVersion,
  dynamic storeDir,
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
      message: '未配置更新服务：需要构建时注入 YUSHI_UPDATE_MANIFEST 与 YUSHI_UPDATE_PUBKEY',
    );
  }
  final r = await checkParamUpdate(
    manifestUrl: murl,
    currentVersion: currentVersion,
    appVersion: appVersion,
    fetcher: fetcher ?? WebFetcher(),
    verifier: verifier ?? WebVerifier(),
    store: WebParamStore(),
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
