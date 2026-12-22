// Web 端 E2E 钩子实现：URL 带 ?e2e=update 时在浏览器里跑一遍一键更新全流程。
// 只依赖 package:web（web 平台条件导入），不影响其它平台。
// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:convert';

import 'package:web/web.dart' as web;

import 'update_check_web.dart' show runParamUpdateCheck, updateConfigured;
import 'prod_web.dart';

/// 若 URL 带 e2e=update：执行一次真实的「检查更新」流程并把结果写进 DOM。
/// 返回 null 表示未请求；否则返回结果 JSON 字符串。
Future<String?> runWebE2eIfRequested() async {
  final String search;
  try {
    search = web.window.location.search;
  } catch (_) {
    return null;
  }
  if (!search.contains('e2e=update')) return null;

  String result;
  try {
    // 先读 active（localStorage）作为当前版本；无则用 0.0.0 触发一次真实更新。
    final store = WebParamStore();
    final cur = await store.activeVersion();
    final current = (cur == null || cur.isEmpty) ? '0.0.0' : cur;
    if (!updateConfigured) {
      result = jsonEncode({'ok': false, 'status': 'not-configured', 'current': current});
    } else {
      final r = await runParamUpdateCheck(currentVersion: current);
      final after = await store.activeVersion();
      result = jsonEncode({
        'ok': r.status.toString().endsWith('updated') || r.status.toString().endsWith('upToDate'),
        'status': r.status.toString().split('.').last,
        'message': r.message,
        'version': r.version,
        'current': current,
        'activeAfter': after,
        'configured': r.configured,
      });
    }
  } catch (e) {
    result = jsonEncode({'ok': false, 'status': 'error', 'message': '$e'});
  }

  _expose(result);
  return result;
}

void _expose(String result) {
  try {
    web.document.title = 'E2E:$result';
    final existing = web.document.getElementById('e2e-result');
    final el = existing ?? web.document.createElement('div');
    el.id = 'e2e-result';
    web.Element e = el;
    e.textContent = result;
    (e as web.HTMLElement).style.display = 'none';
    if (existing == null) web.document.body?.append(e);
  } catch (_) {
    // DOM 不可用时忽略（结果仍会经返回值给出）
  }
}
