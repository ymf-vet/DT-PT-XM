// 历史账本页：列表（从 LedgerStore 读）、点开还原卡面（只读）、反馈、导出/导入 JSON。

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../core/models.dart';
import '../data/ledger_controller.dart';
import '../data/pet_controller.dart';
import '../data/remote_config.dart';
import 'card.dart';

class HistoryPage extends StatefulWidget {
  final LedgerController ledger;
  final PetController? pets;
  const HistoryPage({super.key, required this.ledger, this.pets});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<Map<String, dynamic>>> _future;
  /// 宠物筛选：null = 全部；0 = 未关联宠物；其它 = pet_id
  int? _petFilter;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = widget.ledger.listCards();
  }

  List<Map<String, dynamic>> _filtered(List<Map<String, dynamic>> rows) {
    final f = _petFilter;
    if (f == null) return rows;
    if (f == 0) return rows.where((r) => r['pet_id'] == null).toList();
    return rows.where((r) => (r['pet_id'] as num?)?.toInt() == f).toList();
  }

  Widget _filterBar(List<Map<String, dynamic>> rows) {
    final pets = widget.pets?.pets ?? const <Map<String, dynamic>>[];
    final counts = <int, int>{};
    for (final r in rows) {
      final id = (r['pet_id'] as num?)?.toInt() ?? 0;
      counts[id] = (counts[id] ?? 0) + 1;
    }
    final chips = <Widget>[
      _chip('全部', rows.length, _petFilter == null, () => setState(() => _petFilter = null)),
    ];
    for (final p in pets) {
      final id = (p['id'] as num?)?.toInt();
      if (id == null) continue;
      final n = counts[id] ?? 0;
      chips.add(_chip(widget.pets!.nameOf(id) ?? '未命名', n, _petFilter == id,
          () => setState(() => _petFilter = id)));
    }
    if ((counts[0] ?? 0) > 0) {
      chips.add(_chip('未关联', counts[0]!, _petFilter == 0, () => setState(() => _petFilter = 0)));
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      child: Row(children: [
        for (final c in chips) Padding(padding: const EdgeInsets.only(right: 6), child: c),
      ]),
    );
  }

  Widget _chip(String label, int count, bool on, VoidCallback onTap) {
    return ChoiceChip(
      label: Text('$label $count', style: const TextStyle(fontSize: 12)),
      selected: on,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => onTap(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.ledger.ready;
    return Scaffold(
      appBar: AppBar(
        title: const Text('历史账本'),
        actions: [
          IconButton(
            tooltip: '数据存到服务器（MariaDB / PostgreSQL 后端，可选）',
            icon: Icon(widget.ledger.remoteConfig.enabled
                ? Icons.cloud_done_outlined
                : Icons.cloud_outlined),
            onPressed: _configureRemoteStore,
          ),
          IconButton(
            tooltip: '导出 JSON 到剪贴板',
            icon: const Icon(Icons.upload_outlined),
            onPressed: ready ? _export : null,
          ),
          IconButton(
            tooltip: '从剪贴板导入 JSON',
            icon: const Icon(Icons.download_outlined),
            onPressed: ready ? _import : null,
          ),
        ],
      ),
      body: !ready
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(widget.ledger.status, textAlign: TextAlign.center),
              ),
            )
          : FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (ctx, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final all = snap.data!;
                if (all.isEmpty) {
                  return const Center(child: Text('还没有卡片记录。\n生成一张卡就会自动落在这里。', textAlign: TextAlign.center));
                }
                final rows = _filtered(all);
                return Column(
                  children: [
                    _filterBar(all),
                    Expanded(
                      child: rows.isEmpty
                          ? const Center(child: Text('这个筛选下没有卡片。', textAlign: TextAlign.center))
                          : ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: rows.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (_, i) {
                    final r = rows[i];
                    final payload = _payloadOf(r);
                    final lvl = payload?.level ?? VerdictLevel.gray;
                    final ts = (r['ts'] as num?)?.toInt() ?? 0;
                    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
                    final petName = widget.pets?.nameOf((r['pet_id'] as num?)?.toInt());
                    return ListTile(
                      leading: _dot(lvl),
                      title: Text('${r['module']} · ${payload?.headline ?? '（解析失败）'}',
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                          '${dt.year}-${_p(dt.month)}-${_p(dt.day)} ${_p(dt.hour)}:${_p(dt.minute)}'
                          '${petName != null ? ' · $petName' : ''} · ${r['id']}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(r),
                    );
                  },
                            ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _dot(VerdictLevel v) {
    final c = switch (v) {
      VerdictLevel.red => Colors.red.shade700,
      VerdictLevel.yellow => Colors.amber.shade800,
      VerdictLevel.green => Colors.green.shade700,
      VerdictLevel.gray => Colors.grey.shade600,
    };
    return Container(width: 12, height: 12, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
  }

  CardPayload? _payloadOf(Map<String, dynamic> r) {
    try {
      final j = (jsonDecode(r['payload_json'] as String) as Map).cast<String, dynamic>();
      return CardPayload.fromJson(j);
    } catch (_) {
      return null;
    }
  }

  void _open(Map<String, dynamic> r) {
    final payload = _payloadOf(r);
    if (payload == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _HistoryCardPage(payload: payload, ledger: widget.ledger),
      ),
    );
  }

  Future<void> _export() async {
    final s = await widget.ledger.exportJson();
    if (!mounted) return;
    if (s == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('导出失败：账本未就绪')));
      return;
    }
    await Clipboard.setData(ClipboardData(text: s));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已复制账本 JSON（${s.length} 字符）到剪贴板')));
  }

  /// 「数据存到服务器」设置：填服务器地址（REST base）+ 可选 token。
  /// 填了就改走远端（HttpLedgerStore，数据在服务器上，卸载不丢）；清空则回本地。
  Future<void> _configureRemoteStore() async {
    final cur = widget.ledger.remoteConfig;
    final urlCtrl = TextEditingController(text: cur.baseUrl);
    final tokenCtrl = TextEditingController(text: cur.token);
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('数据存到服务器'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '可选：填写后端 REST 地址（MariaDB / PostgreSQL 均可），数据改存服务器，卸载重装不丢。\n'
              '留空 = 只用本机存储（SQLite / 浏览器本地）。',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: '服务器地址',
                hintText: 'https://api.example.com',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.url,
              autofillHints: const [AutofillHints.url],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: tokenCtrl,
              decoration: const InputDecoration(
                labelText: 'Token（可选）',
                border: OutlineInputBorder(),
              ),
              obscureText: true,
            ),
          ],
        ),
        actions: [
          if (cur.enabled)
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('改回本机存储'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (res == null) return;
    final base = res ? RemoteStoreConfig.normalizeBaseUrl(urlCtrl.text) : '';
    final token = res ? tokenCtrl.text.trim() : '';
    if (base.isNotEmpty && !(base.startsWith('http://') || base.startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('服务器地址需以 http:// 或 https:// 开头')));
      return;
    }
    if (mounted) {
      // 切换可能阻塞（远端探活），先给个提示
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('正在切换存储…')));
    }
    final err = await widget.ledger.setRemoteConfig(
        RemoteStoreConfig(baseUrl: base, token: token));
    if (!mounted) return;
    if (err == null) {
      // 存储换了：宠物档案等内存缓存要跟着从新存储重新读，否则首页还显示旧数据
      await widget.pets?.load();
      if (!mounted) return;
    }
    setState(_reload);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(err == null
            ? (base.isEmpty ? '已改回本机存储' : '已切换到服务器：$base')
            : err)));
  }

  Future<void> _import() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text;
    if (!mounted) return;
    if (text == null || text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('剪贴板为空：先把导出的 JSON 复制进来')));
      return;
    }
    final ok = await widget.ledger.importJson(text);
    if (!mounted) return;
    setState(_reload);
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ok ? '导入成功' : '导入失败：${widget.ledger.lastError ?? '冲突或格式不对'}')));
  }

  static String _p(int n) => n.toString().padLeft(2, '0');

}

