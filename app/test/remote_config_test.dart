import 'package:flutter_test/flutter_test.dart';
import 'package:yushi/data/remote_config.dart';

void main() {
  group('RemoteStoreConfig.normalizeBaseUrl', () {
    test('空串 / 纯空白 → 空（= 用本地存储）', () {
      expect(RemoteStoreConfig.normalizeBaseUrl(''), '');
      expect(RemoteStoreConfig.normalizeBaseUrl('   '), '');
      expect(RemoteStoreConfig.normalizeBaseUrl('\u3000'), '');
    });

    test('完整地址去尾斜杠、去首尾空白', () {
      expect(RemoteStoreConfig.normalizeBaseUrl('  http://127.0.0.1:9001/// '),
          'http://127.0.0.1:9001');
      expect(RemoteStoreConfig.normalizeBaseUrl('https://api.example.com/'),
          'https://api.example.com');
    });

    test('没写协议自动补 http://', () {
      expect(RemoteStoreConfig.normalizeBaseUrl('127.0.0.1:9001'),
          'http://127.0.0.1:9001');
      expect(RemoteStoreConfig.normalizeBaseUrl('192.168.1.10:9000'),
          'http://192.168.1.10:9000');
    });

    test('中文输入法全角标点纠正（：／。．）', () {
      expect(RemoteStoreConfig.normalizeBaseUrl('http：／／127。0。0。1：9001'),
          'http://127.0.0.1:9001');
      expect(RemoteStoreConfig.normalizeBaseUrl('HTTP：／／127．0．0．1：9001'),
          'HTTP://127.0.0.1:9001');
      expect(RemoteStoreConfig.normalizeBaseUrl('127。0。0。1：9001'),
          'http://127.0.0.1:9001');
    });
  });
}
