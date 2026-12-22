// 玩中学 · 把 吃/药/训 的数学与阈值做成互动小游戏。
// 数据来自 game/game_data.dart（数值与依据只来自三册原文，公众端不出剂量）。
// 四类题型：快问快答 / 阈值判断 / 滑块匹配 / 步骤排序。

import 'package:flutter/material.dart';

import '../game/game_data.dart';

class GamesPage extends StatelessWidget {
  const GamesPage({super.key});

  static const Color _teal = Color(0xFF2E7D6B);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('玩中学')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _teal.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _teal.withValues(alpha: 0.25)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('把公式玩会', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _teal)),
                SizedBox(height: 4),
                Text('吃 / 药 / 训 三册的关键数值与红线，做成四组小游戏。答错会讲为什么——错的题才最值得记。',
                    style: TextStyle(fontSize: 12.5, height: 1.5, color: Color(0xFF5B6B62))),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (final set in gameSets)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                leading: CircleAvatar(
                  backgroundColor: _teal.withValues(alpha: 0.12),
                  child: Icon(_iconFor(set.icon), color: _teal),
                ),
                title: Text(set.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                subtitle: Text('${set.subtitle} · ${set.questions.length} 题'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => GamePlayPage(set: set)),
                ),
              ),
            ),
          const SizedBox(height: 6),
          const Text('提示：题目只考关系与阈值，不开具体用药剂量；任何治疗决定请由执业兽医作出。',
              style: TextStyle(fontSize: 11, color: Color(0xFF5B6B62), height: 1.5)),
        ],
      ),
    );
  }

  static IconData _iconFor(String key) => switch (key) {
        'bolt' => Icons.bolt,
        'flag' => Icons.flag_outlined,
        'tune' => Icons.tune,
        'list' => Icons.list_alt,
        _ => Icons.sports_esports_outlined,
      };
}

class GamePlayPage extends StatefulWidget {
  final GameSet set;
  const GamePlayPage({super.key, required this.set});

  @override
  State<GamePlayPage> createState() => _GamePlayPageState();
}

class _GamePlayPageState extends State<GamePlayPage> {
  int _index = 0;
  int _score = 0;
  int _correct = 0;
  int _combo = 0;
  List<int> _orderPicks = [];
  double? _sliderValue;
  bool? _answeredCorrect;
  String _feedback = '';
  bool _finished = false;

  static const Color _teal = Color(0xFF2E7D6B);

  GameQuestion get _q => widget.set.questions[_index];

  void _resetQuestion() {
    _orderPicks = [];
    _sliderValue = null;
    _answeredCorrect = null;
    _feedback = '';
  }

  void _next() {
    if (_index + 1 >= widget.set.questions.length) {
      setState(() => _finished = true);
    } else {
      setState(() {
        _index++;
        _resetQuestion();
      });
    }
  }

  void _submitChoice(int choice) {
    if (_answeredCorrect != null) return;
    final ok = choice == _q.answer;
    setState(() {
      _answeredCorrect = ok;
      if (ok) {
        _score += kGamePointsPerCorrect;
        _correct++;
        _combo++;
        _feedback = _combo >= 3 ? '答对了！连击 ×$_combo，状态正好。' : '答对了。';
      } else {
        _combo = 0;
        _feedback = '差一点——看下面的解析，错的题最值得记。';
      }
    });
  }

  void _submitSlider() {
    if (_answeredCorrect != null) return;
    // 默认值为 min（滑块显示的初值），允许直接确认
    final val = _sliderValue ?? _q.min ?? 0;
    final diff = (val - _q.target!).abs();
    final ok = diff <= (_q.tol ?? 0);
    setState(() {
      _answeredCorrect = ok;
      if (ok) {
        _score += kGamePointsPerCorrect;
        _correct++;
        _combo++;
        _feedback = '落进目标带！误差 ${diff.toStringAsFixed(2)}${_q.unit}。';
      } else {
        _combo = 0;
        _feedback = '偏出目标带 ${diff.toStringAsFixed(2)}${_q.unit}，看看解析里的阈值。';
      }
    });
  }

  void _pickOrder(int idx) {
    if (_answeredCorrect != null) return;
    if (_orderPicks.contains(idx)) return;
    setState(() => _orderPicks = [..._orderPicks, idx]);
  }

  void _submitOrder() {
    if (_answeredCorrect != null || _orderPicks.length != _q.options.length) return;
    final ok = _orderPicks.join(',') == (_q.orderAnswer ?? const <int>[]).join(',');
    setState(() {
      _answeredCorrect = ok;
      if (ok) {
        _score += kGamePointsPerCorrect;
        _correct++;
        _combo++;
        _feedback = '顺序全对！';
      } else {
        _combo = 0;
        _feedback = '顺序不对，看正确步骤与依据。';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) return _buildResult(context);
    final q = _q;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.set.title} · ${_index + 1}/${widget.set.questions.length}'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LinearProgressIndicator(
            value: (_index + 1) / widget.set.questions.length,
            color: _teal,
            backgroundColor: _teal.withValues(alpha: 0.12),
            minHeight: 6,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Chip(
                label: Text('${q.module} 册', style: const TextStyle(fontSize: 12)),
                backgroundColor: _teal.withValues(alpha: 0.10),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 8),
              Text('得分 $_score', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              if (_combo >= 2) ...[
                const SizedBox(width: 8),
                Text('连击 ×$_combo', style: const TextStyle(fontSize: 12, color: Colors.deepOrange)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(q.prompt, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.5)),
          const SizedBox(height: 16),
          _buildQuestion(context, q),
          const SizedBox(height: 16),
          if (_feedback.isNotEmpty) _buildFeedback(q),
        ],
      ),
    );
  }