/// 打开一张只读历史卡（复查提醒页、药表单「上次结论」都用它）
void openHistoryCard(BuildContext context, {required CardPayload payload, required LedgerController ledger}) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => _HistoryCardPage(payload: payload, ledger: ledger)),
  );
}

class _HistoryCardPage extends StatefulWidget {
  final CardPayload payload;
  final LedgerController ledger;
  const _HistoryCardPage({required this.payload, required this.ledger});

  @override
  State<_HistoryCardPage> createState() => _HistoryCardPageState();
}

class _HistoryCardPageState extends State<_HistoryCardPage> {
  List<Map<String, dynamic>> _feedback = const [];

  @override
  void initState() {
    super.initState();
    _loadFeedback();
  }

  Future<void> _loadFeedback() async {
    final f = await widget.ledger.listFeedback(widget.payload.cardId);
    if (mounted) setState(() => _feedback = f);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('历史卡 · ${widget.payload.module}')),
      body: Column(
        children: [
          Expanded(
            child: CardView(
              payload: widget.payload,
              onFeedback: _addFeedback,
            ),
          ),
          if (_feedback.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('反馈记录（${_feedback.length}）', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  ..._feedback.take(5).map((f) => Text('· ${f['observed']}${f['note'] != null ? ' — ${f['note']}' : ''}',
                      style: const TextStyle(fontSize: 12))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _addFeedback() async {
    final ctrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('记录反馈'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: ctrl, decoration: const InputDecoration(hintText: '观察到了什么（必填）')),
            TextField(controller: noteCtrl, decoration: const InputDecoration(hintText: '补充（可空）')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保存')),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await widget.ledger.addFeedback(
        cardId: widget.payload.cardId,
        observed: ctrl.text.trim(),
        note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
      );
      await _loadFeedback();
    }
  }
}
