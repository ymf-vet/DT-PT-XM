// 首页「发现新版本」提示条：只提示，不自动下载/安装；点击去发布页。
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../update/app_version.dart';

class AppUpdateBanner extends StatelessWidget {
  final AppUpdateResult result;
  const AppUpdateBanner({super.key, required this.result});

  Future<void> _openRelease(BuildContext context) async {
    final url = result.url;
    if (url == null || url.isEmpty) return;
    try {
      final uri = Uri.parse(url);
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('无法打开发布页：$url')));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('无法打开发布页：$url')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (result.status != AppUpdateStatus.newVersion) return const SizedBox.shrink();
    final notes = result.notes?.trim() ?? '';
    return Card(
      color: const Color(0xFFF1F8E9),
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: const Icon(Icons.new_releases, color: Color(0xFF2E7D6B)),
        title: Text('发现新版本 ${result.version ?? ''}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        subtitle: Text(
          notes.isEmpty ? '可到发布页下载安装（不会自动替换程序）' : notes,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: TextButton(
          onPressed: result.url == null ? null : () => _openRelease(context),
          child: const Text('查看'),
        ),
      ),
    );
  }
}
