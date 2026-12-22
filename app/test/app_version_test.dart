// 新版本自动检测：纯逻辑测试（不联网）+ 24 小时节流。
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/ui/app_update_banner.dart';
import 'package:yushi/update/app_version.dart';
import 'package:yushi/update/app_version_check.dart';
import 'package:yushi/update/update.dart' show Fetcher;

class FakeFetcher implements Fetcher {
  final String body;
  int calls = 0;
  FakeFetcher(this.body);
  @override
  Future<String> fetchText(String url) async {
    calls++;
    return body;
  }
  @override
  Future<Uint8List> fetchBytes(String url) async => Uint8List.fromList(utf8.encode(body));
}

const String kCurrent = '0.3.2';

void main() {
  group('AppVersionChecker', () {
    test('GitHub Releases latest（数组）→ 发现新版本，带发布页与说明', () async {
      final body = jsonEncode([
        {
          'tag_name': 'v1.0.0',
          'html_url': 'https://github.com/ymf-vet/DT-PT-XM/releases/tag/v1.0.0',
          'body': '新增功能 A、B',
          'prerelease': false,
        }
      ]);
      final r = await AppVersionChecker(
              fetcher: FakeFetcher(body), url: 'https://example.com/latest', currentVersion: kCurrent)
          .check();
      expect(r.status, AppUpdateStatus.newVersion);
      expect(r.version, '1.0.0');
      expect(r.url, contains('releases/tag/v1.0.0'));
      expect(r.notes, '新增功能 A、B');
    });

    test('静态 JSON（version/url/notes）同样识别', () async {
      final body = jsonEncode({
        'version': '0.3.3',
        'url': 'https://example.com/app.apk',
        'notes': '修复若干问题',
      });
      final r = await AppVersionChecker(
              fetcher: FakeFetcher(body), url: 'https://example.com/version.json', currentVersion: kCurrent)
          .check();
      expect(r.status, AppUpdateStatus.newVersion);
      expect(r.version, '0.3.3');
      expect(r.url, 'https://example.com/app.apk');
    });

    test('远端版本等于/低于当前 → 已是最新', () async {
      for (final v in ['0.3.2', '0.2.9', 'v0.3.1']) {
        final r = await AppVersionChecker(
                fetcher: FakeFetcher(jsonEncode({'version': v})),
                url: 'https://example.com/v.json',
                currentVersion: kCurrent)
            .check();
        expect(r.status, AppUpdateStatus.upToDate, reason: v);
      }
    });

    test('未配置地址 → skipped；预发布 → skipped', () async {
      final empty = await AppVersionChecker(
              fetcher: FakeFetcher('{}'), url: '  ', currentVersion: kCurrent)
          .check();
      expect(empty.status, AppUpdateStatus.skipped);

      final pre = await AppVersionChecker(
              fetcher: FakeFetcher(jsonEncode([
                {'tag_name': 'v9.0.0', 'html_url': 'x', 'prerelease': true}
              ])),
              url: 'https://example.com/latest',
              currentVersion: kCurrent)
          .check();
      expect(pre.status, AppUpdateStatus.skipped);
    });

    test('坏 JSON / GitHub 错误响应 → failed，不抛异常', () async {
      final bad = await AppVersionChecker(
              fetcher: FakeFetcher('not json'), url: 'https://example.com/v', currentVersion: kCurrent)
          .check();
      expect(bad.status, AppUpdateStatus.failed);

      final gh404 = await AppVersionChecker(
              fetcher: FakeFetcher(jsonEncode({'message': 'Not Found'})),
              url: 'https://example.com/v',
              currentVersion: kCurrent)
          .check();
      expect(gh404.status, AppUpdateStatus.failed);
    });
  });

  group('首页提示条', () {
    testWidgets('发现新版本时显示版本号与「查看」按钮', (tester) async {
      final r = AppUpdateResult(
        AppUpdateStatus.newVersion,
        '发现新版本 1.1.0',
        version: '1.1.0',
        url: 'https://example.com/release',
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: AppUpdateBanner(result: r))),
      );
      expect(find.text('发现新版本 1.1.0'), findsOneWidget);
      expect(find.text('查看'), findsOneWidget);
    });
  });

  group('节流与自动检测', () {
    test('24 小时内只检查一次', () async {
      final cache = MemoryAppVersionCache();
      final now = DateTime(2026, 12, 21, 10);
      final gate = AppVersionGate(cache: cache);
      expect(await gate.shouldCheck(now), isTrue);
      await gate.markChecked(now);
      expect(await gate.shouldCheck(now.add(const Duration(hours: 1))), isFalse);
      expect(await gate.shouldCheck(now.add(const Duration(hours: 25))), isTrue);
    });

    test('自动检测：首次执行、24 小时内跳过、force 可强制执行', () async {
      final cache = MemoryAppVersionCache();
      final fetcher = FakeFetcher(jsonEncode({'version': '1.1.0', 'url': 'https://example.com/x'}));
      final now = DateTime(2026, 12, 21, 10);

      final first = await checkAppVersionAutomatically(
          fetcher: fetcher, cache: cache, now: now);
      expect(first.status, AppUpdateStatus.newVersion);
      expect(fetcher.calls, 1);

      final second = await checkAppVersionAutomatically(
          fetcher: fetcher, cache: cache, now: now.add(const Duration(hours: 2)));
      expect(second.status, AppUpdateStatus.skipped);
      expect(fetcher.calls, 1);

      final forced = await checkAppVersionAutomatically(
          fetcher: fetcher, cache: cache, now: now.add(const Duration(hours: 2)), force: true);
      expect(forced.status, AppUpdateStatus.newVersion);
      expect(fetcher.calls, 2);
    });
  });
}
