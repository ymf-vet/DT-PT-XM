// 宠物档案页：列表 + 新增/编辑（只增：同一 id 再存一版，rev+1）+ 设为当前。
// 档案只用于"带入表单 / 落卡关联"，不做诊断；字段全部可空（除物种）。

import 'package:flutter/material.dart';

import '../data/pet_controller.dart';

class PetsPage extends StatefulWidget {
  final PetController pets;
  const PetsPage({super.key, required this.pets});

  @override
  State<PetsPage> createState() => _PetsPageState();
}

class _PetsPageState extends State<PetsPage> {
  @override
  void initState() {
    super.initState();
    widget.pets.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('宠物档案')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add),
        label: const Text('新增档案'),
      ),
      body: ListenableBuilder(
        listenable: widget.pets,
        builder: (_, __) {
          final list = widget.pets.pets;
          if (!widget.pets.ledger.ready) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('账本未就绪，暂时不能存档案：\n${widget.pets.ledger.status}',
                    textAlign: TextAlign.center),
              ),
            );
          }
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('还没有宠物档案。\n建一个档案后，吃/药/训的表单会自动带入物种、体重、月龄。',
                    textAlign: TextAlign.center),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final p = list[i];
              final id = (p['id'] as num?)?.toInt();
              final isCur = id == widget.pets.currentId;
              final sp = p['species'] == 'cat' ? '猫' : '犬';
              final name = (p['name'] as String?)?.trim();
              final parts = <String>[
                sp,
                if ((p['breed'] as String?)?.trim().isNotEmpty == true) p['breed'],
                if (p['weight_kg'] != null) '${p['weight_kg']} kg',
                if (p['age_months'] != null) '${p['age_months']} 月龄',
                if (p['neutered'] == 1 || p['neutered'] == true) '已绝育',
              ];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: (isCur ? const Color(0xFF2E7D6B) : Colors.grey).withValues(alpha: 0.15),
                  child: Icon(sp == '猫' ? Icons.pets : Icons.pets_outlined,
                      color: isCur ? const Color(0xFF2E7D6B) : Colors.grey),
                ),
                title: Row(children: [
                  Flexible(child: Text((name == null || name.isEmpty) ? '未命名' : name,
                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                  if (isCur) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                          color: const Color(0xFF2E7D6B).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6)),
                      child: const Text('当前', style: TextStyle(fontSize: 10, color: Color(0xFF2E7D6B))),
                    ),
                  ],
                ]),
                subtitle: Text('${parts.join(' · ')}${p['rev'] != null ? ' · 第 ${p['rev']} 版' : ''}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (!isCur)
                    TextButton(
                      onPressed: () => widget.pets.setCurrent(id),
                      child: const Text('设为当前', style: TextStyle(fontSize: 12)),
                    ),
                  IconButton(
                    tooltip: '编辑（追加一版，不覆盖旧版）',
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: () => _edit(p),
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _edit(Map<String, dynamic>? existing) async {
    // 注意：不能每次 setState 都新建控制器——否则对话框里一刷新（如点"犬/猫"芯片），
    // 文本会被重置。所以只在 _edit 开头建一次。
    final nameCtrl = TextEditingController(text: (existing?['name'] as String?) ?? '');
    final breedCtrl = TextEditingController(text: (existing?['breed'] as String?) ?? '');
    final weightCtrl = TextEditingController(
        text: existing?['weight_kg'] != null ? '${existing!['weight_kg']}' : '');
    final ageCtrl = TextEditingController(
        text: existing?['age_months'] != null ? '${existing!['age_months']}' : '');
    final condCtrl = TextEditingController(text: (existing?['conditions'] as String?) ?? '');
    final foodCtrl = TextEditingController(text: (existing?['food'] as String?) ?? '');
    var species = (existing?['species'] as String?) ?? 'cat';
    var neutered = (existing?['neutered'] == 1 || existing?['neutered'] == true);
    final isNew = existing == null;

    final ok = await showDialog<bool>(
      context: context,
      // 点对话框外不关闭：避免填到一半误触遮罩丢掉输入
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isNew ? '新增宠物档案' : '编辑档案（追加一版，旧版保留）'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                ChoiceChip(
                  label: const Text('猫'),
                  selected: species == 'cat',
                  onSelected: (_) => setD(() => species = 'cat'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('犬'),
                  selected: species == 'dog',
                  onSelected: (_) => setD(() => species = 'dog'),
                ),
              ]),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: '名字（可空）')),
              TextField(controller: breedCtrl, decoration: const InputDecoration(labelText: '品种（可空）')),
              TextField(
                  controller: weightCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: '体重 kg（可空）')),
              TextField(
                  controller: ageCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '月龄（可空）')),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('已绝育'),
                value: neutered,
                onChanged: (v) => setD(() => neutered = v),
              ),
              TextField(controller: condCtrl, decoration: const InputDecoration(labelText: '既往病/注意（可空）')),
              TextField(controller: foodCtrl, decoration: const InputDecoration(labelText: '当前粮（可空）')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保存')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final w = double.tryParse(weightCtrl.text.trim());
    final a = int.tryParse(ageCtrl.text.trim());
    final id = await widget.pets.save(
      id: existing == null ? null : (existing['id'] as num?)?.toInt(),
      species: species,
      name: nameCtrl.text,
      breed: breedCtrl.text,
      weightKg: w,
      ageMonths: a,
      neutered: neutered,
      conditions: condCtrl.text,
      food: foodCtrl.text,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(id == null ? '保存失败：账本未就绪' : (isNew ? '档案已建立（#${id}）' : '已追加一版（#${id}）'))));
  }
}
