// 签 manifest 工具（离线，不联网）：给参数包生成 manifest.json + Ed25519 签名。
//
// 用法：
//   dart run tools/sign_manifest.dart --key <私钥文件> --pkg params/pt.json --version pt-0.3.1 \
//        --url https://update.example/pkg/pt-0.3.1.json --min-app 0.3.0 [--out manifest.json] [--gen-key <私钥输出>]
//
// 私钥/公钥格式：base64（各 32 字节）。--gen-key <path> 生成新密钥对（同时打印公钥 base64）。
// 签的对象：utf8("${sha256}:${version}") —— 与 app/lib/update/update.dart 第 5 步一致。

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart';

import 'package:yushi/update/update.dart' show kParamSchemaVersion;

Future<void> main(List<String> args) async {
  String? keyPath;
  String? genKey;
  String? pkg;
  String? version;
  String? url;
  String minApp = '0.3.0';
  String? out;

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--key':
        keyPath = args[++i];
        break;
      case '--gen-key':
        genKey = args[++i];
        break;
      case '--pkg':
        pkg = args[++i];
        break;
      case '--version':
        version = args[++i];
        break;
      case '--url':
        url = args[++i];
        break;
      case '--min-app':
        minApp = args[++i];
        break;
      case '--out':
        out = args[++i];
        break;
    }
  }

  if (genKey != null) {
    final kp = await Ed25519().newKeyPair();
    final priv = await kp.extractPrivateKeyBytes();
    final pub = await kp.extractPublicKey();
    final privB64 = base64Encode(priv);
    final pubB64 = base64Encode(pub.bytes);
    File(genKey).writeAsStringSync(privB64);
    File('$genKey.pub').writeAsStringSync(pubB64);
    print('已生成密钥：');
    print('  私钥（保密，写入本地 ${genKey}）');
    print('  公钥（内置进 App）：$pubB64');
    if (pkg == null) return;
    keyPath = genKey;
  }

  if (keyPath == null || pkg == null || version == null || url == null) {
    print('用法：dart run tools/sign_manifest.dart --key <私钥> --pkg <包> --version <版本> --url <下载地址> [--min-app 0.3.0] [--out manifest.json]');
    print('  或：dart run tools/sign_manifest.dart --gen-key <私钥输出路径>  （仅生成密钥对）');
    exitCode = 2;
    return;
  }

  final bytes = File(pkg).readAsBytesSync();
  final sha = c.sha256.convert(bytes).toString();
  final privBytes = base64Decode(File(keyPath).readAsStringSync().trim());
  final priv = SimpleKeyPairData(privBytes, publicKey: SimplePublicKey((await _pubFromPriv(privBytes)).bytes, type: KeyPairType.ed25519), type: KeyPairType.ed25519);
  final msg = utf8.encode('$sha:$version');
  final sig = await Ed25519().sign(msg, keyPair: priv);

  final manifest = {
    'channel': 'A',
    'version': version,
    'schema_version': kParamSchemaVersion,
    'sha256': sha,
    'signature': base64Encode(sig.bytes),
    'url': url,
    'min_app_version': minApp,
  };
  final text = const JsonEncoder.withIndent('  ').convert(manifest);
  if (out != null) {
    File(out).writeAsStringSync(text);
    print('已写 $out');
  }
  print(text);
}

Future<SimplePublicKey> _pubFromPriv(List<int> priv) async {
  // cryptography 从私钥派生公钥：用 Ed25519 构造 keyPair
  final kp = await Ed25519().newKeyPairFromSeed(priv);
  return kp.extractPublicKey();
}
