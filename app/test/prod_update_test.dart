// 生产更新模块端到端测试：真实 Ed25519 密钥对 + DirectoryParamStore + Mock HTTP。
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' as cc;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:yushi/update/prod.dart';
import 'package:yushi/update/update.dart';

void main() {
  late Directory tmp;
  late cc.SimpleKeyPair kp;
  late String pubB64;
  late Uint8List pkg;
  late String sha;

  Future<String> _sha(Uint8List b) async => sha256HexBytes(b);

  setUpAll(() async {
    kp = await cc.Ed25519().newKeyPair();
    final pub = await kp.extractPublicKey();
    pubB64 = base64Encode(pub.bytes);
    pkg = Uint8List.fromList(utf8.encode('{"version":"pt-0.3.1","contraindications":[]}'));
    sha = sha256HexBytes(pkg);
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('yushi_upd_');
  });

  tearDown(() async {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<String> sign(String sha, String version) async {
    final msg = utf8.encode('$sha:$version');
    final sig = await cc.Ed25519().sign(msg, keyPair: kp);
    return base64Encode(sig.bytes);
  }

  Future<Map<String, String>> makeManifest({String version = 'pt-0.3.1', String? shaOverride, String? sigOverride}) async {
    final s = shaOverride ?? sha;
    final sig = sigOverride ?? await sign(s, version);
    return {
      'https://u.example/manifest.json': jsonEncode({
        'channel': 'A',
        'version': version,
        'schema_version': 1,
        'sha256': s,
        'signature': sig,
        'url': 'https://u.example/pkg.json',
        'min_app_version': '0.3.0',
      }),
    };
  }

  test('真实 Ed25519 端到端：下载 → sha256 → 验签 → 原子切换 → 回滚', () async {
    final texts = await makeManifest();
    final client = MockClient((req) async {
      if (req.url.toString() == 'https://u.example/manifest.json') {
        return http.Response(texts['https://u.example/manifest.json']!, 200);
      }
      return http.Response.bytes(pkg, 200);
    });
    final store = DirectoryParamStore(tmp);
    final r = await checkParamUpdate(
      manifestUrl: 'https://u.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.3.0',
      fetcher: HttpFetcher(client: client),
      verifier: Ed25519Verifier(),
      store: store,
      publicKeyB64: pubB64,
      sha256Hex: _sha,
    );
    expect(r.status, UpdateStatus.updated, reason: r.message);
    expect(await store.activeVersion(), 'pt-0.3.1');
    expect(jsonDecode(utf8.decode((await store.read('pt-0.3.1'))!)), jsonDecode(utf8.decode(pkg)));
    // 旧版本目录仍在（可回滚）
    await store.apply('pt-0.2.0', Uint8List.fromList(utf8.encode('old')), 'oldsha', prev: null);
    await store.apply('pt-0.3.1', pkg, sha, prev: 'pt-0.2.0');
    await store.rollback('pt-0.2.0');
    expect(await store.activeVersion(), 'pt-0.2.0');
  });

  test('错误公钥验签失败 → 拒绝安装，旧版本不动', () async {
    final other = await cc.Ed25519().newKeyPair();
    final otherPub = base64Encode((await other.extractPublicKey()).bytes);
    final texts = await makeManifest();
    final client = MockClient((req) async {
      if (req.url.toString().endsWith('manifest.json')) {
        return http.Response(texts['https://u.example/manifest.json']!, 200);
      }
      return http.Response.bytes(pkg, 200);
    });
    final store = DirectoryParamStore(tmp);
    await store.apply('pt-0.2.0', Uint8List.fromList(utf8.encode('old')), 'oldsha', prev: null);
    final r = await checkParamUpdate(
      manifestUrl: 'https://u.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.3.0',
      fetcher: HttpFetcher(client: client),
      verifier: Ed25519Verifier(),
      store: store,
      publicKeyB64: otherPub,
      sha256Hex: _sha,
    );
    expect(r.status, UpdateStatus.failed);
    expect(r.message.contains('签名'), true);
    expect(await store.activeVersion(), 'pt-0.2.0');
  });

  test('内容被篡改（sha 不匹配）→ 拒绝', () async {
    final texts = await makeManifest(shaOverride: '0' * 64);
    final client = MockClient((req) async {
      if (req.url.toString().endsWith('manifest.json')) {
        return http.Response(texts['https://u.example/manifest.json']!, 200);
      }
      return http.Response.bytes(pkg, 200);
    });
    final store = DirectoryParamStore(tmp);
    final r = await checkParamUpdate(
      manifestUrl: 'https://u.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.3.0',
      fetcher: HttpFetcher(client: client),
      verifier: Ed25519Verifier(),
      store: store,
      publicKeyB64: pubB64,
      sha256Hex: _sha,
    );
    expect(r.status, UpdateStatus.failed);
    expect(r.message.contains('sha256'), true);
  });

  test('Ed25519Verifier 直接验证：正确签名 true，乱签名 false', () async {
    final msg = Uint8List.fromList(utf8.encode('hello'));
    final sig = await cc.Ed25519().sign(msg, keyPair: kp);
    final v = Ed25519Verifier();
    expect(await v.verify(msg, base64Encode(sig.bytes), pubB64), true);
    expect(await v.verify(msg, base64Encode(List.filled(64, 0)), pubB64), false);
    expect(await v.verify(msg, 'not-base64', pubB64), false);
  });

  test('DirectoryParamStore：active 初始 null；apply 后指针更新；read 可读', () async {
    final s = DirectoryParamStore(tmp);
    expect(await s.activeVersion(), null);
    await s.apply('v1', Uint8List.fromList([1, 2, 3]), 'sha1');
    expect(await s.activeVersion(), 'v1');
    expect(await s.read('v1'), [1, 2, 3]);
    expect(await s.read('nope'), null);
  });
}
