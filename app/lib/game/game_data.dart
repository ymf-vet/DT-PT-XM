// 玩中学 · 题库：把 吃/药/训 三册的数学与阈值做成可交互的小游戏。
// 四类型：quiz 快问快答 / judge 阈值三档判断 / slider 滑块匹配 / order 步骤排序。
// 数值与依据只来自三册原文（12-饲疗 D 系 / 08-药疗 1、B 系 / 13-相牧 F、G 系）。
// 公众端不出剂量：题干与解析不出现具体给药剂量。

part 'game_data_more.dart';
part 'game_data_more2.dart';
part 'game_data_more3.dart';
part 'game_data_more4.dart';

enum GameType { quiz, judge, slider, order }

class GameQuestion {
  final String id;
  final GameType type;
  final String module; // DT / PT / XM / 综合
  final String prompt;
  final List<String> options; // quiz: 选项；judge: 三档；order: 打乱后的步骤
  final int answer; // quiz/judge: 正确索引；order: 用 orderAnswer
  final List<int>? orderAnswer; // order: 正确顺序（对应 options 的原索引）
  final double? min;
  final double? max;
  final double? step;
  final double? target;
  final double? tol;
  final String unit;
  final String explain;
  final String ref;

  const GameQuestion({
    required this.id,
    required this.type,
    required this.module,
    required this.prompt,
    this.options = const [],
    this.answer = 0,
    this.orderAnswer,
    this.min,
    this.max,
    this.step,
    this.target,
    this.tol,
    this.unit = '',
    required this.explain,
    required this.ref,
  });

  const GameQuestion.quiz({
    required String id,
    required String module,
    required String prompt,
    required List<String> options,
    required int answer,
    required String explain,
    required String ref,
  }) : type = GameType.quiz,
       id = id, module = module, prompt = prompt, options = options, answer = answer,
       orderAnswer = null, min = null, max = null, step = null, target = null, tol = null,
       unit = '', explain = explain, ref = ref;

  const GameQuestion.judge({
    required String id,
    required String module,
    required String prompt,
    required List<String> options,
    required int answer,
    required String explain,
    required String ref,
  }) : type = GameType.judge,
       id = id, module = module, prompt = prompt, options = options, answer = answer,
       orderAnswer = null, min = null, max = null, step = null, target = null, tol = null,
       unit = '', explain = explain, ref = ref;

  const GameQuestion.slider({
    required String id,
    required String module,
    required String prompt,
    required double min,
    required double max,
    required double step,
    required double target,
    required double tol,
    required String unit,
    required String explain,
    required String ref,
  }) : type = GameType.slider,
       id = id, module = module, prompt = prompt, options = const [], answer = 0,
       orderAnswer = null, min = min, max = max, step = step, target = target, tol = tol,
       unit = unit, explain = explain, ref = ref;

  const GameQuestion.order({
    required String id,
    required String module,
    required String prompt,
    required List<String> steps,
    required List<int> orderAnswer,
    required String explain,
    required String ref,
  }) : type = GameType.order,
       id = id, module = module, prompt = prompt, options = steps, answer = 0,
       orderAnswer = orderAnswer, min = null, max = null, step = null, target = null, tol = null,
       unit = '', explain = explain, ref = ref;
}

class GameSet {
  final String key;
  final String title;
  final String subtitle;
  final String icon; // 用于选择图标
  final List<GameQuestion> questions;
  const GameSet({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.questions,
  });
}

