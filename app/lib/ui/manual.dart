// 使用手册：安装 / 更新（含一键操作）/ 卸载 / 使用指南 / 免责声明。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../update/update_check.dart' show kAppVersion;

/// 一键卸载：Android 跳到系统卸载确认界面（Intent ACTION_DELETE），其余平台复制包名。
const MethodChannel _kUninstallChannel = MethodChannel('yushi/uninstall');

class ManualPage extends StatelessWidget {
  /// 首页传入：点「一键更新」时回调（走主界面的检查更新弹窗）。
  final VoidCallback? onCheckUpdate;
  const ManualPage({super.key, this.onCheckUpdate});

  static const String _pkg = 'com.yushi.yushi';

  Future<void> _oneTapUninstall(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('一键卸载'),
        content: const Text('将跳转到系统的卸载确认界面。\n\n'
            '确认卸载会清除本机应用数据：宠物档案、历史账本、参数包热更缓存都会删除；'
            '知识库与三册参数是安装包内置的，重新安装即恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('去卸载'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final r = await _kUninstallChannel.invokeMethod<String>('uninstall', {'package': _pkg});
      if (r == 'opened') return;
    } on MissingPluginException {
      // Web / 非 Android：走下方提示
    } catch (_) {
      // 其他异常：走下方提示
    }
    await Clipboard.setData(const ClipboardData(text: _pkg));
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('一键卸载'),
        content: Text('当前平台无法直接跳转卸载。\n\n'
            '已复制应用包名：$_pkg\n\n'
            '请到系统设置 → 应用管理（应用列表）里找到「喻式法」→ 卸载。'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('使用手册')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('喻式法 · 使用手册', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text('当前版本 $kAppVersion · 养宠（吃 / 药 / 训）离线参考 · 无账号、不上传',
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ],
              ),
            ),
          ),
          _section(context, '一键操作', [
            _tile(
              context,
              icon: Icons.system_update_alt,
              title: '一键更新',
              subtitle: '回首页点右上角「检查参数包更新」：验签 + 校验和 + 原子切换，可回滚。'
                  '本页底部也有同名按钮。',
              onTap: () {
                Navigator.pop(context);
                onCheckUpdate?.call();
              },
            ),
            _tile(
              context,
              icon: Icons.delete_outline,
              title: '一键卸载',
              subtitle: '跳转系统卸载确认界面（Android）；其他平台复制包名并给出路径。',
              onTap: () => _oneTapUninstall(context),
            ),
          ]),
          _section(context, '安装', [
            const Text(
              '在 Android 手机上打开本应用的安装包（APK），按提示允许「安装未知来源应用」后点击安装即可。\n'
              '安装包内置了三册参数（吃 / 药 / 训）与养宠知识库，安装后断网也能用；所有数据只保存在本机。',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
          ]),
          _section(context, '更新', [
            const Text(
              '程序本体：有新版本时首页会出现「发现新版本」提示条，点「查看」到发布页下载安装包覆盖安装即可，数据保留。\n\n'
              '参数包（三册参数 + 知识库）：首页右上角「检查参数包更新」→ 验签、校验 sha256、原子切换、失败自动回滚；'
              '更新后旧版保留，弹窗可「回滚到上一版」。\n\n'
              'Web 版刷新即是最新页面；热更参数包存在浏览器 localStorage，移动端存在应用文档目录。',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
          ]),
          _section(context, '卸载', [
            const Text(
              '方式一：本页「一键卸载」→ 系统卸载确认界面。\n'
              '方式二：桌面长按图标 → 卸载；或 系统设置 → 应用管理 → 喻式法 → 卸载。\n\n'
              '卸载会删除本机应用数据（宠物档案、历史账本、热更参数包缓存）；内置知识库与三册参数随安装包恢复。',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
          ]),
          _section(context, '怎么用（三步）', [
            const Text(
              '1. 先建宠物档案（首页「宠物档案」）：录入猫/犬、体重、年龄等，表单会自动带入。\n'
              '2. 选一件事：吃（今天怎么喂）/ 药（这个能不能给它吃）/ 训（不听话怎么教）。\n'
              '3. 看结论卡：绿卡放心、黄卡注意、红卡别做；卡面底部按关键词挂「相关知识」直达知识库条目。',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
          ]),
          _section(context, '常见问题', [
            const Text(
              '· 离线能用吗？能。程序本体、三册参数、知识库都在安装包里。\n'
              '· 会上传我的数据吗？不会。无账号、无埋点，数据只在本机。\n'
              '· 为什么卡面没有剂量？剂量红线：卡面只给禁忌与方向，不给具体 mg/kg。\n'
              '· 知识库和卡面冲突听谁的？以三册内核的结论卡面为准。',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
          ]),
          _section(context, '免责声明', [
            const Text(
              '本项目面向公众提供猫犬饲养、用药禁忌与行为训练的科普参考，不构成执业兽医处方或诊断意见；'
              '任何用药与治疗决定请咨询执业兽医。考试预览中的历年真题为公开网络回忆整理版、非官方发布，'
              '考试大纲以中国兽医协会官方版本为准。',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6, top: 4),
            child: Text(title,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF2E7D6B))),
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(padding: const EdgeInsets.all(12), child: Column(children: children)),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, {required IconData icon, required String title, required String subtitle, VoidCallback? onTap}) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(backgroundColor: const Color(0x1F2E7D6B), child: Icon(icon, color: const Color(0xFF2E7D6B))),
      title: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
