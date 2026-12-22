// 检查更新封装测试：未配置 → 明确提示不联网；已配置 → 真实 Ed25519 端到端（Mock HTTP）。
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' as cc;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:yushi/update/prod.dart';
import 'package:yushi/update/update.dart';
import 'package:yushi/update/update_check.dart';

void main() {
  late Directory tmp;
  late cc.SimpleKeyPair kp;
  late String pubB64;
  late Uint8List pkg;
  late String sha;

  setUpAll(() async {
    kp = await cc.Ed25519().newKeyPair();
    pubB64 = base64Encode((await kp.extractPublicKey()).bytes);
    pkg = Uint8List.fromList(utf8.encode('{"version":"pt-0.3.1"}'));
    sha = sha256HexBytes(pkg);
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('yushi_uc_');
  });

  tearDown(() async {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('未配置：configured=false，提示不联网，不发起请求', () async {
    final r = await runParamUpdateCheck(currentVersion: 'pt-0.3.0', manifestUrl: '', publicKeyB64: '');
    expect(r.configured, false);
    expect(r.status, UpdateStatus.skipped);
    expect(r.message.contains('未配置'), true);
  });

  test('已配置：真实 Ed25519 + Mock HTTP → updated；目录落包', () async {
    final sig = await cc.Ed25519().sign(utf8.encode('$sha:pt-0.3.1'), keyPair: kp);
    final manifest = jsonEncode({
      'channel': 'A',
      'version': 'pt-0.3.1',
      'schema_version': 1,
      'sha256': sha,
      'signature': base64Encode(sig.bytes),
      'url': 'https://u.example/pkg.json',
      'min_app_version': '0.3.0',
    });
    final client = MockClient((req) async {
      if (req.url.toString().endsWith('manifest.json')) return http.Response(manifest, 200);
      return http.Response.bytes(pkg, 200);
    });
    final r = await runParamUpdateCheck(
      currentVersion: 'pt-0.3.0',
      manifestUrl: 'https://u.example/manifest.json',
      publicKeyB64: pubB64,
      storeDir: tmp,
      fetcher: HttpFetcher(client: client),
      verifier: Ed25519Verifier(),
    );
    expect(r.configured, true);
    expect(r.status, UpdateStatus.updated, reason: r.message);
    expect(r.version, 'pt-0.3.1');
    expect(File('${tmp.path}/pt-0.3.1/param.json').existsSync(), true);
  });

  test('已配置但验签失败 → failed，不落包', () async {
    final manifest = jsonEncode({
      'channel': 'A',
      'version': 'pt-0.3.1',
      'schema_version': 1,
      'sha256': sha,
      'signature': base64Encode(List.filled(64, 0)),
      'url': 'https://u.example/pkg.json',
      'min_app_version': '0.3.0',
    });
    final client = MockClient((req) async {
      if (req.url.toString().endsWith('manifest.json')) return http.Response(manifest, 200);
      return http.Response.bytes(pkg, 200);
    });
    final r = await runParamUpdateCheck(
      currentVersion: 'pt-0.3.0',
      manifestUrl: 'https://u.example/manifest.json',
      publicKeyB64: pubB64,
      storeDir: tmp,
      fetcher: HttpFetcher(client: client),
      verifier: Ed25519Verifier(),
    );
    expect(r.status, UpdateStatus.failed);
    expect(File('${tmp.path}/pt-0.3.1/param.json').existsSync(), false);
  });
}