  Widget _buildQuestion(BuildContext context, GameQuestion q) {
    switch (q.type) {
      case GameType.quiz:
      case GameType.judge:
        return Column(
          children: [
            ...List.generate(q.options.length, (i) {
              final picked = _answeredCorrect != null && i == q.answer;
              final wrong = _answeredCorrect == false && i == _selectedChoice;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: picked ? _teal : (wrong ? Colors.red.shade700 : null),
                      side: BorderSide(color: picked ? _teal : (wrong ? Colors.red.shade700 : Colors.grey.shade400)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      textStyle: const TextStyle(fontSize: 14.5),
                    ),
                    onPressed: _answeredCorrect != null ? null : () {
                      _selectedChoice = i;
                      _submitChoice(i);
                    },
                    child: Align(alignment: Alignment.centerLeft, child: Text('${String.fromCharCode(65 + i)}. ${q.options[i]}')),
                  ),
                ),
              );
            }),
          ],
        );
      case GameType.slider:
        final v = _sliderValue ?? q.min!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${q.min}${q.unit}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                Text('${v.toStringAsFixed(2)}${q.unit}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _teal)),
                Text('${q.max}${q.unit}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
            Slider(
              value: v,
              min: q.min!,
              max: q.max!,
              divisions: ((q.max! - q.min!) / q.step!).round(),
              label: '${v.toStringAsFixed(2)}${q.unit}',
              activeColor: _teal,
              onChanged: _answeredCorrect != null ? null : (x) => setState(() => _sliderValue = x),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _answeredCorrect != null ? null : _submitSlider,
                child: const Text('确认这个值'),
              ),
            ),
          ],
        );
      case GameType.order:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('按正确顺序依次点击：', style: TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 6),
            ...List.generate(q.options.length, (i) {
              final pos = _orderPicks.indexOf(i);
              final picked = pos >= 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: picked ? _teal : null,
                    side: BorderSide(color: picked ? _teal : Colors.grey.shade400),
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                    textStyle: const TextStyle(fontSize: 14),
                  ),
                  onPressed: _answeredCorrect != null ? null : () => _pickOrder(i),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('${picked ? '${pos + 1}. ' : '○ '}${q.options[i]}'),
                  ),
                ),
              );
            }),
            if (_orderPicks.isNotEmpty && _answeredCorrect == null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton(
                  onPressed: () => setState(() => _orderPicks = []),
                  child: const Text('清空重选'),
                ),
              ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _orderPicks.length == q.options.length && _answeredCorrect == null ? _submitOrder : null,
                child: Text('确认顺序（已选 ${_orderPicks.length}/${q.options.length}）'),
              ),
            ),
          ],
        );
    }
  }

  int? _selectedChoice;

  Widget _buildFeedback(GameQuestion q) {
    final ok = _answeredCorrect == true;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ok ? const Color(0x122E7D32) : const Color(0x12C62828),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ok ? Colors.green.shade400 : Colors.red.shade400),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_feedback, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ok ? Colors.green.shade800 : Colors.red.shade800)),
          const SizedBox(height: 6),
          Text(q.explain, style: const TextStyle(fontSize: 13, height: 1.55)),
          const SizedBox(height: 6),
          Text('依据：${q.ref}', style: const TextStyle(fontSize: 11, color: Color(0xFF5B6B62))),
          if (q.type == GameType.order) ...[
            const SizedBox(height: 8),
            Text('正确顺序：', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ...List.generate((q.orderAnswer ?? const <int>[]).length, (i) {
              final orig = q.orderAnswer![i];
              return Padding(
                padding: const EdgeInsets.only(top: 2, left: 6),
                child: Text('${i + 1}. ${q.options[orig]}', style: const TextStyle(fontSize: 12.5)),
              );
            }),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _next,
              child: Text(_index + 1 >= widget.set.questions.length ? '看总成绩' : '下一题'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResult(BuildContext context) {
    final total = widget.set.questions.length * kGamePointsPerCorrect;
    final pct = total == 0 ? 0.0 : _score / total;
    return Scaffold(
      appBar: AppBar(title: const Text('本轮成绩')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(pct >= 0.8 ? Icons.emoji_events : (pct >= 0.5 ? Icons.thumb_up : Icons.refresh),
                  size: 64, color: pct >= 0.8 ? Colors.amber.shade700 : _teal),
              const SizedBox(height: 12),
              Text('$_score / $total 分', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('答对 $_correct / ${widget.set.questions.length} 题 · 正确率 ${(pct * 100).round()}%',
                  style: const TextStyle(fontSize: 14, color: Color(0xFF5B6B62))),
              const SizedBox(height: 6),
              Text(pct >= 0.8 ? '很稳，阈值都记在手里了。' : (pct >= 0.5 ? '有基础，再过一遍错题。' : '别急，先回去看解释器，再来一局。'),
                  style: const TextStyle(fontSize: 13, color: Color(0xFF5B6B62))),
              const SizedBox(height: 24),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('返回游戏中心'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: () {
                      setState(() {
                        _index = 0;
                        _score = 0;
                        _correct = 0;
                        _combo = 0;
                        _finished = false;
                        _selectedChoice = null;
                        _resetQuestion();
                      });
                    },
                    child: const Text('再来一局'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
