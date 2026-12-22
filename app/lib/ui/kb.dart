// 养宠知识库页：搜索 + 分类 + 条目详情（毒物/传染病/寄生虫/急症/症状/疾病/营养/养护/行为/读卡）。
// 数据源：A 通道 schema 2 统一包里的 kb 字段（热更）→ 回退 assets/kb/kb.json（内置）。
// 两者经 KbData.fromJson 走同一解析路径，热更后条目/版本即刻生效。

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

class KbEntry {
  final String id;
  final String cat;
  final String title;
  final List<String> aliases;
  final String species; // dog | cat | both
  final String summary;
  final List<String> signs;
  final List<String> redFlags;
  final List<String> dos;
  final List<String> donts;
  final String source;
  final String? url;
  final String ref;

  const KbEntry({
    required this.id,
    required this.cat,
    required this.title,
    required this.aliases,
    required this.species,
    required this.summary,
    required this.signs,
    required this.redFlags,
    required this.dos,
    required this.donts,
    required this.source,
    this.url,
    required this.ref,
  });

  factory KbEntry.fromJson(Map<String, dynamic> j) => KbEntry(
        id: j['id'] as String? ?? '',
        cat: j['cat'] as String? ?? '其他',
        title: j['title'] as String? ?? '',
        aliases: ((j['aliases'] as List?) ?? const []).map((e) => e.toString()).toList(),
        species: j['species'] as String? ?? 'both',
        summary: j['summary'] as String? ?? '',
        signs: ((j['signs'] as List?) ?? const []).map((e) => e.toString()).toList(),
        redFlags: ((j['red_flags'] as List?) ?? const []).map((e) => e.toString()).toList(),
        dos: ((j['do'] as List?) ?? const []).map((e) => e.toString()).toList(),
        donts: ((j['dont'] as List?) ?? const []).map((e) => e.toString()).toList(),
        source: j['source'] as String? ?? '',
        url: j['url'] as String?,
        ref: j['ref'] as String? ?? '',
      );

  String get speciesLabel => switch (species) {
        'dog' => '犬',
        'cat' => '猫',
        'livestock' => '家畜',
        _ => '犬猫',
      };

  /// 是否匹配查询（标题 / 别名 / 摘要 / 症状 / 分类）
  bool matches(String q) {
    final t = q.trim().toLowerCase();
    if (t.isEmpty) return true;
    final hay = [title, cat, speciesLabel, summary, ...aliases, ...signs].join(' ').toLowerCase();
    return hay.contains(t);
  }
}

class KbData {
  final String version;
  final String disclaimer;
  final String licenseNote;
  final List<KbEntry> entries;
  const KbData({
    required this.version,
    required this.disclaimer,
    required this.licenseNote,
    required this.entries,
  });

  /// 解析内置或热更包里的 kb JSON（同一入口，避免两条路径行为不一致）。
  static KbData fromJson(Map<String, dynamic> j) => KbData(
        version: j['version'] as String? ?? 'kb-0.0.0',
        disclaimer: j['disclaimer'] as String? ?? '',
        licenseNote: j['license_note'] as String? ?? '',
        entries: ((j['entries'] as List?) ?? const [])
            .map((e) => KbEntry.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );

  /// 仅从 assets 读内置知识库（无热更包时的兜底）。
  static Future<KbData> load() async {
    final raw = await rootBundle.loadString('assets/kb/kb.json');
    return fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
  }

  /// 按分类分组，保持出现顺序
  Map<String, List<KbEntry>> get byCategory {
    final out = <String, List<KbEntry>>{};
    for (final e in entries) {
      out.putIfAbsent(e.cat, () => []).add(e);
    }
    return out;
  }
}

/// 从卡面文本找相关 KB 条目（标题/别名命中）。
/// 规则：中文/含中文的键直接按子串匹配；纯 ASCII 键（如 CKD、DM、G01）要求词边界，
/// 避免 "DM"（干物质）误命中糖尿病/退行性脊髓病、"fat" 误命中脂肪等。
List<KbEntry> kbRelatedFor(List<KbEntry> entries, String text, {int limit = 3}) {
  final hits = <KbEntry>[];
  for (final e in entries) {
    final keys = [e.title, ...e.aliases];
    if (keys.any((k) => _kbKeyHit(text, k))) hits.add(e);
    if (hits.length >= limit) break;
  }
  return hits;
}

bool _kbKeyHit(String text, String key) {
  if (key.length < 2) return false;
  final ascii = key.codeUnits.every((c) => c < 128);
  if (!ascii) return text.contains(key);
  // 纯 ASCII：要求前后不是字母/数字（词边界），大小写不敏感
  final re = RegExp('(?<![A-Za-z0-9])${RegExp.escape(key)}(?![A-Za-z0-9])',
      caseSensitive: false);
  return re.hasMatch(text);
}

class KbPage extends StatefulWidget {
  final KbData data;
  final String? initialQuery;
  /// 打开详情的回调（由外层注入「跳药表单」等联动动作）；为空则不显示联动按钮。
  final void Function(KbEntry entry)? onOpenDetail;
  const KbPage({super.key, required this.data, this.initialQuery, this.onOpenDetail});

  @override
  State<KbPage> createState() => _KbPageState();
}

class _KbPageState extends State<KbPage> {
  late TextEditingController _q;
  String _cat = '全部';

