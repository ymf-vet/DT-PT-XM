// Web 端 A 通道生产实现：浏览器 http 拉取 + Ed25519 验签 + localStorage 参数包存储。
// 与 prod.dart（IO 端）接口一致；用 package:web 而非 dart:html，保证静态分析/测试环境可编译。
// localStorage 布局：
//   yushi_params/active            → {version, sha256, prev, applied_at, rolled_back?}
//   yushi_params/v/<version>       → 参数包原文
//   yushi_params/meta/<version>    → {version, sha256}

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart' as cc;
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import 'update.dart';

const String _kActiveKey = 'yushi_params/active';
const String _kDataPrefix = 'yushi_params/v/';
const String _kMetaPrefix = 'yushi_params/meta/';

web.Storage get _store => web.window.localStorage;

/// 浏览器端拉取（同源或 CORS 允许的 manifest / 包地址）。
class WebFetcher implements Fetcher {
  final http.Client _client;
  final Duration timeout;
  WebFetcher({http.Client? client, this.timeout = const Duration(seconds: 15)})
      : _client = client ?? http.Client();

  @override
  Future<String> fetchText(String url) async {
    final r = await _client.get(Uri.parse(url)).timeout(timeout);
    if (r.statusCode >= 400) throw StateError('GET $url → ${r.statusCode}');
    return utf8.decode(r.bodyBytes);
  }

  @override
  Future<Uint8List> fetchBytes(String url) async {
    final r = await _client.get(Uri.parse(url)).timeout(timeout);
    if (r.statusCode >= 400) throw StateError('GET $url → ${r.statusCode}');
    return r.bodyBytes;
  }
}

/// Ed25519 验签（cryptography 2.x 的浏览器后端；签名对象仍是 "sha256:version"）。
class WebVerifier implements Verifier {
  @override
  Future<bool> verify(Uint8List message, String signatureB64, String publicKeyB64) async {
    try {
      final pub = cc.SimplePublicKey(base64Decode(publicKeyB64), type: cc.KeyPairType.ed25519);
      final sig = cc.Signature(base64Decode(signatureB64), publicKey: pub);
      return await cc.Ed25519().verify(message, signature: sig);
    } catch (_) {
      return false;
    }
  }
}

String sha256HexBytes(List<int> bytes) => c.sha256.convert(bytes).toString();

Map<String, dynamic>? _readJson(String key) {
  final raw = _store.getItem(key);
  if (raw == null || raw.isEmpty) return null;
  try {
    return (jsonDecode(raw) as Map).cast<String, dynamic>();
  } catch (_) {
    return null;
  }
}

/// 浏览器参数包存储：写新版本 → 最后切 active 指针；旧版本保留可回滚。
class WebParamStore implements ParamStore {
  @override
  Future<String?> activeVersion() async => _readJson(_kActiveKey)?['version'] as String?;

  @override
  Future<void> apply(String version, Uint8List content, String sha, {String? prev}) async {
    _store.setItem('$_kDataPrefix$version', utf8.decode(content));
    _store.setItem('$_kMetaPrefix$version', jsonEncode({'version': version, 'sha256': sha}));
    _store.setItem(_kActiveKey, jsonEncode({
      'version': version,
      'sha256': sha,
      'prev': prev,
      'applied_at': DateTime.now().toIso8601String(),
    }));
  }

  @override
  Future<void> rollback(String toVersion) async {
    final meta = _readJson(_kActiveKey);
    final cur = meta?['version'] as String?;
    final prev = meta?['prev'] as String?;
    final target = prev ?? (toVersion.isNotEmpty && toVersion != cur ? toVersion : null);
    if (target == null) throw StateError('无可回滚版本');
    final raw = _store.getItem('$_kDataPrefix$target');
    if (raw == null) throw StateError('版本 $target 的包不存在');
    final mj = _readJson('$_kMetaPrefix$target');
    if (mj == null) throw StateError('版本 $target 的元信息不存在');
    _store.setItem(_kActiveKey, jsonEncode({
      'version': target,
      'sha256': mj['sha256'] ?? sha256HexBytes(utf8.encode(raw)),
      'prev': cur,
      'applied_at': DateTime.now().toIso8601String(),
      'rolled_back': true,
    }));
  }

  @override
  Future<Uint8List?> read(String version) async {
    final raw = _store.getItem('$_kDataPrefix$version');
    return raw == null ? null : Uint8List.fromList(utf8.encode(raw));
  }

  Future<String?> shaOfActive() async => _readJson(_kActiveKey)?['sha256'] as String?;

  Future<String?> prevVersion() async => _readJson(_kActiveKey)?['prev'] as String?;
}
