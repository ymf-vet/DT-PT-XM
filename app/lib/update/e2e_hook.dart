// 浏览器内快速验证钩子：仅当 URL 带 ?e2e=update 时生效（默认无副作用）。
// 作用：在真实浏览器里跑一遍「一键更新」全流程（manifest → 下载 → sha256 → Ed25519 验签
//       → 写 localStorage），把结果写进 document.title 与 <div id="e2e-result">，
//       供无头浏览器 --dump-dom 读取。不是应用功能，只是测试入口。
export 'e2e_hook_stub.dart' if (dart.library.js_interop) 'e2e_hook_web.dart';
