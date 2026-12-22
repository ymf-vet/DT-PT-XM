// Web 端参数包加载：A 通道热更写入 localStorage，启动时优先读 active 包，
// 读不到/解析失败回退 assets。与 IO 端 params_loader_io.dart 暴露同一组函数。

import 'dart:convert';

import '../core/param_pack.dart';
import 'prod_web.dart';

/// Web 无目录；返回非空占位，让调用方照常走「检查更新 → 重载」流程。
Future<Object?> paramStoreRoot() async => const Object();

Future<ParamPack?> loadActiveParamPack({dynamic root}) async {
  try {
    final store = WebParamStore();
    final v = await store.activeVersion();
    if (v == null || v.isEmpty) return null;
    final bytes = await store.read(v);
    if (bytes == null) return null;
    return ParamPack.tryParse(utf8.decode(bytes));
  } catch (_) {
    return null;
  }
}

Future<String?> activeParamPackSha({dynamic root}) async {
  try {
    return await WebParamStore().shaOfActive();
  } catch (_) {
    return null;
  }
}

Future<String?> prevParamPackVersion({dynamic root}) async {
  try {
    return await WebParamStore().prevVersion();
  } catch (_) {
    return null;
  }
}

Future<String?> rollbackParamPack({dynamic root}) async {
  try {
    final store = WebParamStore();
    final prev = await store.prevVersion();
    if (prev == null) return null;
    if (await store.read(prev) == null) return null;
    await store.rollback(prev);
    return await store.activeVersion();
  } catch (_) {
    return null;
  }
}
