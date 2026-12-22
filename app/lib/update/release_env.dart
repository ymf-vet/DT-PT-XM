// 条件导出：Web 用浏览器实现，VM（Android / iOS / 桌面 / 测试）用 IO 实现。
export 'release_env_io.dart' if (dart.library.js_interop) 'release_env_web.dart';
