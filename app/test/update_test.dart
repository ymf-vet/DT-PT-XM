// 更新模块测试（A 通道：manifest → sha256 → 验签 → 原子切换 → 回滚；B 通道分平台）
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/hash.dart';
import 'package:yushi/update/update.dart';

class FakeFetcher implements Fetcher {
  final Map<String, String> texts;
  final Map<String, Uint8List> bytes;
  FakeFetcher(this.texts, this.bytes);
  @override
  Future<String> fetchText(String url) async => texts[url] ?? (throw '404 $url');
  @override
  Future<Uint8List> fetchBytes(String url) async => bytes[url] ?? (throw '404 $url');
}

class FakeVerifier implements Verifier {
  bool pass;
  FakeVerifier(this.pass);
  @override
  Future<bool> verify(Uint8List message, String signatureB64, String publicKeyB64) async => pass;
}

class MemStore implements ParamStore {
  String active = 'pt-0.2.0';
  final Map<String, Uint8List> versions = {};
  List<String> applied = [];
  @override
  Future<String?> activeVersion() async => active;
  @override
  Future<void> apply(String version, Uint8List content, String sha, {String? prev}) async {
    versions[version] = content;
    active = version;
    applied.add('$prev->$version');
  }
  @override
  Future<void> rollback(String toVersion) async {
    active = toVersion;
  }
  @override
  Future<Uint8List?> read(String version) async => versions[version];
}

const pk = 'PUBKEY_PLACEHOLDER';

Future<String> _sha(Uint8List b) async => sha256Hex(utf8.decode(b));