  @override
  void initState() {
    super.initState();
    _q = TextEditingController(text: widget.initialQuery ?? '');
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cats = ['全部', ...widget.data.byCategory.keys];
    final filtered = widget.data.entries
        .where((e) => (_cat == '全部' || e.cat == _cat) && e.matches(_q.text))
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text('养宠知识库 · ${widget.data.entries.length} 条')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _q,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: '搜：巧克力、猫瘟、尿闭、驱虫…',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: _q.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _q.clear()),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              children: [
                for (final c in cats)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('$c ${c == '全部' ? widget.data.entries.length : (widget.data.byCategory[c]?.length ?? 0)}',
                          style: const TextStyle(fontSize: 12)),
                      selected: _cat == c,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _cat = c),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('没找到相关条目。\n换个词试试，或直接用药/吃/训表单问。', textAlign: TextAlign.center))
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: filtered.length + 1,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      if (i == filtered.length) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            '${widget.data.disclaimer}\n${widget.data.licenseNote}',
                            style: const TextStyle(fontSize: 11, color: Colors.black45),
                          ),
                        );
                      }
                      final e = filtered[i];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: _catColor(e.cat).withValues(alpha: 0.14),
                          child: Icon(_catIcon(e.cat), size: 16, color: _catColor(e.cat)),
                        ),
                        title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${e.cat} · ${e.speciesLabel} · ${e.summary}',
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => KbDetailPage(
                              entry: e,
                              data: widget.data,
                              onAskDrug: widget.onOpenDetail == null ? null : () => widget.onOpenDetail!(e),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  static Color _catColor(String cat) => switch (cat) {
        '品种' => Colors.brown.shade600,
        '生命周期' => Colors.deepPurple.shade600,
        '毒物' => Colors.red.shade700,
        '急症' => Colors.deepOrange.shade700,
        '传染病' => Colors.purple.shade600,
        '寄生虫' => Colors.teal.shade700,
        '症状' => Colors.amber.shade800,
        '疾病' => Colors.blue.shade700,
        '营养' => Colors.green.shade700,
        '行为' => Colors.indigo.shade600,
        '养护' => Colors.cyan.shade700,
        '读卡' => Colors.blueGrey.shade600,
        '家畜' => Colors.green.shade800,
        _ => Colors.grey.shade700,
      };

  static IconData _catIcon(String cat) => switch (cat) {
        '品种' => Icons.pets,
        '生命周期' => Icons.timeline,
        '毒物' => Icons.warning_amber_rounded,
        '急症' => Icons.emergency_outlined,
        '传染病' => Icons.coronavirus_outlined,
        '寄生虫' => Icons.bug_report_outlined,
        '症状' => Icons.sick_outlined,
        '疾病' => Icons.local_hospital_outlined,
        '营养' => Icons.restaurant_outlined,
        '行为' => Icons.pets_outlined,
        '养护' => Icons.vaccines_outlined,
        '读卡' => Icons.menu_book_outlined,
        '家畜' => Icons.eco_outlined,
        _ => Icons.article_outlined,
      };
}

class KbDetailPage extends StatelessWidget {
  final KbEntry entry;
  final KbData data;
  /// 毒物条目的「症状自查 / 问药」联动：由外层跳到药疗表单并带入药名。
  final VoidCallback? onAskDrug;
  const KbDetailPage({super.key, required this.entry, required this.data, this.onAskDrug});

  @override
  Widget build(BuildContext context) {
    final col = _KbPageState._catColor(entry.cat);
    return Scaffold(
      appBar: AppBar(title: Text(entry.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Chip(
              label: Text('${entry.cat} · ${entry.speciesLabel}', style: TextStyle(fontSize: 12, color: col)),
              backgroundColor: col.withValues(alpha: 0.10),
              side: BorderSide(color: col.withValues(alpha: 0.4)),
              visualDensity: VisualDensity.compact,
            ),
          ]),
          const SizedBox(height: 6),
          Text(entry.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(entry.summary, style: const TextStyle(fontSize: 15, height: 1.5)),
          if (entry.cat == '毒物' && onAskDrug != null) ...[
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: onAskDrug,
              icon: const Icon(Icons.medication_outlined, size: 18),
              label: const Text('症状自查 / 问药（跳药疗表单）'),
            ),
            const Text('带入本条名称，只查禁忌与红线；公众端不出剂量。',
                style: TextStyle(fontSize: 11, color: Colors.black45)),
          ],
          if (entry.signs.isNotEmpty) ...[
            const SizedBox(height: 14),
            _block('常见表现', Icons.visibility_outlined, Colors.blueGrey, entry.signs),
          ],
          if (entry.redFlags.isNotEmpty) ...[
            const SizedBox(height: 10),
            _block('立刻就医 / 红线', Icons.emergency_outlined, Colors.red.shade700, entry.redFlags, strong: true),
          ],
          if (entry.dos.isNotEmpty) ...[
            const SizedBox(height: 10),
            _block('现在可以做的', Icons.check_circle_outline, Colors.green.shade700, entry.dos),
          ],
          if (entry.donts.isNotEmpty) ...[
            const SizedBox(height: 10),
            _block('不要做', Icons.block, Colors.deepOrange.shade700, entry.donts),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('来源：${entry.source}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
              if (entry.ref.isNotEmpty)
                Text('原文依据：${entry.ref}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
              if (entry.url != null)
                Text(entry.url!, style: const TextStyle(fontSize: 11, color: Colors.blue)),
            ]),
          ),
          const SizedBox(height: 12),
          Text(data.disclaimer, style: const TextStyle(fontSize: 11, color: Colors.black45)),
          Text(data.licenseNote, style: const TextStyle(fontSize: 11, color: Colors.black45)),
        ],
      ),
    );
  }

  Widget _block(String title, IconData icon, Color color, List<String> lines, {bool strong = false}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: strong ? 0.10 : 0.06),
        border: Border.all(color: color.withValues(alpha: strong ? 0.55 : 0.3), width: strong ? 1.4 : 1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
        ]),
        const SizedBox(height: 4),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text('· $l', style: const TextStyle(fontSize: 13, height: 1.4)),
          ),
      ]),
    );
  }
}
