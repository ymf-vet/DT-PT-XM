// IO 端（Android / iOS / 桌面）：远端存储配置存文件 <文档目录>/yushi_remote_store.json。
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'remote_config.dart';


const String _kFileName = 'yushi_remote_store.json';

Future<File?> _file() async {
  try {
    final docs = await getApplicationDocumentsDirectory().timeout(const Duration(seconds: 3));
    return File('${docs.path}${Platform.pathSeparator}$_kFileName');
  } catch (_) {
    return null;
  }
}

/// 读取远端存储配置；未配置/读取失败返回空配置（= 继续用本地存储）。
Future<RemoteStoreConfig> loadRemoteStoreConfig() async {
  try {
    final f = await _file();
    if (f == null || !f.existsSync()) return const RemoteStoreConfig();
    final j = (jsonDecode(f.readAsStringSync()) as Map).cast<String, dynamic>();
    return RemoteStoreConfig.fromJson(j);
  } catch (_) {
    return const RemoteStoreConfig();
  }
}

/// 保存远端存储配置；[baseUrl] 留空 = 停用远端，回到本地存储。
Future<void> saveRemoteStoreConfig(RemoteStoreConfig c) async {
  final f = await _file();
  if (f == null) return;
  try {
    if (!f.parent.existsSync()) f.parent.createSync(recursive: true);
    f.writeAsStringSync(jsonEncode(c.toJson()));
  } catch (_) {
    // 保存失败不影响当前运行；下次启动仍按旧配置
  }
}
