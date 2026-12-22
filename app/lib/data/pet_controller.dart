// PetController：宠物档案的薄胶水（ChangeNotifier）。
// 数据层 pet 表早已就绪（只增、rev 递增），这里只做：
//   - 列表（每个 id 取最新 rev）
//   - 保存（新档案 → addPet；已有 id → 再 addPet 一次，rev+1，旧 rev 不删）
//   - 当前档案（哪个宠物在出卡时带入表单 / 落卡时写 pet_id）
// 不改账本语义：没有删除、没有覆盖。

import 'package:flutter/foundation.dart';

import 'ledger_controller.dart';

class PetController extends ChangeNotifier {
  final LedgerController ledger;
  PetController(this.ledger);

  List<Map<String, dynamic>> _pets = const [];
  int? _currentId;
  bool _loaded = false;

  List<Map<String, dynamic>> get pets => _pets;
  int? get currentId => _currentId;
  bool get loaded => _loaded;

  Map<String, dynamic>? get current {
    if (_currentId == null) return null;
    for (final p in _pets) {
      if ((p['id'] as num?)?.toInt() == _currentId) return p;
    }
    return null;
  }

  /// 宠物名（历史列表用）；没有档案返回 null。
  String? nameOf(int? id) {
    if (id == null) return null;
    for (final p in _pets) {
      if ((p['id'] as num?)?.toInt() == id) {
        final n = (p['name'] as String?)?.trim();
        return (n == null || n.isEmpty) ? '未命名' : n;
      }
    }
    return null;
  }

  Future<void> load() async {
    final rows = await ledger.listPetsLatest();
    _pets = rows;
    _loaded = true;
    if (_currentId != null && !_pets.any((p) => (p['id'] as num?)?.toInt() == _currentId)) {
      _currentId = null;
    }
    _currentId ??= _pets.isEmpty ? null : (_pets.first['id'] as num?)?.toInt();
    notifyListeners();
  }

  void setCurrent(int? id) {
    _currentId = id;
    notifyListeners();
  }

  /// 保存档案。返回 pet id；账本未就绪时返回 null。
  /// [id] 为空 → 新建；否则在同一 id 上追加一版（rev 递增，只增不改）。
  Future<int?> save({
    int? id,
    required String species,
    String? name,
    String? breed,
    double? weightKg,
    int? ageMonths,
    bool neutered = false,
    String? conditions,
    String? food,
  }) async {
    final s = ledger.store;
    if (s == null) return null;
    final zCluster = species == 'cat' ? 'Z1.7' : 'Z1.6';
    try {
      final pid = await s.addPet(
        id: id,
        species: species,
        zCluster: zCluster,
        name: (name ?? '').trim().isEmpty ? null : name!.trim(),
        breed: (breed ?? '').trim().isEmpty ? null : breed!.trim(),
        weightKg: weightKg,
        ageMonths: ageMonths,
        neutered: neutered,
        conditions: (conditions ?? '').trim().isEmpty ? null : conditions!.trim(),
        food: (food ?? '').trim().isEmpty ? null : food!.trim(),
      );
      await load();
      _currentId = pid;
      notifyListeners();
      return pid;
    } catch (_) {
      return null;
    }
  }
}
