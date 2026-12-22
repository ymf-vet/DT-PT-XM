// 一键自动检测：节流 → 拉版本信息 → 比较。纯调用层，界面只消费结果。
import 'app_version.dart';
import 'release_env.dart';
import 'update.dart' show Fetcher;

/// [force=true] 用于手动触发，忽略 24 小时节流。
Future<AppUpdateResult> checkAppVersionAutomatically({
  Fetcher? fetcher,
  AppVersionCache? cache,
  DateTime? now,
  bool force = false,
}) async {
  final t = now ?? DateTime.now();
  final gate = AppVersionGate(cache: cache ?? createAppVersionCache());
  if (!force && !await gate.shouldCheck(t)) {
    return const AppUpdateResult(AppUpdateStatus.skipped, '今日已检查过，稍后再试');
  }
  // 先记时间再发请求：失败或弱网也不会每次启动重复打接口。
  await gate.markChecked(t);
  final checker = AppVersionChecker(
    fetcher: fetcher ?? createReleaseFetcher(),
    url: kAppReleaseUrl,
  );
  return checker.check();
}
