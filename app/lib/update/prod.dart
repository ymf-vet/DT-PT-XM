// 更新模块生产实现：HttpFetcher / Ed25519Verifier / DirectoryParamStore
// 与 update.dart 的接口（Fetcher / Verifier / ParamStore）对接，供真实 App 使用。
// 本文件不依赖 flutter，纯 dart:io + cryptography + crypto。

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart' as cc;
import 'package:http/http.dart' as http;

import 'update.dart';

/// 用 http 拉取文本/字节；离线或超时抛异常（由 checkParamUpdate 捕获为 failed，旧版继续可用）。
class HttpFetcher implements Fetcher {
  final http.Client _client;
  final Duration timeout;

  HttpFetcher({http.Client? client, this.timeout = const Duration(seconds: 15)})
      : _client = client ?? http.Client();

  /// 单次 GET：瞬时网络错误（连接被复用/对端提前关闭等）自动重试一次。
  /// 仅针对复用连接被关闭这类「重试即恢复」的错误；超时不重试，避免等待翻倍。
  Future<http.Response> _getWithRetry(Uri uri) async {
    try {
      return await _client.get(uri).timeout(timeout);
    } on TimeoutException catch (_) {
      rethrow;
    } catch (_) {
      // 一次重试：复用旧连接被服务端关掉时，重建连接即可成功
      return await _client.get(uri).timeout(timeout);
    }
  }

  @override
  Future<String> fetchText(String url) async {
    final r = await _getWithRetry(Uri.parse(url));
    if (r.statusCode >= 400) throw StateError('GET $url → ${r.statusCode}');
    return utf8.decode(r.bodyBytes);
  }

  @override
  Future<Uint8List> fetchBytes(String url) async {
    final r = await _getWithRetry(Uri.parse(url));
    if (r.statusCode >= 400) throw StateError('GET $url → ${r.statusCode}');
    return r.bodyBytes;
  }
}

/// Ed25519 验签（cryptography 包）。
/// 签名对象 = utf8("${sha256}:${version}")，与 update.dart 第 5 步一致。
class Ed25519Verifier implements Verifier {
  @override
  Future<bool> verify(Uint8List message, String signatureB64, String publicKeyB64) async {
    try {
      final pub = cc.SimplePublicKey(
        base64Decode(publicKeyB64),
        type: cc.KeyPairType.ed25519,
      );
      final sig = cc.Signature(base64Decode(signatureB64), publicKey: pub);
      return await cc.Ed25519().verify(message, signature: sig);
    } catch (_) {
      return false;
    }
  }
}

/// sha256 小写 hex（供 update 的 sha256Hex 回调）
String sha256HexBytes(List<int> bytes) => c.sha256.convert(bytes).toString();

/// 目录型参数包存储（端上文件系统，可注入任意根目录便于测试）：
///   <root>/active.json           当前版本指针（version / sha256 / prev / applied_at）
///   <root>/<version>/param.json  各版本内容（旧版本保留，可回滚）
///   <root>/<version>/meta.json   该版本 sha
///
/// 原子切换：写新版本目录 → 写 active.json.tmp → 删旧指针 → rename（同目录 rename 原子）。
/// 任何一步失败：旧指针不动，旧版本继续可用。
class DirectoryParamStore implements ParamStore {
  final Directory root;
  DirectoryParamStore(this.root);

  File get _pointer => File('${root.path}/active.json');

  Future<Map<String, dynamic>?> _activeMeta() async {
    if (!await _pointer.exists()) return null;
    try {
      return (jsonDecode(await _pointer.readAsString()) as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> activeVersion() async => (await _activeMeta())?['version'] as String?;

  @override
  Future<void> apply(String version, Uint8List content, String sha, {String? prev}) async {
    final dir = Directory('${root.path}/$version');
    await dir.create(recursive: true);
    await File('${dir.path}/param.json').writeAsBytes(content);
    await File('${dir.path}/meta.json').writeAsString(jsonEncode({'version': version, 'sha256': sha}));

    final tmp = File('${root.path}/active.json.tmp');
    await tmp.writeAsString(jsonEncode({
      'version': version,
      'sha256': sha,
      'prev': prev,
      'applied_at': DateTime.now().toIso8601String(),
    }));
    if (await _pointer.exists()) await _pointer.delete();
    await tmp.rename(_pointer.path);
  }

  /// 回滚到上一版（用 active.json 里的 prev 指针）；[toVersion] 仅作校验/覆盖提示。
  @override
  Future<void> rollback(String toVersion) async {
    final meta = await _activeMeta();
    final cur = meta?['version'] as String?;
    final prev = meta?['prev'] as String?;
    final target = prev ?? (toVersion == cur ? null : (toVersion.isNotEmpty ? toVersion : null));
    if (target == null) throw StateError('无可回滚版本（active.json 无 prev 记录）');
    final f = File('${root.path}/$target/param.json');
    if (!await f.exists()) throw StateError('版本 $target 的包不存在');
    final mj = jsonDecode(await File('${root.path}/$target/meta.json').readAsString()) as Map;

    final tmp = File('${root.path}/active.json.tmp');
    await tmp.writeAsString(jsonEncode({
      'version': target,
      'sha256': mj['sha256'],
      'prev': cur,
      'applied_at': DateTime.now().toIso8601String(),
      'rolled_back': true,
    }));
    if (await _pointer.exists()) await _pointer.delete();
    await tmp.rename(_pointer.path);
  }

  @override
  Future<Uint8List?> read(String version) async {
    final f = File('${root.path}/$version/param.json');
    if (!await f.exists()) return null;
    return f.readAsBytes();
  }
}
