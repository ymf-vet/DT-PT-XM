// 非 Web 平台：E2E 钩子为空操作（仅 web 构建会走 e2e_hook_web.dart）。
Future<String?> runWebE2eIfRequested() async => null;
