// 条件导入：Web 编译用 web_kv_web.dart（真实 localStorage），其他平台为空实现。
export 'web_kv_stub.dart' if (dart.library.js_interop) 'web_kv_web.dart';