const List<GameSet> gameSets = [
  GameSet(
    key: 'quiz',
    title: '快问快答',
    subtitle: '三册公式与阈值，四选一',
    icon: 'bolt',
    questions: [
      GameQuestion.quiz(
        id: 'q_rer',
        module: '吃',
        prompt: '静息代谢 RER = 70 × BW^?，Kleiber 公式里的指数是多少？',
        options: ['0.5', '0.75', '1.0', '1.25'],
        answer: 1,
        explain: 'RER = 70 × 体重^0.75。体重翻倍，静息能量只增加到约 1.68 倍，不是翻倍——这是异速缩放。',
        ref: '12-饲疗 D.1.2.1 / 08-药疗 1.1.1',
      ),
      GameQuestion.quiz(
        id: 'q_water',
        module: '吃',
        prompt: '只喂干粮的猫，建议每日饮水约多少 ml/kg？',
        options: ['20–40', '50–70', '60–80', '100–120'],
        answer: 2,
        explain: '干粮猫建议 60–80 ml/kg·日；湿粮猫因食物含水，额外饮水可降到 20–40 ml/kg。CKD 猫要求更高。',
        ref: '12-饲疗 D.1.3.1 / water.cat_dry_ml_per_kg',
      ),
      GameQuestion.quiz(
        id: 'q_bcs',
        module: '吃',
        prompt: '体况评分 BCS 九分制里，理想体况是几分？',
        options: ['3 分', '4 分', '5 分', '6 分'],
        answer: 2,
        explain: '5 分：肋骨可摸到但不易见、看得见腰线。猫偏瘦或超重都偏离理想带。',
        ref: '12-饲疗 D.2 / 解释器 bcs',
      ),
      GameQuestion.quiz(
        id: 'q_apap',
        module: '药',
        prompt: '猫误食对乙酰氨基酚（泰诺/扑热息痛），属于哪一级？',
        options: ['可以自行观察', '慎用', '绝对禁忌', '减量可用'],
        answer: 2,
        explain: '猫缺乏功能性 UGT1A6/1A9，可致高铁血红蛋白血症——不是剂量问题，是绝对禁忌，立即就医。',
        ref: '08-药疗 B.7.3 F01 / 解释器 acetaminophen',
      ),
      GameQuestion.quiz(
        id: 'q_halflife',
        module: '药',
        prompt: '药物半衰期（t½）指血药浓度降到多少所需的时间？',
        options: ['10%', '25%', '50%', '90%'],
        answer: 2,
        explain: '每过一个半衰期减半；约五个半衰期后基本清除。老龄动物清除变慢，易蓄积。',
        ref: '08-药疗 1.1.5 / 解释器 half_life',
      ),
      GameQuestion.quiz(
        id: 'q_session',
        module: '训',
        prompt: '一节课时的上限，应取下面哪项？',
        options: ['只看体力 L_phys', '只看注意力 L_att', '两者之和', '两者的较小值'],
        answer: 3,
        explain: '课时上限 = min(L_phys, L_att)：体力够但注意力耗尽，也要停。老龄动物 L_att 还要打折。',
        ref: '13-相牧 session / 解释器 session',
      ),
      GameQuestion.quiz(
        id: 'q_heat',
        module: '训',
        prompt: '环境温度超过多少摄氏度应停止训练？',
        options: ['24 °C', '28 °C', '32 °C', '35 °C'],
        answer: 1,
        explain: '犬猫几乎不出汗，主要靠呼吸道散热；T_a > 28 °C 停训，先防热应激。',
        ref: '13-相牧 heat_rule / 解释器 heat',
      ),
      GameQuestion.quiz(
        id: 'q_neuter',
        module: '药',
        prompt: '老龄猫（>9 岁）用药上需要注意什么？',
        options: ['按成年剂量即可', '肝肾清除下降，需兽医收紧评估', '药效更快，可减次数', '无需特别处理'],
        answer: 1,
        explain: '老龄动物肾小球滤过率降低、肝代谢减缓，剂量上限需收紧，优先温和方案并监测。',
        ref: '08-药疗 1.1.5 / B.8.1',
      ),
      ..._moreQuiz,
      ..._moreQuiz3,
      ..._moreQuiz4,
      ..._moreQuiz5,
    ],
  ),
  GameSet(
    key: 'judge',
    title: '阈值判断',
    subtitle: '给情境，判断落在绿/黄/红哪档',
    icon: 'flag',
    questions: [
      GameQuestion.judge(
        id: 'j_heat',
        module: '训',
        prompt: '气温 30 °C，准备带犬户外跑步 30 分钟。',
        options: ['绿 · 可以', '黄 · 缩短', '红 · 停止'],
        answer: 2,
        explain: '30 °C 已超过 28 °C 停训线，犬猫靠呼吸道散热，此时长跑有热应激风险。',
        ref: '13-相牧 heat_rule',
      ),
      GameQuestion.judge(
        id: 'j_ckd',
        module: '吃',
        prompt: '猫 CKD 早期，每日饮水约 65 ml/kg。',
        options: ['绿 · 达标', '黄 · 临界', '红 · 不足'],
        answer: 0,
        explain: 'CKD 早期要求 ≥60 ml/kg·日，65 达标；晚期要求 ≥80。同时看尿团数量。',
        ref: '12-饲疗 F.6.2 / water.cat_ckd_early_min_ml_per_kg',
      ),
      GameQuestion.judge(
        id: 'j_growth',
        module: '训',
        prompt: '8 月龄大型犬，安排高冲击跳跃训练。',
        options: ['绿 · 可以', '黄 · 缩短', '红 · 停止'],
        answer: 2,
        explain: '生长板未闭合前高冲击会伤骨；大型犬保守到约 18 月龄才解除限制，期只做低冲击玩耍。',
        ref: '13-相牧 G01',
      ),
      GameQuestion.judge(
        id: 'j_puppy',
        module: '药',
        prompt: '4 月龄以下幼犬需要用药（须兽医指导）。',
        options: ['绿 · 按成人量', '黄 · 从低起点缓慢调', '红 · 完全禁用'],
        answer: 1,
        explain: '幼龄血脑屏障与肝肾代谢酶未成熟，从最低推荐起点、缓慢调整，必须由兽医指导。',
        ref: '08-药疗 1.1.5 / age_stages.infant',
      ),
      GameQuestion.judge(
        id: 'j_bcs',
        module: '吃',
        prompt: '犬体况评分 BCS = 7 分（肋骨难摸、腰线消失）。',
        options: ['绿 · 理想', '黄 · 偏瘦', '红 · 超重'],
        answer: 2,
        explain: '6–9 分为超重，糖尿病与关节负荷上升；减重须循序渐进，猫不可骤然绝食。',
        ref: '12-饲疗 D.2',
      ),
      GameQuestion.judge(
        id: 'j_flood',
        module: '训',
        prompt: '把怕打雷的犬直接带到雷声最大的环境里"适应"。',
        options: ['绿 · 有效', '黄 · 看情况', '红 · 洪水法禁用'],
        answer: 2,
        explain: '这是洪水法：直接越过恐惧阈值，会造成僵住、逃避或攻击，恐惧反而固着。应做系统脱敏。',
        ref: '13-相牧 F.7 G09 / 解释器 fear',
      ),
      ..._moreJudge,
      ..._moreJudge3,
      ..._moreJudge4,
      ..._moreJudge5,
    ],
  ),
  GameSet(
    key: 'slider',
    title: '滑块匹配',
    subtitle: '拖动滑块，把数值落进目标带',
    icon: 'tune',
    questions: [
      GameQuestion.slider(
        id: 's_allometry',
        module: '吃',
        prompt: '异速缩放：单位体重代谢随体重的指数大约是？',
        min: 0.4, max: 1.0, step: 0.05, target: 0.75, tol: 0.06, unit: '',
        explain: 'RER ∝ BW^0.75，所以单位体重代谢 ∝ BW^-0.25。指数 0.75 是 Kleiber 公式的核心。',
        ref: '12-饲疗 D.1.2.1',
      ),
      GameQuestion.slider(
        id: 's_heat',
        module: '训',
        prompt: '训练必须停止的环境温度阈值是多少 °C？',
        min: 20, max: 36, step: 1, target: 28, tol: 1, unit: ' °C',
        explain: 'T_a > 28 °C 停训。犬猫几乎不出汗，高温下靠呼吸道散热，容易热应激。',
        ref: '13-相牧 heat_rule',
      ),
      GameQuestion.slider(
        id: 's_ckd',
        module: '吃',
        prompt: '猫 CKD 晚期每日饮水最低要求约多少 ml/kg？',
        min: 20, max: 120, step: 5, target: 80, tol: 5, unit: ' ml/kg',
        explain: 'CKD 早期 ≥60、晚期 ≥80 ml/kg·日；优先湿粮 + 多放水碗，观察尿团 ≥3–4 个/日。',
        ref: '12-饲疗 F.6.2',
      ),
      GameQuestion.slider(
        id: 's_social',
        module: '训',
        prompt: '幼犬社会化敏感期大约到几周结束？',
        min: 4, max: 24, step: 1, target: 14, tol: 2, unit: ' 周',
        explain: '犬约 3–14 周、猫约 2–7 周。窗口内正向暴露收益最大，逾期恐惧更易固着。',
        ref: '13-相牧 F.7.1 / learning_sensitive',
      ),
      GameQuestion.slider(
        id: 's_ugt',
        module: '药',
        prompt: '猫 UGT 通路的安全系数 κ 约为犬的多少倍？（小数）',
        min: 0.05, max: 0.8, step: 0.01, target: 0.28, tol: 0.03, unit: ' ×',
        explain: 'κ_safe(cat_UGT)≈0.28，即猫这条通路的安全余量收紧到犬的约 28%；毒性系数则约为犬的 3.5 倍。',
        ref: '08-药疗 B.5.4 / A.9 示例2',
      ),
      GameQuestion.slider(
        id: 's_switch',
        module: '吃',
        prompt: '换粮过渡建议至少持续多少天？',
        min: 1, max: 20, step: 1, target: 7, tol: 2, unit: ' 天',
        explain: '换粮用 7–10 天斜坡，日增新粮 ≤10%；骤然换成阶跃，易软便拒食。',
        ref: '12-饲疗 D.1 / transition',
      ),
      ..._moreSlider,
      ..._moreSlider3,
      ..._moreSlider4,
      ..._moreSlider5,
    ],
  ),
  GameSet(
    key: 'order',
    title: '步骤排序',
    subtitle: '点出正确的先后顺序',
    icon: 'list',
    questions: [
      GameQuestion.order(
        id: 'o_ingest',
        module: '药',
        prompt: '犬误食人用退烧药后，正确的处理顺序是？',
        steps: [
          '带上药盒或成分表就医',
          '立即停用并收好剩余药品',
          '记录摄入时间与估计量',
          '尽快联系 / 前往宠物医院',
        ],
        orderAnswer: [1, 2, 3, 0],
        explain: '先停用并收好药品（防止再次误食），记录时间与量，尽快就医并带上药盒——公众端不做催吐等自行处置。',
        ref: '08-药疗 ingestion_first_aid / B.7.3',
      ),
      GameQuestion.order(
        id: 'o_switch',
        module: '吃',
        prompt: '给犬换粮，正确的顺序是？',
        steps: [
          '新粮 100%',
          '旧粮 100%',
          '新旧按比例混合，逐步提高新粮',
          '全程观察粪便与食欲',
        ],
        orderAnswer: [1, 2, 0, 3],
        explain: '从旧粮 100% 起步，用 7–10 天逐步提高新粮比例到 100%，全程观察；骤换是阶跃，易软便。',
        ref: '12-饲疗 transition',
      ),
      GameQuestion.order(
        id: 'o_desens',
        module: '训',
        prompt: '给怕噪音的犬做系统脱敏，正确的顺序是？',
        steps: [
          '出现放松信号立即奖励',
          '把刺激拆到低于阈值的小步',
          '稳定后再逐级提高强度',
          '一旦僵硬或逃避就退回上一档',
        ],
        orderAnswer: [1, 0, 2, 3],
        explain: '先在阈值下工作并奖励放松，稳定后逐步升级；一旦越过阈值就退档，避免恐惧固着。',
        ref: '13-相牧 F.6 G09',
      ),
      GameQuestion.order(
        id: 'o_weight',
        module: '吃',
        prompt: '给超重的猫减重，正确的顺序是？',
        steps: [
          '每周称重并按趋势调整',
          '按目标热量分餐、控制零食',
          '优先湿粮并保证饮水',
          '先做体检确认无疾病因素',
        ],
        orderAnswer: [3, 1, 2, 0],
        explain: '先体检排除疾病，再按目标热量分餐、增加湿粮饮水，最后每周称重调整。猫严禁骤然绝食（脂肪肝风险）。',
        ref: '12-饲疗 D.2',
      ),
      ..._moreOrder,
      ..._moreOrder3,
      ..._moreOrder4,
      ..._moreOrder5,
    ],
  ),
];

const int kGamePointsPerCorrect = 10;
