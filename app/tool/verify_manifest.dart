// 校验 manifest（远端 URL 或本地文件）：sha256 复算 + Ed25519 验签。
// 用法（在 app/ 下）：
//   dart run tool/verify_manifest.dart \
//     --manifest https://updates.example.com/update/manifest.json \
//     --pubkey <base64 公钥或 .pub 文件路径>
//     [--pkg <本地包路径>]   # 未推送到托管端时离线校验，覆盖 manifest 里的 url
//
// 退出码 0 = 通过；2 = 不通过。只读取，不改动任何文件。

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart' as cc;
import 'package:http/http.dart' as http;

Future<Uint8List> _bytes(String loc) async {
  if (loc.startsWith('http://') || loc.startsWith('https://')) {
    final r = await http.get(Uri.parse(loc));
    if (r.statusCode >= 400) throw StateError('GET $loc → ${r.statusCode}');
    return r.bodyBytes;
  }
  return File(loc).readAsBytesSync();
}

Future<void> main(List<String> args) async {
  String? manifestLoc;
  String? pub;
  String? pkgOverride;
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--manifest' && i + 1 < args.length) manifestLoc = args[++i];
    if (args[i] == '--pubkey' && i + 1 < args.length) pub = args[++i];
    if (args[i] == '--pkg' && i + 1 < args.length) pkgOverride = args[++i];
  }
  if (manifestLoc == null || pub == null) {
    print('用法：dart run tool/verify_manifest.dart --manifest <url|文件> --pubkey <base64|.pub 文件> [--pkg <本地包路径>]');
    exitCode = 2;
    return;
  }
  try {
    if (File(pub).existsSync()) pub = File(pub).readAsStringSync().trim();
    final mj = jsonDecode(utf8.decode(await _bytes(manifestLoc))) as Map<String, dynamic>;
    final pkg = await _bytes(pkgOverride ?? mj['url'] as String);
    final sha = c.sha256.convert(pkg).toString();
    final shaOk = sha == mj['sha256'];
    final key = cc.SimplePublicKey(base64Decode(pub), type: cc.KeyPairType.ed25519);
    final sig = cc.Signature(base64Decode(mj['signature'] as String), publicKey: key);
    final sigOk = await cc.Ed25519().verify(
      Uint8List.fromList(utf8.encode('$sha:${mj['version']}')),
      signature: sig,
    );
    print('manifest: $manifestLoc');
    print('版本: ${mj['version']} · schema: ${mj['schema_version']}');
    print('包地址: ${mj['url']} (${pkg.length} 字节)');
    print('sha256: ${shaOk ? '通过' : '失败'} ($sha)');
    print('Ed25519: ${sigOk ? '通过' : '失败'}');
    if (!shaOk || !sigOk) exitCode = 2;
  } catch (e) {
    print('校验异常：$e');
    exitCode = 2;
  }
}
