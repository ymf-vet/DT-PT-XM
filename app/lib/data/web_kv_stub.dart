// 非 Web 平台：不提供浏览器存储（返回 null，由调用方降级到 SQLite/内存）。
import 'kv_store.dart';

KvStore? createWebKvStore() => null;
