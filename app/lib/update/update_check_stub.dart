// Web：浏览器无文件系统，参数包更新走远端/刷新；此处明确返回"未配置"提示，不联网。
import 'update.dart';

const String kUpdateManifestUrl = String.fromEnvironment('YUSHI_UPDATE_MANIFEST', defaultValue: '');
const String kUpdatePubKey = String.fromEnvironment('YUSHI_UPDATE_PUBKEY', defaultValue: '');
const String kAppVersion = '1.0.1';

bool get updateConfigured => false;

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

Future<UpdateCheckOutcome> runParamUpdateCheck({
  required String currentVersion,
  dynamic storeDir,
  String? manifestUrl,
  String? publicKeyB64,
  String appVersion = kAppVersion,
  dynamic fetcher,
  dynamic verifier,
  bool offline = false,
}) async {
  return const UpdateCheckOutcome(
    configured: false,
    status: UpdateStatus.skipped,
    message: 'Web 版刷新即新：参数包更新请重新加载页面；移动端通过应用内更新检查（验签 + sha256 + 原子切换）',
  );
}
