// 其它平台（如纯 Dart VM 测试环境未注入时）：不持久化，视为未配置远端。
import 'remote_config.dart';

Future<RemoteStoreConfig> loadRemoteStoreConfig() async => const RemoteStoreConfig();
Future<void> saveRemoteStoreConfig(RemoteStoreConfig c) async {}
