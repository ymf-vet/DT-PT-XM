// 参数包加载：启动时优先读「A 通道热更后落盘的 active 包」，读不到回退打包内置参数包。
// 条件导入：IO 端走 params_loader_io.dart（dart:io + path_provider + DirectoryParamStore），
// Web 端走 params_loader_web.dart（localStorage；浏览器没有文件系统，但有 Web Storage）。
export 'params_loader_web.dart' if (dart.library.io) 'params_loader_io.dart';
