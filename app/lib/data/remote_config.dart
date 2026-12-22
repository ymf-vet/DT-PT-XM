// 远端存储（MariaDB / PostgreSQL 后端）运行期配置：用户在「历史账本」页可随时填写
// 服务器地址（REST base，例如 https://api.example.com 或 http://192.168.1.10:9000）
// 与可选 token；填了就改走 HttpLedgerStore（数据存服务器，不随卸载丢失），
// 清空则回到本地 SQLite / localStorage。
//
// 存储位置：Android/iOS 用 path_provider 文档目录（yushi_remote_store.json）；
// Web 用浏览器 localStorage（yushi:remote_store）。若读取失败则视为未配置。
// 条件导入：stub 兜底，IO 走文件，Web 走 localStorage。

export 'remote_config_stub.dart'
    if (dart.library.io) 'remote_config_io.dart'
    if (dart.library.js_interop) 'remote_config_web.dart';

/// 远端存储配置（baseUrl 为空 = 用本地存储）。
class RemoteStoreConfig {
  final String baseUrl;
  final String token;
  const RemoteStoreConfig({this.baseUrl = '', this.token = ''});
  bool get enabled => baseUrl.trim().isNotEmpty;

  Map<String, String> toJson() => {'base_url': baseUrl, 'token': token};

  static RemoteStoreConfig fromJson(Map<String, dynamic> j) => RemoteStoreConfig(
        baseUrl: (j['base_url'] ?? '').toString(),
        token: (j['token'] ?? '').toString(),
      );

  /// 归一化用户输入的服务器地址：
  ///  - 去首尾空白；全角 ASCII（U+FF01..FF5E）与中文句号「。」转半角；
  ///  - 没写协议时补 http://（如 192.168.1.10:9000 → http://192.168.1.10:9000）；
  ///  - 去掉末尾多余的 /。
  static String normalizeBaseUrl(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    final buf = StringBuffer();
    for (final r in s.runes) {
      if (r == 0x3000) continue; // 全角空格
      if (r == 0x3002) {
        buf.write('.'); // 。
      } else if (r == 0xFF0C) {
        buf.write(','); // ，
      } else if (r >= 0xFF01 && r <= 0xFF5E) {
        buf.writeCharCode(r - 0xFEE0);
      } else {
        buf.writeCharCode(r);
      }
    }
    s = buf.toString().trim();
    if (s.isEmpty) return '';
    if (!s.contains('://')) {
      s = 'http://$s';
    }
    s = s.replaceAll(RegExp(r'/+$'), '');
    return s;
  }
}
