// Web 端：远端存储配置存浏览器 localStorage（yushi:remote_store）。
// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:convert';

import 'package:web/web.dart' as web;

import 'remote_config.dart';

const String _kKey = 'yushi:remote_store';

Future<RemoteStoreConfig> loadRemoteStoreConfig() async {
  try {
    final raw = web.window.localStorage.getItem(_kKey);
    if (raw == null || raw.isEmpty) return const RemoteStoreConfig();
    return RemoteStoreConfig.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
  } catch (_) {
    return const RemoteStoreConfig();
  }
}

Future<void> saveRemoteStoreConfig(RemoteStoreConfig c) async {
  try {
    if (!c.enabled) {
      web.window.localStorage.removeItem(_kKey);
      return;
    }
    web.window.localStorage.setItem(_kKey, jsonEncode(c.toJson()));
  } catch (_) {}
}
