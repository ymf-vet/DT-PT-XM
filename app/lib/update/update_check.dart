// 条件导入：移动端/桌面走 IO 实现（文件目录 + 签名校验）；
// Web 走浏览器实现（localStorage + 签名校验），不再只是"刷新即新"。
export 'update_check_web.dart' if (dart.library.io) 'update_check_io.dart';
