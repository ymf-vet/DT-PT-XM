// 执业兽医考试预览：以历年真题与考试大纲为内容的游戏化复习。
// 题库来自 assets/exam/questions.json（公开网络整理的历年真题，非官方发布）；
// 大纲来自 assets/exam/syllabus.json（中国兽医协会 2025 版考试大纲）。

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../game/exam_data.dart';
import '../game/exam_logic.dart';

const Color _teal = Color(0xFF2E7D6B);
const Color _ink = Color(0xFF5B6B62);

/// 通用答题弹窗：返回 true 表示答对。
Future<bool?> askExamQuestion(BuildContext context, ExamQuestion q) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(q.stem, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${q.year} 年 · ${q.subject}${q.course.isEmpty ? '' : ' · ${q.course}'}',
                style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 10),
            ...List.generate(q.options.length, (i) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, i == q.answer),
                      child: Text('${String.fromCharCode(65 + i)}. ${q.options[i]}',
                          textAlign: TextAlign.left),
                    ),
                  ),
                )),
            const SizedBox(height: 6),
            Text('答案：${String.fromCharCode(65 + q.answer)}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _teal)),
            if (q.explain.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('解析：${q.explain}',
                  style: const TextStyle(fontSize: 11.5, color: _ink, height: 1.4)),
            ],
            const SizedBox(height: 6),
            Text('来源：${q.source}',
                style: const TextStyle(fontSize: 10.5, color: Colors.black45, height: 1.4)),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('跳过'))],
    ),
  );
}

/// 科目筛选条（基础 / 预防 / 临床 / 全部）。
class _SubjectFilter extends StatelessWidget {
  final List<String> subjects;
  final String? selected;
  final ValueChanged<String?> onChanged;
  const _SubjectFilter({required this.subjects, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('全部'),
            selected: selected == null,
            onSelected: (_) => onChanged(null),
          ),
          for (final s in subjects) ...[
            const SizedBox(width: 6),
            ChoiceChip(
              label: Text(s.replaceAll('科目', '')),
              selected: selected == s,
              onSelected: (_) => onChanged(s),
            ),
          ],
        ],
      ),
    );
  }
}

List<ExamQuestion> _filter(List<ExamQuestion> all, String? subject) =>
    subject == null ? all : all.where((q) => q.subject == subject).toList();

class ExamPreviewPage extends StatefulWidget {
  const ExamPreviewPage({super.key});
  @override
  State<ExamPreviewPage> createState() => _ExamPreviewPageState();
}

