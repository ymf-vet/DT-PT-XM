// 执业兽医考试预览小游戏的纯逻辑（无 Flutter 依赖，便于单测）。
import 'dart:math';

import 'exam_data.dart';

/// 按种子抽题；不足 count 时返回全部。
List<ExamQuestion> pickQuestions(List<ExamQuestion> questions, int count, int seed) {
  final pool = List<ExamQuestion>.of(questions)..shuffle(Random(seed));
  return pool.take(count.clamp(0, pool.length)).toList();
}

/// 从一个科目的真题里生成连线对：考点（课程）↔ 正确答案选项。
/// 这样连线游戏也是「真题知识」，不是凭空编的。
List<ExamPair> pairsFromQuestions(List<ExamQuestion> questions, {int max = 40}) {
  final out = <ExamPair>[];
  for (final q in questions) {
    final left = q.course.isNotEmpty ? q.course : q.subject;
    final head = q.stem.length > 10 ? q.stem.substring(0, 10) : q.stem;
    final leftKey = '$left·$head';
    out.add(ExamPair(
      left: leftKey,
      right: q.options[q.answer],
      category: q.subject,
      ref: q.id,
      year: q.year,
    ));
    if (out.length >= max) break;
  }
  return out;
}

/// 按种子取不重复的若干连线对。
List<ExamPair> pickPairs(List<ExamPair> pairs, int count, int seed) {
  final pool = List<ExamPair>.of(pairs)..shuffle(Random(seed));
  return pool.take(count.clamp(0, pool.length)).toList();
}

/// 生成消消乐网格：用科目做棋子（≥3 类才会消）。
List<String> buildTileGrid(List<String> cats, {int size = 6, int seed = 1}) {
  final rnd = Random(seed);
  if (cats.isEmpty) return List<String>.filled(size * size, '基础科目');
  return List<String>.generate(size * size, (_) => cats[rnd.nextInt(cats.length)]);
}

List<int> _lineAt(List<String> grid, int size, int index) {
  final r = index ~/ size;
  final c = index % size;
  final token = grid[index];
  final out = <int>{};
  var left = c;
  while (left > 0 && grid[r * size + left - 1] == token) left--;
  var right = c;
  while (right < size - 1 && grid[r * size + right + 1] == token) right++;
  if (right - left + 1 >= 3) {
    for (var i = left; i <= right; i++) out.add(r * size + i);
  }
  var up = r;
  while (up > 0 && grid[(up - 1) * size + c] == token) up--;
  var down = r;
  while (down < size - 1 && grid[(down + 1) * size + c] == token) down++;
  if (down - up + 1 >= 3) {
    for (var i = up; i <= down; i++) out.add(i * size + c);
  }
  return out.toList()..sort();
}

/// 交换后是否形成三连；返回被消除的格子索引（空则无消除）。
List<int> matchAfterSwap(List<String> grid, int size, int a, int b) {
  if ((a - b).abs() != 1 && (a - b).abs() != size) return const [];
  final r = a ~/ size, c = a % size;
  final r2 = b ~/ size, c2 = b % size;
  if (((a - b).abs() == 1 && r != r2) || ((a - b).abs() == size && c != c2)) return const [];
  final next = List<String>.of(grid);
  final tmp = next[a];
  next[a] = next[b];
  next[b] = tmp;
  final hits = <int>{..._lineAt(next, size, a), ..._lineAt(next, size, b)};
  return hits.toList()..sort();
}

/// 贪吃蛇下一步（穿墙从另一侧出现），返回新头坐标。
List<int> snakeNext(List<int> head, List<int> dir, int cols, int rows) => [
      (head[0] + dir[0] + cols) % cols,
      (head[1] + dir[1] + rows) % rows,
    ];

/// 蛇头是否撞到自身（不含尾巴，因为下一步尾巴会挪走）。
bool snakeHitsBody(List<int> head, List<List<int>> body) =>
    body.any((p) => p[0] == head[0] && p[1] == head[1]);

/// 八卦阵八个方位（用于界面展示）。
List<String> baguaCategories(List<ExamQuestion> questions) {
  final cats = <String>{...questions.map((q) => q.subject)}.toList()..sort();
  return cats.take(8).toList();
}

/// 按科目统计每科题数。
Map<String, int> countBySubject(List<ExamQuestion> questions) {
  final m = <String, int>{};
  for (final q in questions) {
    m[q.subject] = (m[q.subject] ?? 0) + 1;
  }
  return m;
}
