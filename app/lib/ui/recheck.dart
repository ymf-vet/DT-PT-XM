// 复查提醒页 + 首页提醒条：
// 从账本读卡 → 用 recheckFor 算复查节点 → 按 已到/即将/未到 分组。
// 不新增表：复查节点完全由卡面 + 参数包推导（可重算、可回放）。

import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/recheck.dart';
import '../data/ledger_controller.dart';
import '../data/pet_controller.dart';
import 'history.dart' show openHistoryCard;

class RecheckEntry {
  final Map<String, dynamic> row;
  final CardPayload payload;
  final RecheckInfo info;
  final RecheckStatus status;
  final String? petName;
  const RecheckEntry(this.row, this.payload, this.info, this.status, this.petName);
}

/// 从账本行算复查条目（按复查时间升序：已到期的排前面）。
List<RecheckEntry> buildRecheckEntries(
  List<Map<String, dynamic>> rows, {
  required int nowMs,
  Map<String, dynamic>? dt,
  Map<String, dynamic>? pt,
  Map<String, dynamic>? xm,
  String? Function(int?)? nameOf,
}) {
  final out = <RecheckEntry>[];
  for (final r in rows) {
    CardPayload p;
    Map<String, dynamic> inp;
    try {
      p = CardPayload.fromJson((jsonDecode(r['payload_json'] as String) as Map).cast<String, dynamic>());
      final raw = r['input_json'];
      inp = ((raw is String ? jsonDecode(raw) : raw) as Map? ?? const {}).cast<String, dynamic>();
    } catch (_) {
      continue;
    }
    final info = recheckFor(p, inp, dt: dt, pt: pt, xm: xm);
    if (info == null) continue;
    out.add(RecheckEntry(
      r,
      p,
      info,
      recheckStatus(info, nowMs),
      nameOf?.call((r['pet_id'] as num?)?.toInt()),
    ));
  }
  out.sort((a, b) => a.info.dueAtMs.compareTo(b.info.dueAtMs));
  return out;
}

class RecheckPage extends StatefulWidget {
  final LedgerController ledger;
  final PetController? pets;
  final Map<String, dynamic> dt;
  final Map<String, dynamic> pt;
  final Map<String, dynamic> xm;
  final int? nowMs;
  const RecheckPage({
    super.key,
    required this.ledger,
    this.pets,
    required this.dt,
    required this.pt,
    required this.xm,
    this.nowMs,
  });

  @override
  State<RecheckPage> createState() => _RecheckPageState();
}

class _RecheckPageState extends State<RecheckPage> {
  List<RecheckEntry>? _entries;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await widget.ledger.listCards(limit: 500);
    if (!mounted) return;
    setState(() {
      _entries = buildRecheckEntries(rows,
          nowMs: widget.nowMs ?? DateTime.now().millisecondsSinceEpoch,
          dt: widget.dt,
          pt: widget.pt,
          xm: widget.xm,
          nameOf: widget.pets?.nameOf);
    });
  }

  @override
  Widget build(BuildContext context) {
    final es = _entries;
    return Scaffold(
      appBar: AppBar(title: const Text('复查提醒')),
      body: es == null
          ? const Center(child: CircularProgressIndicator())
          : es.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('还没有需要复查的卡。\n红卡（立刻停用/就医）与灰卡不设复查提醒；\n黄/绿卡生成后这里会出现复查日期。',
                        textAlign: TextAlign.center),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    for (final e in es) _tile(context, e),
                    const SizedBox(height: 12),
                    const Text('口径：XM 13-相牧 T_micro（犬 21 日/猫 14 日）· DT 12-饲疗 E.1.4 有效期 30 d · PT 08-药疗 A.5.1 0.5×τ治（1.5 日）',
                        style: TextStyle(fontSize: 11, color: Colors.black45)),
                  ],
                ),
    );
  }

  Widget _tile(BuildContext context, RecheckEntry e) {
    final col = switch (e.status) {
      RecheckStatus.overdue => Colors.red.shade700,
      RecheckStatus.dueSoon => Colors.amber.shade800,
      RecheckStatus.upcoming => Colors.green.shade700,
    };
    final p = e.payload;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(Icons.event_repeat, color: col),
        title: Text('${p.module} · ${p.headline}', maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
            '${fmtRecheckDate(e.info.dueAtMs)} · ${recheckStatusText(e.info, DateTime.now().millisecondsSinceEpoch)}'
            '${e.petName != null ? ' · ${e.petName}' : ''}\n${e.info.note}',
            style: TextStyle(fontSize: 12, color: col)),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openHistoryCard(context, payload: p, ledger: widget.ledger),
      ),
    );
  }
}

/// 首页提醒条：有已到/即将复查的卡时显示；没有则不占位。
class RecheckBanner extends StatefulWidget {
  final LedgerController ledger;
  final PetController? pets;
  final Map<String, dynamic> dt;
  final Map<String, dynamic> pt;
  final Map<String, dynamic> xm;
  final int? nowMs;
  final int refreshTick;
  const RecheckBanner({
    super.key,
    required this.ledger,
    this.pets,
    required this.dt,
    required this.pt,
    required this.xm,
    this.nowMs,
    this.refreshTick = 0,
  });

  @override
  State<RecheckBanner> createState() => _RecheckBannerState();
}

class _RecheckBannerState extends State<RecheckBanner> {
  List<RecheckEntry> _es = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant RecheckBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick || oldWidget.nowMs != widget.nowMs) _load();
  }

  Future<void> _load() async {
    final rows = await widget.ledger.listCards(limit: 500);
    if (!mounted) return;
    final es = buildRecheckEntries(rows,
        nowMs: widget.nowMs ?? DateTime.now().millisecondsSinceEpoch,
        dt: widget.dt,
        pt: widget.pt,
        xm: widget.xm,
        nameOf: widget.pets?.nameOf);
    setState(() => _es = es);
  }

  @override
  Widget build(BuildContext context) {
    final due = _es.where((e) => e.status != RecheckStatus.upcoming).toList();
    if (due.isEmpty) return const SizedBox.shrink();
    final overdue = due.where((e) => e.status == RecheckStatus.overdue).length;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: (overdue > 0 ? Colors.red : Colors.amber).withValues(alpha: 0.14),
          child: Icon(Icons.event_repeat, color: overdue > 0 ? Colors.red.shade700 : Colors.amber.shade800),
        ),
        title: Text('复查提醒（${due.length}）',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        subtitle: Text(
            '${overdue > 0 ? '$overdue 张已到复查' : '有卡即将到复查'}：${due.first.payload.module} · ${due.first.payload.headline}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RecheckPage(
              ledger: widget.ledger,
              pets: widget.pets,
              dt: widget.dt,
              pt: widget.pt,
              xm: widget.xm,
            ),
          ),
        ),
      ),
    );
  }
}