class _ExamPreviewPageState extends State<ExamPreviewPage> {
  ExamData? _data;
  Syllabus? _syllabus;
  String? _error;
  String? _subject;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await ExamData.load();
      Syllabus? syl;
      try {
        syl = await _loadSyllabus();
      } catch (_) {
        syl = null;
      }
      if (!mounted) return;
      setState(() {
        _data = data;
        _syllabus = syl;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('执业兽医考试预览')),
        body: Center(child: Text('题库加载失败：$_error')),
      );
    }
    final data = _data;
    if (data == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('执业兽医考试预览')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final counts = countBySubject(data.questions);
    final shown = _filter(data.questions, _subject);
    return Scaffold(
      appBar: AppBar(title: const Text('执业兽医考试预览')),
      body: Column(
        children: [
          _SubjectFilter(
            subjects: data.subjects,
            selected: _subject,
            onChanged: (s) => setState(() => _subject = s),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _teal.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _teal.withValues(alpha: 0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('用真题和大纲把复习变成游戏',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _teal)),
                      const SizedBox(height: 5),
                      Text(data.disclaimer,
                          style: const TextStyle(fontSize: 12.5, height: 1.5, color: _ink)),
                      const SizedBox(height: 5),
                      Text(
                          '真题 ${data.questions.length} 题 · 年份 ${data.years.join('、')} · '
                          '${counts.entries.map((e) => '${e.key.replaceAll('科目', '')}${e.value}').join(' / ')}'
                          '${_syllabus == null ? '' : ' · 大纲考点 ${_syllabus!.pointCount} 条'}',
                          style: const TextStyle(fontSize: 11, color: Colors.black45)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: Text('这个科目暂无收录题目')),
                  )
                else ...[
                  _mode(context, Icons.link, '连线配对（真题考点）',
                      '左边考点对应右边正确答案，答错会提示',
                      () => ExamMatchGame(questions: shown)),
                  _mode(context, Icons.grid_view, '真题消消乐',
                      '交换相邻格形成三连，触发一道真题',
                      () => ExamTileGame(questions: shown, data: data)),
                  _mode(context, Icons.blur_circular, '太极八卦阵',
                      '按科目选方位，答对真题才能点亮',
                      () => ExamBaguaGame(questions: shown)),
                  _mode(context, Icons.games, '答题贪吃蛇',
                      '吃到知识节点就要答对真题才能继续',
                      () => ExamSnakeGame(questions: shown)),
                ],
                if (_syllabus != null) ...[
                  const SizedBox(height: 6),
                  _mode(context, Icons.menu_book_outlined, '考试大纲（2025 版）',
                      '中国兽医协会兽医全科类大纲：${_syllabus!.courses.length} 门课程、${_syllabus!.pointCount} 条考点',
                      () => SyllabusPage(syllabus: _syllabus!)),
                ],
                const SizedBox(height: 10),
                const Text(
                    '真题整理自公开网络上的历年考试回忆版/整理版，可能存在错漏，仅供学习参考；以官方大纲与教材为准。',
                    style: TextStyle(fontSize: 11, color: _ink, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mode(BuildContext context, IconData icon, String title, String subtitle,
      Widget Function() build) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        leading: CircleAvatar(
          backgroundColor: _teal.withValues(alpha: 0.12),
          child: Icon(icon, color: _teal),
        ),
        title: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => build())),
      ),
    );
  }
}

/// 连线配对（真题考点 ↔ 正确答案）
class ExamMatchGame extends StatefulWidget {
  final List<ExamQuestion> questions;
  const ExamMatchGame({super.key, required this.questions});
  @override
  State<ExamMatchGame> createState() => _ExamMatchGameState();
}