void main() {
  final pkg = Uint8List.fromList(utf8.encode('{"version":"pt-0.3.1","contraindications":[]}'));
  final sha = sha256Hex(utf8.decode(pkg));

  Map<String, String> manifestText({String version = 'pt-0.3.1', String? shaOverride, int schema = 1, String minApp = '0.3.0'}) => {
        'https://update.example/manifest.json': jsonEncode({
          'channel': 'A',
          'version': version,
          'schema_version': schema,
          'sha256': shaOverride ?? sha,
          'signature': 'c2ln',
          'url': 'https://update.example/pkg/pt.json',
          'min_app_version': minApp,
        }),
      };

  test('正常更新：版本更高 + sha 一致 + 验签通过 → 原子切换', () async {
    final store = MemStore();
    final r = await checkParamUpdate(
      manifestUrl: 'https://update.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.3.0',
      fetcher: FakeFetcher(manifestText(), {'https://update.example/pkg/pt.json': pkg}),
      verifier: FakeVerifier(true),
      store: store,
      publicKeyB64: pk,
      sha256Hex: _sha,
    );
    expect(r.status, UpdateStatus.updated);
    expect(store.active, 'pt-0.3.1');
    expect(store.applied, ['pt-0.2.0->pt-0.3.1']);
  });

  test('sha256 不一致 → 丢弃，旧版继续可用', () async {
    final store = MemStore();
    final r = await checkParamUpdate(
      manifestUrl: 'https://update.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.3.0',
      fetcher: FakeFetcher(manifestText(shaOverride: 'deadbeef' * 8), {'https://update.example/pkg/pt.json': pkg}),
      verifier: FakeVerifier(true),
      store: store,
      publicKeyB64: pk,
      sha256Hex: _sha,
    );
    expect(r.status, UpdateStatus.failed);
    expect(r.message.contains('sha256'), true);
    expect(store.active, 'pt-0.2.0');
  });

  test('验签失败 → 拒绝安装', () async {
    final store = MemStore();
    final r = await checkParamUpdate(
      manifestUrl: 'https://update.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.3.0',
      fetcher: FakeFetcher(manifestText(), {'https://update.example/pkg/pt.json': pkg}),
      verifier: FakeVerifier(false),
      store: store,
      publicKeyB64: pk,
      sha256Hex: _sha,
    );
    expect(r.status, UpdateStatus.failed);
    expect(r.message.contains('签名'), true);
    expect(store.active, 'pt-0.2.0');
  });

  test('min_app_version 高于当前 App → 拒绝并提示先升级 App', () async {
    final store = MemStore();
    final r = await checkParamUpdate(
      manifestUrl: 'https://update.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.2.9',
      fetcher: FakeFetcher(manifestText(minApp: '0.3.0'), {'https://update.example/pkg/pt.json': pkg}),
      verifier: FakeVerifier(true),
      store: store,
      publicKeyB64: pk,
      sha256Hex: _sha,
    );
    expect(r.status, UpdateStatus.failed);
    expect(r.message.contains('0.3.0'), true);
    expect(store.active, 'pt-0.2.0');
  });

  test('版本已是最新（或更低）→ upToDate，不下载', () async {
    final store = MemStore();
    final r = await checkParamUpdate(
      manifestUrl: 'https://update.example/manifest.json',
      currentVersion: 'pt-0.3.1',
      appVersion: '0.3.0',
      fetcher: FakeFetcher(manifestText(), {}),
      verifier: FakeVerifier(true),
      store: store,
      publicKeyB64: pk,
      sha256Hex: _sha,
    );
    expect(r.status, UpdateStatus.upToDate);
    expect(store.applied.isEmpty, true);
  });

  test('schema 2（含 kb 四册包）可用；schema 1 旧包仍可用；schema 9 拒绝', () async {
    for (final s in [2, 1]) {
      final store = MemStore();
      final r = await checkParamUpdate(
        manifestUrl: 'https://update.example/manifest.json',
        currentVersion: 'pt-0.2.0',
        appVersion: '0.3.0',
        fetcher: FakeFetcher(manifestText(schema: s), {'https://update.example/pkg/pt.json': pkg}),
        verifier: FakeVerifier(true),
        store: store,
        publicKeyB64: pk,
        sha256Hex: _sha,
      );
      expect(r.status, UpdateStatus.updated, reason: 'schema $s 应被接受');
    }
    final store = MemStore();
    final r = await checkParamUpdate(
      manifestUrl: 'https://update.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.3.0',
      fetcher: FakeFetcher(manifestText(schema: 9), {'https://update.example/pkg/pt.json': pkg}),
      verifier: FakeVerifier(true),
      store: store,
      publicKeyB64: pk,
      sha256Hex: _sha,
    );
    expect(r.status, UpdateStatus.failed);
    expect(r.message.contains('schema'), true);
    expect(store.active, 'pt-0.2.0');
  });

  test('离线 → 跳过，不阻断', () async {
    final store = MemStore();
    final r = await checkParamUpdate(
      manifestUrl: 'https://update.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.3.0',
      fetcher: FakeFetcher({}, {}),
      verifier: FakeVerifier(true),
      store: store,
      publicKeyB64: pk,
      sha256Hex: _sha,
      offline: true,
    );
    expect(r.status, UpdateStatus.skipped);
    expect(store.active, 'pt-0.2.0');
  });

  test('可回滚到 prev_version', () async {
    final store = MemStore();
    await checkParamUpdate(
      manifestUrl: 'https://update.example/manifest.json',
      currentVersion: 'pt-0.2.0',
      appVersion: '0.3.0',
      fetcher: FakeFetcher(manifestText(), {'https://update.example/pkg/pt.json': pkg}),
      verifier: FakeVerifier(true),
      store: store,
      publicKeyB64: pk,
      sha256Hex: _sha,
    );
    expect(store.active, 'pt-0.3.1');
    await store.rollback('pt-0.2.0');
    expect(store.active, 'pt-0.2.0');
  });

  test('B 通道：iOS 不做二进制热更；Android 应用内 APK；鸿蒙跳市场；Web 刷新即新', () {
    expect(appUpdateChannel(AppPlatform.ios, '0.4.0').action.contains('App Store'), true);
    expect(appUpdateChannel(AppPlatform.ios, '0.4.0').url, 'appstore://');
    expect(appUpdateChannel(AppPlatform.android, '0.4.0').action.contains('APK'), true);
    expect(appUpdateChannel(AppPlatform.harmony, '0.4.0').action.contains('华为'), true);
    expect(appUpdateChannel(AppPlatform.web, '0.4.0').action.contains('刷新'), true);
  });

  test('版本比较', () {
    expect(compareVersion('0.3.1', '0.3.0'), 1);
    expect(compareVersion('0.3.0', '0.3.0+1'), 0);
    expect(compareVersion('0.2.9', '0.3.0'), -1);
  });
}
