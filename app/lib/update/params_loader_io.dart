// IO 端参数包加载：A 通道热更落盘的 active 包优先；没有就返回 null（回退内置 assets）。
// 目录结构沿用 DirectoryParamStore：<root>/active.json + <root>/<version>/param.json
// 其中 param.json 是 ParamPack 统一包（含 dt/pt/xm 三册）。

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/param_pack.dart';
import 'prod.dart';

/// 参数包落盘根目录：<应用文档目录>/yushi_params。
/// path_provider 不可用（单元测试/未注册插件）时返回 null → 不启用热更覆盖。
Future<Directory?> paramStoreRoot() async {
  // flutter test 里没有 path_provider 平台通道，等它会挂住；直接返回 null 走内置包。
  if (Platform.environment['FLUTTER_TEST'] == 'true') return null;
  try {
    final docs = await getApplicationDocumentsDirectory().timeout(const Duration(seconds: 3));
    final dir = Directory('${docs.path}${Platform.pathSeparator}yushi_params');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  } catch (_) {
    return null;
  }
}

/// 读 active 参数包；无指针、文件缺失或解析失败返回 null。
Future<ParamPack?> loadActiveParamPack({Directory? root}) async {
  if (root == null) return null;
  try {
    final store = DirectoryParamStore(root);
    final v = await store.activeVersion();
    if (v == null) return null;
    final bytes = await store.read(v);
    if (bytes == null) return null;
    return ParamPack.tryParse(utf8.decode(bytes));
  } catch (_) {
    return null;
  }
}

/// active.json 里的 sha256；没有返回 null。
Future<String?> activeParamPackSha({Directory? root}) async {
  if (root == null) return null;
  try {
    final f = File('${root.path}${Platform.pathSeparator}active.json');
    if (!await f.exists()) return null;
    final j = (jsonDecode(await f.readAsString()) as Map).cast<String, dynamic>();
    return j['sha256'] as String?;
  } catch (_) {
    return null;
  }
}

/// 上一版（active.json 里的 prev）；没有返回 null。
Future<String?> prevParamPackVersion({Directory? root}) async {
  if (root == null) return null;
  try {
    final f = File('${root.path}${Platform.pathSeparator}active.json');
    if (!await f.exists()) return null;
    final j = (jsonDecode(await f.readAsString()) as Map).cast<String, dynamic>();
    return j['prev'] as String?;
  } catch (_) {
    return null;
  }
}

/// 回滚到上一版；成功返回回滚后的版本号，失败/无可回滚返回 null。
Future<String?> rollbackParamPack({Directory? root}) async {
  if (root == null) return null;
  try {
    final store = DirectoryParamStore(root);
    final prev = await prevParamPackVersion(root: root);
    if (prev == null) return null;
    if (await store.read(prev) == null) return null;
    await store.rollback(prev);
    return await store.activeVersion();
  } catch (_) {
    return null;
  }
}