class _ExamMatchGameState extends State<ExamMatchGame> {
  late List<ExamQuestion> _qs;
  late List<int> _left, _right;
  final Set<int> _matched = {};
  int? _sel;
  int _score = 0;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    final seed = DateTime.now().millisecondsSinceEpoch;
    _qs = pickQuestions(widget.questions, 5, seed);
    _left = List.generate(_qs.length, (i) => i)..shuffle(Random(seed + 1));
    _right = List.generate(_qs.length, (i) => i)..shuffle(Random(seed + 2));
    _matched.clear();
    _sel = null;
    _score = 0;
  }

  void _tapLeft(int i) {
    if (_matched.contains(_left[i])) return;
    setState(() => _sel = i);
  }

  void _tapRight(int i) {
    if (_matched.contains(_right[i]) || _sel == null) return;
    final ok = _left[_sel!] == _right[i];
    setState(() {
      if (ok) {
        _matched.add(_left[_sel!]);
        _matched.add(_right[i]);
        _score += 10;
      } else {
        _score = (_score - 2).clamp(0, 9999);
      }
      _sel = null;
    });
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('不是一对，再想想')));
    }
    if (_matched.length == _qs.length * 2 && mounted) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('连线完成'),
          content: Text('得分 $_score，全部配对正确。'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('好'))],
        ),
      );
    }
  }

  String _leftText(ExamQuestion q) {
    final course = q.course.isEmpty ? q.subject : q.course;
    final stem = q.stem.length > 14 ? q.stem.substring(0, 14) : q.stem;
    return '$course\n$stem';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('连线配对')),
      body: Column(
        children: [
          const SizedBox(height: 8),
          Text('得分 $_score · 已连 ${_matched.length ~/ 2}/${_qs.length}',
              style: const TextStyle(fontSize: 13, color: Colors.black54)),
          const SizedBox(height: 4),
          const Text('先点左边考点，再点右边对应的正确答案', style: TextStyle(fontSize: 12, color: Colors.black45)),
          const SizedBox(height: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(child: _column(left: true)),
                  const SizedBox(width: 10),
                  Expanded(child: _column(left: false)),
                ],
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () => setState(_reset),
            icon: const Icon(Icons.refresh),
            label: const Text('再来一局'),
          ),
        ],
      ),
    );
  }

  Widget _column({required bool left}) {
    final order = left ? _left : _right;
    return Column(
      children: [
        Text(left ? '考点（真题）' : '正确答案', style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 6),
        Expanded(
          child: ListView(
            children: [
              for (var i = 0; i < order.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(
                    height: left ? 84 : 76,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _matched.contains(order[i])
                            ? Colors.green.shade100
                            : (left && _sel == i ? _teal.withValues(alpha: 0.22) : null),
                        foregroundColor: Colors.black87,
                        padding: const EdgeInsets.all(6),
                      ),
                      onPressed: _matched.contains(order[i])
                          ? null
                          : () => left ? _tapLeft(i) : _tapRight(i),
                      child: Text(
                        left ? _leftText(_qs[order[i]]) : _qs[order[i]].options[_qs[order[i]].answer],
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 真题消消乐
class ExamTileGame extends StatefulWidget {
  final List<ExamQuestion> questions;
  final ExamData data;
  const ExamTileGame({super.key, required this.questions, required this.data});
  @override
  State<ExamTileGame> createState() => _ExamTileGameState();
}

class _ExamTileGameState extends State<ExamTileGame> {
  static const int size = 6;
  late List<String> _grid;
  late List<String> _cats;
  int? _first;
  int _score = 0;

  @override
  void initState() {
    super.initState();
    _cats = <String>{...widget.questions.map((q) => q.subject)}.toList()..sort();
    _reset();
  }

  void _reset() {
    _grid = buildTileGrid(_cats, size: size, seed: DateTime.now().millisecondsSinceEpoch);
    _first = null;
    _score = 0;
  }

  Future<void> _tap(int index) async {
    if (_first == null) {
      setState(() => _first = index);
      return;
    }
    final a = _first!;
    if (a == index) {
      setState(() => _first = null);
      return;
    }
    final hits = matchAfterSwap(_grid, size, a, index);
    if (hits.isEmpty) {
      setState(() => _first = index);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('没有三连，换一格试试')));
      }
      return;
    }
    final category = _grid[a];
    setState(() {
      final tmp = _grid[a];
      _grid[a] = _grid[index];
      _grid[index] = tmp;
      final rnd = Random(DateTime.now().microsecondsSinceEpoch);
      for (final h in hits) {
        _grid[h] = _cats[rnd.nextInt(_cats.length)];
      }
      _first = null;
    });
    final pool = widget.questions.where((q) => q.subject == category).toList();
    if (pool.isEmpty) return;
    final q = pickQuestions(pool, 1, DateTime.now().microsecondsSinceEpoch).first;
    final ok = await askExamQuestion(context, q);
    if (!mounted) return;
    setState(() => _score = ok == true ? _score + 10 : (_score - 3).clamp(0, 9999));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('真题消消乐')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text('得分 $_score · 交换相邻格形成三连触发真题',
                style: const TextStyle(fontSize: 13, color: Colors.black54)),
            const SizedBox(height: 10),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: size),
                itemCount: _grid.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.all(2),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: _first == i ? _teal.withValues(alpha: 0.25) : null,
                      foregroundColor: Colors.black87,
                    ),
                    onPressed: () => _tap(i),
                    child: Text(_grid[i].replaceAll('科目', ''), textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11)),
                  ),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => setState(_reset),
              icon: const Icon(Icons.refresh),
              label: const Text('重开'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 太极八卦阵：四个科目对应四个方位（不足八个时按实际科目数排布）。
class ExamBaguaGame extends StatefulWidget {
  final List<ExamQuestion> questions;
  const ExamBaguaGame({super.key, required this.questions});
  @override
  State<ExamBaguaGame> createState() => _ExamBaguaGameState();
}

class _ExamBaguaGameState extends State<ExamBaguaGame> {
  late List<String> _cats;
  final Set<int> _cleared = {};
  int _score = 0;

  @override
  void initState() {
    super.initState();
    _cats = baguaCategories(widget.questions);
  }

  Future<void> _open(int i) async {
    if (_cleared.contains(i)) return;
    final cat = _cats[i];
    final pool = widget.questions.where((q) => q.subject == cat).toList();
    if (pool.isEmpty) return;
    final q = pickQuestions(pool, 1, DateTime.now().microsecondsSinceEpoch + i).first;
    final ok = await askExamQuestion(context, q);
    if (!mounted) return;
    setState(() {
      if (ok == true) {
        _cleared.add(i);
        _score += 10;
      } else {
        _score = (_score - 2).clamp(0, 9999);
      }
    });
    if (_cleared.length == _cats.length && mounted) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('八卦阵已点亮'),
          content: Text('全部方位答对，得分 $_score。'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('好'))],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _cats.isEmpty ? 1 : _cats.length;
    return Scaffold(
      appBar: AppBar(title: const Text('太极八卦阵')),
      body: Column(
        children: [
          const SizedBox(height: 10),
          Text('得分 $_score · 点亮 ${_cleared.length}/${_cats.length} 个方位',
              style: const TextStyle(fontSize: 13, color: Colors.black54)),
          const SizedBox(height: 8),
          Expanded(
            child: Center(
              child: SizedBox(
                width: 330,
                height: 330,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    for (var i = 0; i < _cats.length; i++)
                      Positioned(
                        left: 120 + 108 * cos(i * 2 * pi / n - pi / 2),
                        top: 120 + 108 * sin(i * 2 * pi / n - pi / 2),
                        child: SizedBox(
                          width: 92,
                          height: 60,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  _cleared.contains(i) ? Colors.green.shade100 : null,
                              foregroundColor: Colors.black87,
                              padding: const EdgeInsets.all(4),
                            ),
                            onPressed: () => _open(i),
                            child: Text(_cats[i], textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 12)),
                          ),
                        ),
                      ),
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _teal.withValues(alpha: 0.10),
                        border: Border.all(color: _teal, width: 2),
                      ),
                      child: const Center(
                        child: Text('☯', style: TextStyle(fontSize: 44, color: _teal)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('答对方位才会点亮；题目均为历年真题。',
                style: TextStyle(fontSize: 11.5, color: _ink)),
          ),
        ],
      ),
    );
  }
}

/// 答题贪吃蛇
class ExamSnakeGame extends StatefulWidget {
  final List<ExamQuestion> questions;
  const ExamSnakeGame({super.key, required this.questions});
  @override
  State<ExamSnakeGame> createState() => _ExamSnakeGameState();
}

class _ExamSnakeGameState extends State<ExamSnakeGame> {
  static const int cols = 12, rows = 12;
  Timer? _timer;
  List<List<int>> _snake = [];
  List<int> _dir = [1, 0];
  List<int> _food = [8, 8];
  int _score = 0;
  bool _over = false;
  bool _paused = false;

  @override
  void initState() {
    super.initState();
    _reset();
    _timer = Timer.periodic(const Duration(milliseconds: 240), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _reset() {
    _snake = [
      [5, 5],
      [5, 4],
      [5, 3]
    ];
    _dir = [1, 0];
    _food = [8, 8];
    _score = 0;
    _over = false;
    _paused = false;
  }

  void _placeFood() {
    final rnd = Random(DateTime.now().microsecondsSinceEpoch);
    for (var i = 0; i < 60; i++) {
      final p = [rnd.nextInt(cols), rnd.nextInt(rows)];
      if (!_snake.any((s) => s[0] == p[0] && s[1] == p[1])) {
        _food = p;
        return;
      }
    }
  }

  Future<void> _tick() async {
    if (_over || _paused || !mounted) return;
    final next = snakeNext(_snake.first, _dir, cols, rows);
    if (snakeHitsBody(next, _snake.sublist(0, _snake.length - 1))) {
      setState(() => _over = true);
      return;
    }
    if (next[0] == _food[0] && next[1] == _food[1]) {
      _paused = true;
      final pool = widget.questions;
      if (pool.isEmpty) {
        setState(() => _paused = false);
        return;
      }
      final q = pickQuestions(pool, 1, DateTime.now().microsecondsSinceEpoch).first;
      final ok = await askExamQuestion(context, q);
      if (!mounted) return;
      setState(() {
        if (ok == true) {
          _snake.insert(0, next);
          _score += 10;
          _placeFood();
        } else {
          _over = true;
        }
        _paused = false;
      });
      return;
    }
    setState(() {
      _snake.insert(0, next);
      _snake.removeLast();
    });
  }

  void _turn(List<int> d) {
    if ((d[0] == -_dir[0] && d[1] == -_dir[1])) return;
    setState(() => _dir = d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('答题贪吃蛇')),
      body: Column(
        children: [
          const SizedBox(height: 8),
          Text('得分 $_score · 吃到知识节点需答对真题才能继续',
              style: const TextStyle(fontSize: 13, color: Colors.black54)),
          const SizedBox(height: 8),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols),
                  itemCount: cols * rows,
                  itemBuilder: (_, i) {
                    final x = i % cols, y = i ~/ cols;
                    final isHead = _snake.isNotEmpty && _snake[0][0] == x && _snake[0][1] == y;
                    final isBody = _snake.any((s) => s[0] == x && s[1] == y);
                    final isFood = _food[0] == x && _food[1] == y;
                    return Container(
                      margin: const EdgeInsets.all(1),
                      decoration: BoxDecoration(
                        color: isHead
                            ? _teal
                            : isBody
                                ? _teal.withValues(alpha: 0.45)
                                : isFood
                                    ? Colors.orange
                                    : const Color(0xFFF5F5F0),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          if (_over)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('游戏结束 · 得分 $_score',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: Colors.red)),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                IconButton(
                    onPressed: () => _turn([0, -1]), icon: const Icon(Icons.keyboard_arrow_up)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                        onPressed: () => _turn([-1, 0]),
                        icon: const Icon(Icons.keyboard_arrow_left)),
                    const SizedBox(width: 36),
                    IconButton(
                        onPressed: () => _turn([1, 0]),
                        icon: const Icon(Icons.keyboard_arrow_right)),
                  ],
                ),
                IconButton(
                    onPressed: () => _turn([0, 1]), icon: const Icon(Icons.keyboard_arrow_down)),
                TextButton.icon(
                  onPressed: () => setState(_reset),
                  icon: const Icon(Icons.refresh),
                  label: const Text('重开'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 考试大纲浏览页
class SyllabusPage extends StatelessWidget {
  final Syllabus syllabus;
  const SyllabusPage({super.key, required this.syllabus});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('考试大纲（2025 版）')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(syllabus.source,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('共 ${syllabus.courses.length} 门课程、${syllabus.pointCount} 条考点',
              style: const TextStyle(fontSize: 12, color: _ink)),
          const SizedBox(height: 12),
          for (final c in syllabus.courses)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ExpansionTile(
                title: Text(c.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: Text('${c.subject} · ${c.units.length} 个单元 · ${c.pointCount} 条要点',
                    style: const TextStyle(fontSize: 11.5)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  for (final u in c.units)
                    ExpansionTile(
                      title: Text(u.name, style: const TextStyle(fontSize: 13)),
                      subtitle: Text('${u.items.length} 个细目 · ${u.pointCount} 条要点',
                          style: const TextStyle(fontSize: 11)),
                      childrenPadding: const EdgeInsets.only(left: 12),
                      children: [
                        for (final it in u.items)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(it.name,
                                    style: const TextStyle(
                                        fontSize: 12.5, fontWeight: FontWeight.w500)),
                                for (final p in it.points)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2, left: 8),
                                    child: Text('· $p',
                                        style: const TextStyle(fontSize: 12, color: _ink)),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Future<Syllabus> _loadSyllabus() async {
  final raw = await rootBundle.loadString('assets/exam/syllabus.json');
  return Syllabus.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
}
