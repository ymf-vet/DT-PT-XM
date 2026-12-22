// Web：没有本地文件系统，参数包随页面刷新即最新；恒返回 null → 调用方回退内置参数包。
import '../core/param_pack.dart';

/// 参数包落盘根目录（Web 不存在）。
Future<dynamic> paramStoreRoot() async => null;

/// 读 active 参数包（Web 恒为 null）。
Future<ParamPack?> loadActiveParamPack({dynamic root}) async => null;

/// Web 没有落盘包。
Future<String?> activeParamPackSha({dynamic root}) async => null;

/// Web 没有上一版。
Future<String?> prevParamPackVersion({dynamic root}) async => null;

/// Web 无回滚。
Future<String?> rollbackParamPack({dynamic root}) async => null;
