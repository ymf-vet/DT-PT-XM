// 解释器：用点 · 线 · 面解释"为什么如此、怎么如此"。
//
// 不用卡通模型、不做 3D 渲染。每张图就是一组几何基元：
//   点（关键位置/阈值点）· 线（通路/路径/阈值线）· 面（区域/容量/膜）
// 每条几何关系配一段"为什么"和"怎么如此"（几何规则本身，如斜率、比值、缺口），
// 依据只出自 08-药疗 / 12-饲疗 / 13-相牧 原文。
//
// 结构：GeoScene（纯数据）→ GeoPainter（CustomPainter 画基元）→ 点图元/点卡片高亮。

import 'dart:math' as math;

import 'package:flutter/material.dart';

part 'geo_scenes_extra.dart';
part 'geo_scenes_life.dart';
part 'geo_scenes_extra2.dart';
part 'geo_scenes_extra3.dart';
part 'geo_scenes_extra4.dart';
part 'geo_scenes_extra5.dart';

// ── 几何基元 ────────────────────────────────────────────────

enum GeoKind { point, line, plane, text, curve, arrow }

class GeoPrim {
  final GeoKind kind;
  final String? id; // 与说明卡绑定（可空）
  final Offset a; // point: 位置; line: 起点; plane: 未用
  final Offset b; // line: 终点
  final List<Offset> poly; // plane: 多边形（逻辑坐标 0..360 x 0..300）
  final String cls; // red / amber / green / ink / sub / teal
  final bool dashed;
  final String text; // 文本标注
  final double size; // 文本字号

  const GeoPrim.point(this.a, {this.id, this.cls = 'ink'})
      : kind = GeoKind.point,
        b = Offset.zero,
        poly = const [],
        dashed = false,
        text = '',
        size = 0;
  const GeoPrim.line(this.a, this.b, {this.id, this.cls = 'ink', this.dashed = false})
      : kind = GeoKind.line,
        poly = const [],
        text = '',
        size = 0;
  const GeoPrim.plane(this.poly, {this.id, this.cls = 'teal', this.dashed = false})
      : kind = GeoKind.plane,
        a = Offset.zero,
        b = Offset.zero,
        text = '',
        size = 0;
  const GeoPrim.text(this.text, this.a, {this.cls = 'ink', this.size = 11, this.id})
      : kind = GeoKind.text,
        b = Offset.zero,
        poly = const [],
        dashed = false;
  /// 平滑折线/曲线：按 poly 顺序连成路径（用于能量曲线、生长曲线、剂量-反应等）。
  const GeoPrim.curve(this.poly, {this.id, this.cls = 'ink', this.dashed = false})
      : kind = GeoKind.curve,
        a = Offset.zero,
        b = Offset.zero,
        text = '',
        size = 0;
  /// 带箭头的向量线（方向/流向/因果箭头）。
  const GeoPrim.arrow(this.a, this.b, {this.id, this.cls = 'ink', this.dashed = false})
      : kind = GeoKind.arrow,
        poly = const [],
        text = '',
        size = 0;
}

class GeoNote {
  final String id; // 对应图元 id
  final String label;
  final String title;
  final String verdict; // 红 · 绝对禁忌
  final String vcls; // v-red / v-amber / v-green / v-gray
  final String body; // 为什么
  final String how; // 怎么如此（几何规则）
  final String ref; // 原文依据
  const GeoNote({
    required this.id,
    required this.label,
    required this.title,
    required this.verdict,
    required this.vcls,
    required this.body,
    required this.how,
    required this.ref,
  });
}

class GeoScene {
  final String key;
  final String tab;
  final String title;
  final String why; // 一句话问题
  final String species; // cat | dog | both（图本身对应的物种）
  final List<GeoPrim> prims;
  final List<GeoNote> notes;
  const GeoScene({
    required this.key,
    required this.tab,
    required this.title,
    required this.why,
    required this.species,
    required this.prims,
    required this.notes,
  });
}

// ── 配色 ────────────────────────────────────────────────────
Color geoColor(String cls) => switch (cls) {
      'red' => const Color(0xFFC62828),
      'amber' => const Color(0xFFB26A00),
      'green' => const Color(0xFF2E7D32),
      'teal' => const Color(0xFF2E7D6B),
      'sub' => const Color(0xFF5B6B62),
      _ => const Color(0xFF1F2A24),
    };

Color verdictColor(String vcls) => switch (vcls) {
      'v-red' => const Color(0xFFC62828),
      'v-amber' => const Color(0xFFB26A00),
      'v-green' => const Color(0xFF2E7D32),
      _ => const Color(0xFF666666),
    };

// 逻辑画布
const double kGeoW = 360;
const double kGeoH = 300;

// ── 场景表 ──────────────────────────────────────────────────

const List<GeoScene> geoScenes = [
  // 1) 对乙酰氨基酚：猫 UGT 缺陷 → 通道缺口 → 旁路到血液
  GeoScene(
    key: 'acetaminophen',
    tab: '药 · 对乙酰氨基酚（猫）',
    title: '药 · 对乙酰氨基酚（猫）',
    why: '为什么猫吃一点点就危险？看"通路"和"缺口"：肝脏面少了一条通道，药物点只能绕行到血液。',
    species: 'cat',
    prims: [
      // 肝脏面
      GeoPrim.plane([Offset(118, 46), Offset(268, 46), Offset(268, 146), Offset(118, 146)], id: 'liver', cls: 'teal'),
      GeoPrim.text('肝脏（UGT 葡萄糖醛酸化）', Offset(122, 34), cls: 'teal', size: 10.5),
      // 犬的正常通道（三条线，穿过肝脏面）
      GeoPrim.line(Offset(84, 66), Offset(302, 66), cls: 'sub', dashed: true),
      GeoPrim.line(Offset(84, 96), Offset(302, 96), cls: 'sub', dashed: true),
      GeoPrim.line(Offset(84, 126), Offset(302, 126), cls: 'sub', dashed: true),
      GeoPrim.text('正常通道（犬）', Offset(240, 50), cls: 'sub', size: 9.5),
      // 猫：通道缺口（面上一块缺口）
      GeoPrim.plane([Offset(172, 86), Offset(214, 86), Offset(214, 106), Offset(172, 106)], id: 'gap', cls: 'red'),
      GeoPrim.text('缺口', Offset(184, 90), cls: 'red', size: 10),
      // 入口点
      GeoPrim.point(Offset(48, 96), id: 'entry', cls: 'red'),
      GeoPrim.text('入口', Offset(30, 106), cls: 'red', size: 10),
      // 旁路线：从入口绕过肝脏面到血液
      GeoPrim.line(Offset(48, 96), Offset(48, 214), id: 'shunt', cls: 'red'),
      GeoPrim.line(Offset(48, 214), Offset(236, 214), cls: 'red'),
      GeoPrim.text('绕行：不被代谢', Offset(96, 220), cls: 'red', size: 10),
      // 血液面
      GeoPrim.plane([Offset(236, 186), Offset(320, 186), Offset(320, 244), Offset(236, 244)], id: 'blood', cls: 'red'),
      GeoPrim.text('血液', Offset(264, 176), cls: 'red', size: 10.5),
      GeoPrim.text('亚硫酸血红蛋白', Offset(240, 250), cls: 'red', size: 10),
      // 排出口（正常）
      GeoPrim.point(Offset(302, 96), cls: 'green'),
      GeoPrim.text('排出', Offset(292, 102), cls: 'green', size: 9.5),
      // 缺口标记
      GeoPrim.point(Offset(193, 96), id: 'gap', cls: 'red'),
    ],
    notes: const [
      GeoNote(
        id: 'entry',
        label: '入口点',
        title: '入口：舔进嘴里、舔毛时吃进去',
        verdict: '红 · 绝对禁忌',
        vcls: 'v-red',
        body: '猫舌面有角蛋白乳突，理毛时会把体表的药膏、滴剂舔入口中。对乙酰氨基酚哪怕少量经口摄入，也会被迅速吸收进入血液。',
        how: '几何上：药物点从体表入口进入，先到肝脏面；能不能被"处理掉"，取决于面上有没有通道。',
        ref: '08-药疗 B.7.3 禁忌总表：对乙酰氨基酚 · 猫 · ✗ · F01',
      ),
      GeoNote(
        id: 'gap',
        label: '通道缺口',
        title: '肝脏：UGT 葡萄糖醛酸化缺陷（F01）',
        verdict: '红 · 绝对禁忌',
        vcls: 'v-red',
        body: '猫缺乏功能性 UGT1A6 / UGT1A9。对乙酰氨基酚无法正常代谢 → 亚硫酸血红蛋白血症。这是"绝对禁忌"的机制，不是剂量问题。',
        how: '几何上：犬的肝脏面上有三条通道线（虚线穿过）；猫的面上这条通道处出现缺口，药物点无法穿过 → 只能沿红线绕行。原文：猫毒性系数 κ≈3.5×犬，毒性约束收紧到犬的 28%。',
        ref: '08-药疗 1.2.2：猫缺乏功能性 UGT1A6/UGT1A9，κ毒性猫≈3.5×κ毒性犬；B.7.3：UGT缺陷→亚硫酸血红蛋白血症',
      ),
      GeoNote(
        id: 'shunt',
        label: '旁路线',
        title: '绕行：代谢不了的药物进了血液',
        verdict: '红 · 绝对禁忌',
        vcls: 'v-red',
        body: '代谢产物使血红蛋白氧化，携氧能力下降。表现可能是牙龈发紫、呼吸急促、虚弱——出现即急诊。',
        how: '几何上：缺口存在时，入口点与血液面之间被红线直接连通；通路的"断点"就是危险的来源。',
        ref: '08-药疗 B.7.3：猫 UGT 缺陷→亚硫酸血红蛋白血症',
      ),
    ],
  ),

  // 2) 体重^0.75 与体表面积比：为什么小猫小狗更容易受寒/热
  GeoScene(
    key: 'allometry',
    tab: '吃 · 体重与体表面积',
    title: '吃 · 体重与体表面积（异速缩放）',
    why: '为什么小猫小狗更怕冷、代谢率更高？看"面/体比"：个头越小，相对表面积越大。',
    species: 'both',
    prims: [
      // 大盒（20kg 犬示意）
      GeoPrim.plane([Offset(40, 70), Offset(140, 70), Offset(140, 170), Offset(40, 170)], id: 'big', cls: 'teal'),
      GeoPrim.text('大（20 kg）', Offset(58, 180), cls: 'teal', size: 10.5),
      GeoPrim.text('面/体 小', Offset(56, 110), cls: 'teal', size: 10),
      // 小盒（3kg 猫示意）
      GeoPrim.plane([Offset(206, 110), Offset(266, 110), Offset(266, 170), Offset(206, 170)], id: 'small', cls: 'amber'),
      GeoPrim.text('小（3 kg）', Offset(212, 180), cls: 'amber', size: 10.5),
      GeoPrim.text('面/体 大', Offset(214, 130), cls: 'amber', size: 10),
      // 尺寸标注线
      GeoPrim.line(Offset(40, 58), Offset(140, 58), cls: 'sub'),
      GeoPrim.text('L ∝ W^(1/3)', Offset(62, 42), cls: 'sub', size: 10),
      // 比值曲线：面/体 ∝ W^(-1/3)
      GeoPrim.line(Offset(40, 268), Offset(330, 268), cls: 'sub'), // 横轴 W
      GeoPrim.line(Offset(40, 268), Offset(40, 214), cls: 'sub'), // 纵轴
      GeoPrim.line(Offset(46, 218), Offset(100, 232), cls: 'amber'),
      GeoPrim.line(Offset(100, 232), Offset(160, 246), cls: 'amber'),
      GeoPrim.line(Offset(160, 246), Offset(250, 258), cls: 'amber'),
      GeoPrim.line(Offset(250, 258), Offset(322, 263), cls: 'amber'),
      GeoPrim.text('体表面积/体重 ∝ W^(-1/3)', Offset(96, 280), cls: 'amber', size: 10),
      GeoPrim.point(Offset(84, 226), id: 'smallpt', cls: 'amber'),
      GeoPrim.point(Offset(270, 260), id: 'bigpt', cls: 'teal'),
      // 代谢率标注
      GeoPrim.text('静息代谢 ≈ 70 × W^0.75 kcal/天', Offset(136, 18), cls: 'ink', size: 10.5),
      GeoPrim.point(Offset(40, 30), cls: 'teal'),
      GeoPrim.line(Offset(40, 30), Offset(146, 30), cls: 'teal'),
    ],
    notes: const [
      GeoNote(
        id: 'smallpt',
        label: '小体型点',
        title: '小体型：面/体比大 → 散热快 → 易受寒',
        verdict: '黄 · 体质偏倚',
        vcls: 'v-amber',
        body: '小型玩具犬（吉娃娃等）寒性偏倚 −0.6、虚性 −0.4、表性 +0.8：体表面积比大，散热快，易受寒。猫的代谢以热性为主，过度温补易导致热积。',
        how: '几何上：面/体 ∝ W^(-1/3)，点在曲线左侧（小 W）时位置更高 → 同样体重，相对散热面更大。',
        ref: '08-药疗 1.1.2 品种偏倚表：小型玩具犬 体表面积比大、散热快、易受寒；12-饲疗 D.1.3 猫"气性偏热"',
      ),
      GeoNote(
        id: 'bigpt',
        label: '大体型点',
        title: '大体型：面/体比小 → 散热相对慢',
        verdict: '绿 · 参照',
        vcls: 'v-green',
        body: '体表面积/体重随体重增大而下降（∝ W^(-1/3)）；大型犬相对散热面小，热性偏倚更高。',
        how: '几何上：点在曲线右侧（大 W）时位置更低；曲线单调下降，没有拐点——这是纯几何的缩放关系。',
        ref: '08-药疗 1.1.2：大型工作犬 热性偏倚 +0.4；12-饲疗 D.1.2.1 日粮干物质 DM = 0.042 × BW^0.75',
      ),
      GeoNote(
        id: 'big',
        label: '大盒',
        title: '体积 ∝ W，表面积 ∝ W^(2/3)',
        verdict: '绿 · 几何规则',
        vcls: 'v-green',
        body: '两个几何相似的盒子：边长为 L ∝ W^(1/3)，面积 ∝ L² ∝ W^(2/3)，体积 ∝ L³ ∝ W。所以"面/体" ∝ W^(-1/3)。',
        how: '几何上：把大盒和小盒的边按体积开三次方比较——大盒边长只大一点，但体积大很多；小盒的"皮"相对"肉"更多。',
        ref: '08-药疗 1.1.1：静止代谢率 ≈ 70 × BW^0.75 kcal/天（Kleiber 公式）',
      ),
    ],
  ),

  // 3) 热应激：体表不出汗 → 只有呼吸道一条线；环境温度面 28°C
  GeoScene(
    key: 'heat',
    tab: '训 · 热应激阈值',
    title: '训 · 热应激（T_a > 28°C 就停）',
    why: '为什么 28°C 就停训？看"散热路径"：皮肤面几乎不出汗，只剩呼吸道一条线，环境温度一高就被截断。',
    species: 'dog',
    prims: [
      // 体温点
      GeoPrim.point(Offset(56, 70), id: 'body', cls: 'red'),
      GeoPrim.text('体温', Offset(40, 80), cls: 'red', size: 10),
      // 皮肤面（散热面，几乎不出汗）
      GeoPrim.plane([Offset(96, 40), Offset(170, 40), Offset(170, 120), Offset(96, 120)], id: 'skin', cls: 'sub'),
      GeoPrim.text('皮肤面', Offset(112, 64), cls: 'sub', size: 10),
      GeoPrim.text('腺体少·不出汗', Offset(102, 82), cls: 'sub', size: 9),
      // 呼吸道线（唯一主散热路径）
      GeoPrim.line(Offset(56, 70), Offset(96, 70), cls: 'red'),
      GeoPrim.line(Offset(170, 70), Offset(300, 70), id: 'airway', cls: 'red'),
      GeoPrim.text('呼吸道（喘息）', Offset(206, 54), cls: 'red', size: 10),
      // 环境温度面（阈值 28°C）
      GeoPrim.plane([Offset(240, 120), Offset(340, 120), Offset(340, 240), Offset(240, 240)], id: 'env', cls: 'amber'),
      GeoPrim.text('环境 T_a', Offset(262, 132), cls: 'amber', size: 10),
      GeoPrim.line(Offset(240, 150), Offset(340, 150), cls: 'red', dashed: true),
      GeoPrim.text('28°C 阈值线', Offset(250, 154), cls: 'red', size: 10),
      GeoPrim.text('超过 → 截断', Offset(258, 176), cls: 'red', size: 9.5),
      // 截断标记
      GeoPrim.point(Offset(240, 70), id: 'cut', cls: 'red'),
      GeoPrim.text('✕', Offset(228, 58), cls: 'red', size: 14),
      // 短头品种：路径更窄
      GeoPrim.line(Offset(300, 92), Offset(300, 112), cls: 'amber', dashed: true),
      GeoPrim.text('短头：更窄（G04）', Offset(238, 98), cls: 'amber', size: 9.5),
      GeoPrim.text('犬猫热应激阈：T_a > 28°C', Offset(24, 264), cls: 'ink', size: 10.5),
      GeoPrim.text('不套用牛 THI 78', Offset(24, 280), cls: 'sub', size: 10),
    ],
    notes: const [
      GeoNote(
        id: 'skin',
        label: '皮肤面',
        title: '皮肤面：犬猫几乎不出汗',
        verdict: '黄 · 散热受限',
        vcls: 'v-amber',
        body: '犬皮肤腺体较少、散热主要依赖呼吸道（喘息）；猫同样靠呼吸与舔毛蒸发。皮肤这个"面"能带走的熱很少。',
        how: '几何上：面（皮肤）在图上几乎不承担流线——流线只从"呼吸道"这条线出去。',
        ref: '08-药疗 1.1.2：犬皮肤腺体较少、散热主要依赖呼吸道；1.2.3：猫汗腺分布于足垫',
      ),
      GeoNote(
        id: 'airway',
        label: '呼吸道线',
        title: '呼吸道：唯一主散热路径',
        verdict: '黄 · 到 28°C 就停',
        vcls: 'v-amber',
        body: '散热靠喘息（犬）或呼吸与舔毛蒸发（猫）。环境温度逼近体温时，这条线能散的热越来越少。',
        how: '几何上：体温点只有一条线连到体外；线的"宽度"有限，环境温度面一压过来就被截断。',
        ref: '08-药疗 1.1.1：呼吸频率 15–30 次/min，喘息状态可达 200 次/min；13-相牧 XE.W.04',
      ),
      GeoNote(
        id: 'env',
        label: '28°C 阈值面',
        title: '环境温度面：T_a > 28°C 停训',
        verdict: '黄 · 时段门控',
        vcls: 'v-amber',
        body: '原文把犬猫的热应激阈定为 T_a > 28°C，不套用牛的 THI 78；短头犬猫（G04）散热更差，高温时段禁训。',
        how: '几何上：阈值线 28°C 把环境面切成两半；线以上，散热路径被截断（✕）。',
        ref: '13-相牧 XE.W.04 / 例2：heat_metric=T_a，T_a>28°C（犬无汗腺，G04），不套用牛 THI 78',
      ),
    ],
  ),

  // 4) 牛磺酸：体内合成线断 → 必须外源；200 硬下限 / 400–600 目标带
  GeoScene(
    key: 'taurine',
    tab: '吃 · 牛磺酸（猫）',
    title: '吃 · 牛磺酸（猫）',
    why: '为什么猫必须从食物里补牛磺酸？看"合成线"断没断，以及 200 / 400–600 的"带"在哪里。',
    species: 'cat',
    prims: [
      // 体内合成线（断）
      GeoPrim.point(Offset(52, 64), id: 'syn', cls: 'sub'),
      GeoPrim.text('体内合成', Offset(32, 74), cls: 'sub', size: 10),
      GeoPrim.line(Offset(52, 64), Offset(120, 64), cls: 'sub'),
      GeoPrim.line(Offset(140, 64), Offset(196, 64), cls: 'sub', dashed: true),
      GeoPrim.text('✕ 断（猫合成不足）', Offset(110, 44), cls: 'red', size: 9.5),
      // 外源补给线
      GeoPrim.point(Offset(52, 130), id: 'food', cls: 'green'),
      GeoPrim.text('食物', Offset(36, 140), cls: 'green', size: 10),
      GeoPrim.line(Offset(52, 130), Offset(300, 130), id: 'supply', cls: 'green'),
      GeoPrim.text('必须外源补给', Offset(160, 136), cls: 'green', size: 10),
      // 数量带（横向）：0 — 200 — 400–600
      GeoPrim.line(Offset(40, 210), Offset(330, 210), cls: 'sub'),
      GeoPrim.plane([Offset(40, 196), Offset(120, 196), Offset(120, 224), Offset(40, 224)], id: 'low', cls: 'red'),
      GeoPrim.plane([Offset(120, 196), Offset(200, 196), Offset(200, 224), Offset(120, 224)], id: 'ok', cls: 'green'),
      GeoPrim.plane([Offset(200, 196), Offset(280, 196), Offset(280, 224), Offset(200, 224)], id: 'target', cls: 'teal'),
      GeoPrim.line(Offset(120, 186), Offset(120, 234), cls: 'red', dashed: true),
      GeoPrim.line(Offset(200, 186), Offset(200, 234), cls: 'teal', dashed: true),
      GeoPrim.line(Offset(280, 186), Offset(280, 234), cls: 'teal', dashed: true),
      GeoPrim.text('0', Offset(38, 234), cls: 'sub', size: 9.5),
      GeoPrim.text('200 硬下限', Offset(86, 234), cls: 'red', size: 10),
      GeoPrim.text('400–600 目标带', Offset(196, 234), cls: 'teal', size: 10),
      GeoPrim.text('mg/日', Offset(296, 250), cls: 'sub', size: 9.5),
      // 碳水 <10% 的面上限
      GeoPrim.plane([Offset(40, 270), Offset(130, 270), Offset(130, 290), Offset(40, 290)], cls: 'amber'),
      GeoPrim.text('碳水 <10% DM', Offset(136, 272), cls: 'amber', size: 10),
    ],
    notes: const [
      GeoNote(
        id: 'syn',
        label: '合成线断',
        title: '体内合成：猫这条线是断的',
        verdict: '红 · 必须外源',
        vcls: 'v-red',
        body: '猫自身不能合成足够的牛磺酸，必须从食物摄取。原文把牛磺酸列为猫的"特需"（与 VitC、预成型 VitA、AA 同列）。',
        how: '几何上：左侧"体内合成"点出发的线是虚线断开（✕），到不了右侧——所以只能走下面那条绿色"食物"线。',
        ref: '12-饲疗 F.7.2 H04：牛磺酸硬下限 200 mg/日、目标 400–600；D.1.3.1 猫特需表',
      ),
      GeoNote(
        id: 'supply',
        label: '外源补给线',
        title: '外源补给：从食物这条线进来',
        verdict: '绿 · 必须满足',
        vcls: 'v-green',
        body: '牛磺酸是猫的必需氨基酸，必须从食物摄取；原文归经"心、肝"。自制/猫粮必须把牛磺酸列进"使料"，不能省。',
        how: '几何上：唯一连通的线是绿色补给线；它的终点落在"目标带"面上，而不是任意位置。',
        ref: '12-饲疗 饲料表〔98〕牛磺酸归心肝；D.1.3.1：牛磺酸 400–600 mg/日',
      ),
      GeoNote(
        id: 'target',
        label: '数量带',
        title: '200 硬下限 · 400–600 目标带',
        verdict: '黄 · 定量约束',
        vcls: 'v-amber',
        body: '牛磺酸 <200 mg/日为临界（硬下限）；目标 400–600 mg/日。低于 200 就是缺口。',
        how: '几何上：一维数轴被两条阈值线切成三段——红色段（不足）、绿色段（达标）、青色目标带；补给点必须落在 200 线右侧。',
        ref: '12-饲疗 D.1.3.1 猫特需表：牛磺酸 400–600 mg/日，<200 为临界；H04',
      ),
    ],
  ),

  // 5) 换粮过渡：阶跃 vs 斜坡（斜率 ≤10%/日，7–10 天）
  GeoScene(
    key: 'switch',
    tab: '吃 · 换粮过渡（犬）',
    title: '吃 · 换粮过渡（犬）',
    why: '为什么换粮要 7–10 天慢慢换？看"阶跃"和"斜坡"的差别：日增量 ≤10% 是斜率上限。',
    species: 'dog',
    prims: [
      // 坐标轴
      GeoPrim.line(Offset(48, 250), Offset(336, 250), cls: 'sub'),
      GeoPrim.line(Offset(48, 250), Offset(48, 40), cls: 'sub'),
      GeoPrim.text('新粮 %', Offset(14, 40), cls: 'sub', size: 10),
      GeoPrim.text('天数 →', Offset(292, 256), cls: 'sub', size: 10),
      // 目标线 100%
      GeoPrim.line(Offset(48, 60), Offset(336, 60), cls: 'sub', dashed: true),
      GeoPrim.text('100%', Offset(16, 54), cls: 'sub', size: 9.5),
      // 阶跃线（骤换）：垂直跳变
      GeoPrim.line(Offset(90, 250), Offset(90, 60), id: 'step', cls: 'red'),
      GeoPrim.line(Offset(90, 60), Offset(220, 60), cls: 'red', dashed: true),
      GeoPrim.text('骤换：阶跃（垂直）', Offset(96, 80), cls: 'red', size: 10),
      // 斜坡线（7–10 天）：日增 10%
      GeoPrim.line(Offset(110, 250), Offset(280, 60), id: 'ramp', cls: 'green'),
      GeoPrim.text('过渡：斜坡（7–10 天）', Offset(150, 110), cls: 'green', size: 10),
      GeoPrim.text('日增 ≤10%', Offset(160, 132), cls: 'green', size: 10),
      // 斜率三角
      GeoPrim.line(Offset(110, 250), Offset(160, 250), cls: 'green', dashed: true),
      GeoPrim.line(Offset(160, 250), Offset(160, 212), cls: 'green', dashed: true),
      GeoPrim.text('Δ=10%', Offset(112, 262), cls: 'green', size: 9.5),
      // 可行区（面）：斜坡下方、时间轴上方 —— 斜率 ≤10%/日 的过渡区
      GeoPrim.plane([Offset(110, 250), Offset(280, 60), Offset(300, 60), Offset(300, 250)], id: 'zone', cls: 'green'),
      GeoPrim.text('可行区（≤10%/日）', Offset(206, 198), cls: 'green', size: 9.5),
      // 天数标注
      GeoPrim.point(Offset(110, 250), id: 'start', cls: 'green'),
      GeoPrim.point(Offset(280, 60), id: 'end', cls: 'green'),
      GeoPrim.text('第 7–10 天到 100%', Offset(210, 40), cls: 'green', size: 10),
    ],
    notes: const [
      GeoNote(
        id: 'step',
        label: '阶跃',
        title: '骤换：阶跃 → 软便、拒食',
        verdict: '黄 · 要缓',
        vcls: 'v-amber',
        body: '换粮过快会打乱肠道菌群、引起软便；大型犬骤换还与胃扭转（GDV）风险相关。',
        how: '几何上：阶跃是垂直线——斜率无穷大，一天内从 0 跳到 100%，肠道没有适应时间。',
        ref: '12-饲疗 F.7.1 换粮过渡：犬 7–10 天、每日新粮比例 ≤10%；D.1.2.1 大型犬 GDV 风险控制',
      ),
      GeoNote(
        id: 'ramp',
        label: '斜坡',
        title: '过渡：斜坡（7–10 天，日增 ≤10%）',
        verdict: '绿 · 要缓',
        vcls: 'v-green',
        body: '过渡期分阶段：旧 80/新 20 → 50/50 → 20/80 → 全新，观察粪便评分。',
        how: '几何上：斜坡的斜率就是"每天加多少"；限斜率 ≤10%/日、总跨度 7–10 天，终点到 100%。',
        ref: '12-饲疗 换粮过渡表（犬例 T=10 d，v=10%/日）',
      ),
      GeoNote(
        id: 'start',
        label: '起点',
        title: '第 0 天：旧粮 100%',
        verdict: '绿 · 起点',
        vcls: 'v-green',
        body: '从旧粮 100% 开始，每天按比例替换；观察粪便评分与食欲。',
        how: '几何上：起点固定在横轴（新粮 0%）；所有变化都从这一个点出发。',
        ref: '12-饲疗 F.7.1',
      ),
    ],
  ),
  // 6) 洋葱/大蒜：红细胞膜面被氧化点打穿 → Heinz 小体 → 破裂（溶血）
  GeoScene(
    key: 'onion',
    tab: '药 · 洋葱大蒜（犬/猫）',
    title: '药 · 洋葱、大蒜（犬/猫）',
    why: '为什么洋葱大蒜一点都不能喂？看红细胞这个"面"：氧化点打在膜上，血红蛋白变性聚成 Heinz 小体，膜被撑破。',
    species: 'both',
    prims: [
      // 正常红细胞：圆面 + 中心双凹（同心圆示意）
      GeoPrim.plane([Offset(40, 48), Offset(130, 48), Offset(130, 138), Offset(40, 138)], id: 'rbc', cls: 'teal'),
      GeoPrim.text('正常红细胞', Offset(56, 150), cls: 'teal', size: 10),
      GeoPrim.text('膜完整', Offset(64, 86), cls: 'teal', size: 9.5),
      GeoPrim.point(Offset(85, 93), cls: 'teal'),
      // 氧化点（葱属成分）打到膜上
      GeoPrim.point(Offset(190, 62), id: 'oxid', cls: 'red'),
      GeoPrim.text('氧化点', Offset(176, 48), cls: 'red', size: 10),
      GeoPrim.text('（洋葱/大蒜 二烯丙基二硫化物）', Offset(120, 30), cls: 'red', size: 9.5),
      GeoPrim.line(Offset(190, 62), Offset(130, 84), cls: 'red'),
      // 受损红细胞：膜面出现缺口 + Heinz 小体点
      GeoPrim.plane([Offset(160, 96), Offset(250, 96), Offset(250, 186), Offset(160, 186)], id: 'damaged', cls: 'red'),
      GeoPrim.text('受损红细胞', Offset(176, 198), cls: 'red', size: 10),
      GeoPrim.point(Offset(205, 130), id: 'heinz', cls: 'red'),
      GeoPrim.text('Heinz 小体', Offset(214, 122), cls: 'red', size: 9.5),
      GeoPrim.text('（血红蛋白变性聚集）', Offset(196, 142), cls: 'red', size: 8.5),
      // 破裂：膜上的缺口（用一块红色缺口面表示）
      GeoPrim.plane([Offset(240, 100), Offset(260, 100), Offset(260, 124), Offset(240, 124)], id: 'rupture', cls: 'red'),
      GeoPrim.text('破裂', Offset(262, 104), cls: 'red', size: 9.5),
      GeoPrim.line(Offset(250, 112), Offset(300, 112), cls: 'red'),
      // 溶血：碎片点散开
      GeoPrim.point(Offset(304, 96), cls: 'red'),
      GeoPrim.point(Offset(316, 112), cls: 'red'),
      GeoPrim.point(Offset(302, 128), cls: 'red'),
      GeoPrim.text('溶血', Offset(300, 140), cls: 'red', size: 10),
      // 底部：猫更敏感（红细胞膜更易被氧化）
      GeoPrim.line(Offset(40, 232), Offset(330, 232), cls: 'sub'),
      GeoPrim.plane([Offset(40, 244), Offset(190, 244), Offset(190, 276), Offset(40, 276)], cls: 'amber'),
      GeoPrim.text('猫：红细胞更敏感（Heinz 小体溶血）', Offset(46, 250), cls: 'amber', size: 9.5),
      GeoPrim.plane([Offset(190, 244), Offset(330, 244), Offset(330, 276), Offset(190, 276)], cls: 'red'),
      GeoPrim.text('犬：大量同样禁（Heinz 小体溶血）', Offset(196, 250), cls: 'red', size: 9.5),
    ],
    notes: const [
      GeoNote(
        id: 'oxid',
        label: '氧化点',
        title: '葱属成分：氧化点打在红细胞膜上',
        verdict: '红 · 绝对禁忌',
        vcls: 'v-red',
        body: '洋葱、大蒜（大量）含二烯丙基二硫化物等氧化性成分；猫红细胞更敏感（Heinz 小体溶血）。原文把洋葱、大蒜（大量）列为犬、猫、兔绝对禁忌。',
        how: '几何上：氧化点从外面打到红细胞膜这个"面"上——不是缺营养，是直接破坏膜。',
        ref: '08-药疗 B.7.3：洋葱、大蒜（大量）· 犬、猫、兔 · ✗ → Heinz 小体溶血；1.2.5 猫红细胞更敏感',
      ),
      GeoNote(
        id: 'heinz',
        label: 'Heinz 小体',
        title: '血红蛋白变性 → Heinz 小体',
        verdict: '红 · 绝对禁忌',
        vcls: 'v-red',
        body: '氧化损伤使血红蛋白变性、聚集成 Heinz 小体；红细胞变脆，随后破裂（溶血性贫血）。',
        how: '几何上：受损红细胞面里出现一个"聚集点"（Heinz 小体），它把膜撑薄 → 膜面出现缺口 → 破裂。',
        ref: '08-药疗 B.7.3：洋葱、大蒜（大量）→ Heinz 小体溶血；1.2.5：猫红细胞更敏感',
      ),
      GeoNote(
        id: 'rupture',
        label: '破裂·溶血',
        title: '膜破裂 → 溶血',
        verdict: '红 · 绝对禁忌',
        vcls: 'v-red',
        body: '红细胞破裂后携氧能力下降，可表现为虚弱、牙龈苍白、呼吸急促、尿色变深；出现即就医。',
        how: '几何上：膜面破了一个口，里面的东西散出去（碎片点）——"面"破了，"容量"就没了。',
        ref: '08-药疗 B.7.3 / 1.1.3 犬绝对禁忌 / 1.2.5 猫绝对禁忌',
      ),
    ],
  ),

  // 7) 猫 CKD：饮水阈值线（60 / 80 ml/kg·日）+ 湿粮面 + 尿团阈值点
  GeoScene(
    key: 'ckd',
    tab: '吃 · 猫 CKD（饮水/尿团）',
    title: '吃 · 猫 CKD：饮水阈值与尿团',
    why: '为什么猫肾病要先看"水"？看饮水轴上 60 与 80 两条阈值线，以及湿粮面和尿团点：水不够，肾脏的"冲刷"就停。',
    species: 'cat',
    prims: [
      GeoPrim.text('CKD 分期须由兽医结合 SDMA/肌酐确定', Offset(36, 14), cls: 'sub', size: 9.5),
      // 肾脏面
      GeoPrim.plane([Offset(40, 52), Offset(130, 52), Offset(130, 142), Offset(40, 142)], id: 'kidney', cls: 'teal'),
      GeoPrim.text('肾脏（浓缩负担）', Offset(44, 38), cls: 'teal', size: 10),
      GeoPrim.line(Offset(85, 142), Offset(85, 212), cls: 'sub'),
      // 尿团面
      GeoPrim.plane([Offset(236, 70), Offset(326, 70), Offset(326, 126), Offset(236, 126)], id: 'clump', cls: 'teal'),
      GeoPrim.text('尿团 ≥3–4 个/日', Offset(246, 90), cls: 'teal', size: 10),
      // 饮水轴：0 — 60 — 80
      GeoPrim.line(Offset(40, 235), Offset(330, 235), cls: 'sub'),
      GeoPrim.plane([Offset(40, 212), Offset(140, 212), Offset(140, 235), Offset(40, 235)], cls: 'red'),
      GeoPrim.plane([Offset(140, 212), Offset(200, 212), Offset(200, 235), Offset(140, 235)], cls: 'amber'),
      GeoPrim.plane([Offset(200, 212), Offset(290, 212), Offset(290, 235), Offset(200, 235)], cls: 'green'),
      GeoPrim.line(Offset(140, 205), Offset(140, 248), cls: 'red', dashed: true),
      GeoPrim.line(Offset(200, 205), Offset(200, 248), cls: 'teal', dashed: true),
      GeoPrim.point(Offset(140, 235), id: 'water', cls: 'amber'),
      GeoPrim.text('0', Offset(40, 246), cls: 'sub', size: 9),
      GeoPrim.text('60', Offset(133, 246), cls: 'red', size: 9.5),
      GeoPrim.text('80', Offset(193, 246), cls: 'teal', size: 9.5),
      GeoPrim.text('ml/kg·日', Offset(296, 226), cls: 'sub', size: 9),
      GeoPrim.text('早期 >60 · 晚期 >80', Offset(146, 194), cls: 'amber', size: 9.5),
      // 湿粮面
      GeoPrim.plane([Offset(40, 266), Offset(140, 266), Offset(140, 290), Offset(40, 290)], id: 'wet', cls: 'amber'),
      GeoPrim.text('湿粮 >50%', Offset(148, 270), cls: 'amber', size: 10),
    ],
    notes: const [
      GeoNote(
        id: 'water',
        label: '饮水阈值点',
        title: '饮水：早期 >60、晚期 >80 ml/kg·日',
        verdict: '黄 · 必须达标',
        vcls: 'v-amber',
        body: '猫 CKD 早期每日饮水需 >60 ml/kg·日，晚期 >80 ml/kg·日；自由饮水可得性是硬约束（H12）。水摄入不足会加重肾脏浓缩负担。',
        how: '几何上：饮水轴被 60 与 80 两条阈值线切成三段——红色段（不足）、橙色段（早期达标/晚期不足）、绿色段（晚期达标）；阈值点必须落在绿段。',
        ref: '12-饲疗 D.1.3.1 猫 CKD 专属饲疗参数表：水 >60 / >80 ml/kg·日；F.7.2 H12',
      ),
      GeoNote(
        id: 'clump',
        label: '尿团点',
        title: '尿团 ≥3–4 个/日：在家可观察的"输出量"',
        verdict: '黄 · 每日观察',
        vcls: 'v-amber',
        body: '猫每日尿团 ≥3–4 个是饮水量是否足够的直观信号；尿团变小、变少或出现血尿、尿闭（≥12 小时无尿）要立即急诊。',
        how: '几何上：尿团是"输出点"，与饮水"输入线"一进一出；输入不足时输出点数量下降——用可数的点监测不可见的水合。',
        ref: '12-饲疗 D.1.3.1 / F.6.2 猫 CKD 监测；E.9 监测节律',
      ),
      GeoNote(
        id: 'wet',
        label: '湿粮面',
        title: '湿粮 >50%：把"水"放进饭里',
        verdict: '黄 · 结构优先',
        vcls: 'v-amber',
        body: '猫 CKD 优先湿粮（>50%），并控制磷：早期磷 <0.6% DM、蛋白 28–32% DM；晚期磷 <0.4% DM、蛋白 20–26% DM。具体配方须兽医按分期确定。',
        how: '几何上：湿粮面与饮水轴并排——一块"面"提供的水分，等价于把饮水阈值点整体右移。',
        ref: '12-饲疗 D.1.3.1 猫 CKD 分期参数表（早期/晚期）；F.6.2',
      ),
      GeoNote(
        id: 'kidney',
        label: '肾脏面',
        title: '猫 CKD：先分期，再谈配方',
        verdict: '黄 · 须兽医分期',
        vcls: 'v-amber',
        body: '猫慢性肾病以"养正"为主，偏凉平；猫连续拒食 ≥24 小时有脂肪肝风险，需立即就医。本图只给区间与方向，不替代兽医处方。',
        how: '几何上：肾脏面是"承压区"，饮水、湿粮、磷与蛋白四条约束都作用在这块面上；任一约束越界，面就缩小。',
        ref: '12-饲疗 D.1.3.1 / F.6.2 / 红线：猫拒食 ≥24 小时',
      ),
    ],
  ),

  // 8) 大型犬 GDV：胃面过满 + 扭转轴 → 闭袢；35% 线 / 60 分钟 / 200 ml
  GeoScene(
    key: 'gdv',
    tab: '吃 · 大型犬 GDV',
    title: '吃 · 大型犬胃扭转（GDV）',
    why: '为什么大型犬要"少食多餐、饭后不运动"？看胃这个"面"：单次塞过 35% 线，再叠上扭转轴，胃就变成闭袢。',
    species: 'dog',
    prims: [
      GeoPrim.text('单次喂量占日粮', Offset(40, 30), cls: 'sub', size: 10),
      // 安全面 / 过满面
      GeoPrim.plane([Offset(40, 60), Offset(100, 60), Offset(100, 150), Offset(40, 150)], id: 'safe', cls: 'green'),
      GeoPrim.text('安全', Offset(56, 96), cls: 'green', size: 10),
      GeoPrim.text('<35%', Offset(52, 158), cls: 'green', size: 9.5),
      GeoPrim.plane([Offset(130, 60), Offset(200, 60), Offset(200, 150), Offset(130, 150)], id: 'over', cls: 'red'),
      GeoPrim.text('过满', Offset(150, 96), cls: 'red', size: 10),
      GeoPrim.text('>35% 日粮', Offset(132, 158), cls: 'red', size: 9.5),
      // 35% 阈值线
      GeoPrim.line(Offset(115, 50), Offset(115, 170), cls: 'amber', dashed: true),
      GeoPrim.text('35% 线', Offset(100, 42), cls: 'amber', size: 9.5),
      // 扭转轴 → 闭袢
      GeoPrim.line(Offset(165, 150), Offset(165, 215), id: 'twist', cls: 'red'),
      GeoPrim.text('扭转轴', Offset(172, 178), cls: 'red', size: 9.5),
      GeoPrim.plane([Offset(130, 215), Offset(220, 215), Offset(220, 262), Offset(130, 262)], id: 'volvulus', cls: 'red'),
      GeoPrim.point(Offset(175, 238), id: 'volvulus', cls: 'red'),
      GeoPrim.text('闭袢扭转·胀气', Offset(140, 230), cls: 'red', size: 9.5),
      // 饭后即刻饮水面
      GeoPrim.plane([Offset(236, 60), Offset(326, 60), Offset(326, 96), Offset(236, 96)], id: 'water', cls: 'amber'),
      GeoPrim.text('即刻饮水 <200 ml', Offset(244, 70), cls: 'amber', size: 9),
      // 饭后运动间隔轴
      GeoPrim.line(Offset(40, 286), Offset(330, 286), cls: 'sub'),
      GeoPrim.point(Offset(200, 286), id: 'gap', cls: 'green'),
      GeoPrim.text('饭后 >60 分钟不剧烈运动', Offset(104, 270), cls: 'green', size: 9.5),
    ],
    notes: const [
      GeoNote(
        id: 'safe',
        label: '安全面',
        title: '单次喂量 <35% 日粮',
        verdict: '绿 · 可防',
        vcls: 'v-green',
        body: '大型犬单次喂量应小于日粮的 35%，每日分餐、定时定量，不自由采食；少喂产气/发酵食物（原文上限 10%）。',
        how: '几何上：安全面在 35% 阈值线左侧；喂量点落在这块面内，胃的"容积"还有余量。',
        ref: '12-饲疗 D.1.2.1 大型犬 GDV 风险控制：单次<35%、产气食物<10%',
      ),
      GeoNote(
        id: 'over',
        label: '过满面',
        title: '单次 >35%：胃面被撑满',
        verdict: '黄 · 要分餐',
        vcls: 'v-amber',
        body: '单次过满会让胃扩张、韧带受牵拉；大型犬（尤其深胸犬种）胃扭转风险升高。',
        how: '几何上：喂量点越过 35% 阈值线进入红色面；面的边界一旦被撑过，回旋余地变小。',
        ref: '12-饲疗 D.1.2.1 大型犬 GDV 风险控制',
      ),
      GeoNote(
        id: 'volvulus',
        label: '闭袢点',
        title: '胃扭转（GDV）：突然腹胀、干呕无物',
        verdict: '红 · 立即急诊',
        vcls: 'v-red',
        body: '胃沿扭转轴翻转形成闭袢，气体排不出、血液回不来，可迅速休克。出现突然腹部胀大、干呕无物、烦躁趴不下，立即急诊。',
        how: '几何上：过满的面 + 一条扭转轴 → 闭合环路（闭袢）；进出两端都被封死，面内压力只增不减。',
        ref: '12-饲疗 D.1.2.1 / 红线：大型犬突然腹胀、干呕无物 → 疑似 GDV 立即急诊',
      ),
      GeoNote(
        id: 'gap',
        label: '间隔轴',
        title: '饭后 >60 分钟不剧烈运动；即刻饮水 <200 ml',
        verdict: '绿 · 行为约束',
        vcls: 'v-green',
        body: '饭后 60 分钟内避免剧烈运动与大量饮水（原文：饭后即刻饮水 <200 ml），让胃有时间排空。',
        how: '几何上：时间轴上设一个"间隔点"——从进食到运动之间必须留出 60 分钟的空档，不能压缩。',
        ref: '12-饲疗 D.1.2.1 大型犬 GDV 风险控制：饭后 60 分钟、即刻饮水 <200 ml',
      ),
    ],
  ),

  // 9) 五味目标向量（五边形面 + 容差带）与 I_CH（标量轴）
  GeoScene(
    key: 'flavor',
    tab: '吃 · 五味向量 I_CH',
    title: '吃 · 五味目标向量与 I_CH',
    why: '为什么配餐要同时看 I_CH 和五味比例？看五边形这块"面"：目标是带容差的区域，单看一个平均值会掩盖偏味。',
    species: 'both',
    prims: [
      GeoPrim.text('五味目标向量（容差：甘±0.06，其余±0.04）', Offset(28, 14), cls: 'ink', size: 9.5),
      // 五边形面：酸 苦 甘 辛 咸
      GeoPrim.plane([
        Offset(150, 60),
        Offset(230, 115),
        Offset(200, 200),
        Offset(100, 200),
        Offset(70, 115),
      ], id: 'zone', cls: 'teal'),
      GeoPrim.line(Offset(150, 140), Offset(150, 60), cls: 'sub'),
      GeoPrim.line(Offset(150, 140), Offset(230, 115), cls: 'sub'),
      GeoPrim.line(Offset(150, 140), Offset(200, 200), cls: 'sub'),
      GeoPrim.line(Offset(150, 140), Offset(100, 200), cls: 'sub'),
      GeoPrim.line(Offset(150, 140), Offset(70, 115), cls: 'sub'),
      GeoPrim.point(Offset(150, 140), cls: 'ink'),
      GeoPrim.point(Offset(168, 168), id: 'vector', cls: 'red'),
      GeoPrim.text('酸', Offset(145, 44), cls: 'sub', size: 10),
      GeoPrim.text('苦', Offset(238, 112), cls: 'sub', size: 10),
      GeoPrim.text('甘', Offset(206, 206), cls: 'sub', size: 10),
      GeoPrim.text('辛', Offset(82, 206), cls: 'sub', size: 10),
      GeoPrim.text('咸', Offset(48, 112), cls: 'sub', size: 10),
      // 底部 I_CH 轴与目标带
      GeoPrim.text('I_CH', Offset(40, 256), cls: 'sub', size: 9.5),
      GeoPrim.line(Offset(40, 272), Offset(330, 272), cls: 'sub'),
      GeoPrim.plane([Offset(170, 260), Offset(210, 260), Offset(210, 284), Offset(170, 284)], id: 'band', cls: 'green'),
      GeoPrim.point(Offset(214, 272), id: 'ich', cls: 'amber'),
      GeoPrim.text('目标带 ±0.04', Offset(172, 286), cls: 'green', size: 9),
      GeoPrim.text('夏 δ−0.2 · 冬 δ+0.3', Offset(232, 256), cls: 'amber', size: 9.5),
    ],
    notes: const [
      GeoNote(
        id: 'zone',
        label: '五边形目标面',
        title: '五味目标向量：一组带容差的区域，不是一个数',
        verdict: '黄 · 定量约束',
        vcls: 'v-amber',
        body: '五味目标按物种与关切分档：G6 犬平补 [0.02,0.05,0.78,0.05,0.10]、G8 猫日常 [0.02,0.04,0.72,0.05,0.17]、G10 猫 CKD [0.03,0.05,0.68,0.05,0.19] 等；容差甘 ±0.06、其余 ±0.04。',
        how: '几何上：目标是一块五边形"面"——五个顶点对应酸苦甘辛咸；V_diet 点落在面内且不超出容差带才算 PASS。',
        ref: '12-饲疗 F.5.5 五味目标向量（G6/G7/G8/G10/G10b/G11）',
      ),
      GeoNote(
        id: 'vector',
        label: '偏味点',
        title: 'V_diet 越出容差带 → FAIL',
        verdict: '黄 · 需调整',
        vcls: 'v-amber',
        body: 'V_diet 是加权后的五味占比；只要有一味超出容差即 FAIL。甘味偏高常见于零食/淀粉过量，咸味偏高常见于加工食品。',
        how: '几何上：红点落在五边形外缘之外——说明某一味的占比越过了容差线，需要回到配方里减该味食材。',
        ref: '12-饲疗 F.8.4 flavor_check：甘 ±0.06、其余 ±0.04；V_diet 分母剔除"味—"',
      ),
      GeoNote(
        id: 'band',
        label: 'I_CH 目标带',
        title: 'I_CH 目标带：标量轴上的 ±0.04',
        verdict: '黄 · 定量约束',
        vcls: 'v-amber',
        body: 'I_CH = Σ(g·w·θ) / Σ(g·w)，分母不剔除"味—"食材；季节修正 δ：夏 −0.2、冬 +0.3、春 −0.1、秋 +0.1。',
        how: '几何上：I_CH 是一条一维轴，绿色小方块是目标带（±0.04）；点落在带外说明整体性味偏寒或偏温。',
        ref: '12-饲疗 F.8.4 I_CH 定义；F.6.3 季节修正 δ',
      ),
      GeoNote(
        id: 'ich',
        label: 'I_CH 偏温点',
        title: 'I_CH 偏出目标带：先看季节与年龄',
        verdict: '黄 · 需调整',
        vcls: 'v-amber',
        body: '老龄犬 I_CH 偏温 +0.2~+0.4；夏季 I_CH −0.2 且日粮量下调，冬季 +0.3 且上调。先按季节/年龄定方向，再微调食材。',
        how: '几何上：点在目标带右侧表示整体偏温；把季节 δ 与年龄偏移叠加后，目标带的位置会整体平移。',
        ref: '12-饲疗 F.6.1 年龄阶段系数；F.6.3 季节 δ',
      ),
    ],
  ),

  // 10) 幼龄阈值：<8 月龄犬 × 氟喹诺酮（F11）；猫视网膜
  GeoScene(
    key: 'age_threshold',
    tab: '药 · 幼龄阈值（<8 月）',
    title: '药 · 幼龄阈值：<8 月龄犬与氟喹诺酮',
    why: '为什么同一个药，成年犬绿卡、5 月龄幼犬黄卡？看月龄轴上那条 8 月龄阈值线：它把犬切成两段。',
    species: 'dog',
    prims: [
      // 猫视网膜面（F11 另一条）
      GeoPrim.plane([Offset(40, 50), Offset(130, 50), Offset(130, 105), Offset(40, 105)], id: 'retina', cls: 'amber'),
      GeoPrim.text('猫视网膜（F11）', Offset(48, 64), cls: 'amber', size: 9.5),
      GeoPrim.text('马波沙星优于恩诺沙星', Offset(44, 82), cls: 'amber', size: 8.5),
      // 犬生长板软骨面
      GeoPrim.plane([Offset(210, 50), Offset(300, 50), Offset(300, 105), Offset(210, 105)], id: 'cartilage', cls: 'teal'),
      GeoPrim.text('生长板软骨', Offset(230, 66), cls: 'teal', size: 10),
      GeoPrim.text('（<8 月未成熟）', Offset(220, 84), cls: 'teal', size: 8.5),
      GeoPrim.line(Offset(140, 160), Offset(210, 105), cls: 'amber', dashed: true),
      // 月龄轴
      GeoPrim.line(Offset(40, 210), Offset(330, 210), cls: 'sub'),
      GeoPrim.plane([Offset(40, 160), Offset(140, 160), Offset(140, 210), Offset(40, 210)], id: 'young', cls: 'amber'),
      GeoPrim.plane([Offset(140, 160), Offset(320, 160), Offset(320, 210), Offset(140, 210)], id: 'adult', cls: 'green'),
      GeoPrim.line(Offset(140, 100), Offset(140, 240), cls: 'red', dashed: true),
      GeoPrim.text('8 月龄 阈值线', Offset(108, 88), cls: 'red', size: 10),
      GeoPrim.point(Offset(140, 210), id: 'threshold', cls: 'red'),
      GeoPrim.point(Offset(90, 185), id: 'youngpt', cls: 'amber'),
      GeoPrim.point(Offset(230, 185), id: 'adultpt', cls: 'green'),
      GeoPrim.text('0 月', Offset(40, 218), cls: 'sub', size: 9),
      GeoPrim.text('≥8 月', Offset(152, 218), cls: 'green', size: 9.5),
      GeoPrim.text('慎用/严格限制（W）', Offset(52, 172), cls: 'amber', size: 9),
      GeoPrim.text('不命中年龄条件', Offset(200, 172), cls: 'green', size: 9),
    ],
    notes: const [
      GeoNote(
        id: 'threshold',
        label: '8 月龄阈值点',
        title: '犬 <8 月龄 + 氟喹诺酮 → 慎用（F11）',
        verdict: '黄 · 慎用',
        vcls: 'v-amber',
        body: '犬 <8 月龄使用氟喹诺酮类（恩诺沙星等）有幼体软骨损伤风险（F11），原文列为慎用/严格限制；≥8 月龄不命中该年龄条件。',
        how: '几何上：8 月龄是一条垂直阈值线，把月龄轴切成两段——左侧橙色段（<8 月）命中条件，右侧绿色段（≥8 月）不命中。',
        ref: '08-药疗 B.7.3 禁忌总表：氟喹诺酮类 · 犬 · age_months_lt:8 · F11',
      ),
      GeoNote(
        id: 'cartilage',
        label: '生长板软骨面',
        title: '幼体软骨：为什么是"年龄条件"而不是剂量问题',
        verdict: '黄 · 机制',
        vcls: 'v-amber',
        body: '幼龄动物生长板软骨尚未成熟，氟喹诺酮类可影响软骨发育；这是"年龄阈值"条件，不是靠减量就能规避的。',
        how: '几何上：软骨面位于阈值线左侧的延长线上——只有 <8 月龄的点才连到这块面；成年点与它不相连。',
        ref: '08-药疗 B.7.3 F11 幼体软骨损伤；B.8.1 年龄分段',
      ),
      GeoNote(
        id: 'retina',
        label: '猫视网膜面',
        title: '猫：氟喹诺酮类的视网膜毒性',
        verdict: '黄 · 慎用',
        vcls: 'v-amber',
        body: '猫使用氟喹诺酮类有视网膜毒性风险（F11），原文列为慎用；马波沙星相对优于恩诺沙星，但仍须兽医评估。',
        how: '几何上：猫的视网膜面独立于月龄阈值——猫不靠"月龄"切分，而是整块面都处于慎用区。',
        ref: '08-药疗 B.7.3：氟喹诺酮类 · 猫 · W · F11 视网膜毒性',
      ),
      GeoNote(
        id: 'young',
        label: '幼龄段',
        title: '更小的幼龄（<4 月）：另有代谢不成熟',
        verdict: '黄 · 须兽医',
        vcls: 'v-amber',
        body: '犬猫 <4 月龄血脑屏障与肝肾代谢酶未成熟（原文虚性偏移 −0.6），用药须从最低推荐起始并缓慢调整；>9 岁老龄则需收紧上限（虚 −0.8、寒 −0.5）。',
        how: '几何上：<8 月龄段内部还有更细的分段——<4 月与 4–8 月是同一段里的两级台阶。',
        ref: '08-药疗 1.1.5 / B.8.1 年龄分段（幼龄 <4 月、老龄 >9 岁）',
      ),
    ],
  ),

  // 11) 猫 NSAID：严格限制路径 + CKD 禁用点
  GeoScene(
    key: 'nsaid_cat',
    tab: '药 · 猫 NSAID 与肾',
    title: '药 · 猫 NSAID：严格限制与肾阈值',
    why: '为什么猫用美洛昔康要"严格限制"？看肾这个"面"：猫的代谢路径窄，有肾病时滤过面更小，药点排不出去。',
    species: 'cat',
    prims: [
      GeoPrim.text('猫 UGT 路径窄（κ_path=0.10）', Offset(56, 24), cls: 'sub', size: 9.5),
      // 药点
      GeoPrim.point(Offset(40, 110), id: 'drug', cls: 'amber'),
      GeoPrim.text('药点', Offset(24, 120), cls: 'amber', size: 9.5),
      // 正常肾面
      GeoPrim.plane([Offset(60, 70), Offset(150, 70), Offset(150, 160), Offset(60, 160)], id: 'normal', cls: 'green'),
      GeoPrim.text('正常肾', Offset(84, 108), cls: 'green', size: 9.5),
      // CKD 肾面（缩小）
      GeoPrim.plane([Offset(60, 190), Offset(130, 190), Offset(130, 260), Offset(60, 260)], id: 'ckd', cls: 'red'),
      GeoPrim.text('CKD 肾', Offset(72, 216), cls: 'red', size: 9.5),
      GeoPrim.text('滤过面缩小', Offset(64, 234), cls: 'red', size: 8.5),
      // 滤过面
      GeoPrim.plane([Offset(190, 80), Offset(300, 80), Offset(300, 180), Offset(190, 180)], id: 'clearance', cls: 'teal'),
      GeoPrim.text('肾滤过面', Offset(216, 94), cls: 'teal', size: 10),
      // 路径线
      GeoPrim.line(Offset(40, 110), Offset(60, 110), cls: 'amber'),
      GeoPrim.line(Offset(150, 115), Offset(190, 130), id: 'path', cls: 'green'),
      GeoPrim.line(Offset(130, 225), Offset(190, 150), cls: 'red', dashed: true),
      GeoPrim.point(Offset(190, 150), id: 'stop', cls: 'red'),
      GeoPrim.text('肾病：禁用/慎用点', Offset(204, 160), cls: 'red', size: 9.5),
      GeoPrim.text('监测 BUN/Cr 每 2 周', Offset(196, 190), cls: 'sub', size: 9),
    ],
    notes: const [
      GeoNote(
        id: 'drug',
        label: '药点',
        title: '猫：美洛昔康属严格限制，不是"随便用"',
        verdict: '黄 · 严格限制',
        vcls: 'v-amber',
        body: '猫 UGT 葡萄糖醛酸化能力弱（F01 背景），NSAID 代谢慢、易蓄积。美洛昔康在猫只限兽医确认的短期使用，并须监测肾功能。',
        how: '几何上：药点从左侧进入，必须先穿过肾脏这块"面"；猫的路径线更窄，能通过的药量更少、停留更久。',
        ref: '08-药疗 B.7.3 猫严格限制表：美洛昔康（短期、须监测）',
      ),
      GeoNote(
        id: 'stop',
        label: '肾病禁用点',
        title: '猫有慢性肾病：美洛昔康禁用/慎用',
        verdict: '红 · 红线',
        vcls: 'v-red',
        body: '猫慢性肾病时美洛昔康等 NSAID 禁用；肾滤过面已经缩小，再用 NSAID 会进一步降低肾血流，风险远大于收益。',
        how: '几何上：红色虚线从缩小的 CKD 肾面直接连到"禁用点"——滤过面越小，药点越容易被卡在面上排不出去。',
        ref: '08-药疗 B.7.3 猫严格限制表：慢性肾病禁用；1.2.5 猫严格限制',
      ),
      GeoNote(
        id: 'path',
        label: '代谢路径',
        title: '路径宽度：猫的"窄路"',
        verdict: '黄 · 机制',
        vcls: 'v-amber',
        body: '猫的 UGT 代谢路径窄、绝对禁忌安全系数取 κ_path=0.10（犬猫对比中猫的约束收紧到犬的 28%）。这不是剂量问题，是路径本身的宽度。',
        how: '几何上：绿色路径线的"宽度"代表代谢能力；路径越窄，同样的药点通过越慢，在血液中停留越久。',
        ref: '08-药疗 1.2.5 猫严格限制；B.7.2 κ_path=0.10',
      ),
      GeoNote(
        id: 'clearance',
        label: '肾滤过面',
        title: '肾滤过面：需要监测的"输出口"',
        verdict: '黄 · 须监测',
        vcls: 'v-amber',
        body: '猫用严格限制药物期间须定期监测 BUN/Cr；出现多饮多尿、食欲下降、呕吐等肾功能变化信号立即停药并联系兽医。',
        how: '几何上：滤过面是药点离开身体的出口；出口面积固定时，药点越多越容易堆积——所以要看"面"的剩余容量。',
        ref: '08-药疗 B.7.3 猫严格限制表：监测 BUN/Cr；1.1.5 肝肾代谢',
      ),
    ],
  ),

  // 12) 课时长双约束：min(L_phys, L_att)
  GeoScene(
    key: 'session',
    tab: '训 · 课时长双约束',
    title: '训 · 课时长：取 L_phys 与 L_att 的较小值',
    why: '为什么 20 kg 犬只能练 13.8 分钟而不是 30 分钟？看两条线：体能线高、注意线低，课时取"短板"。',
    species: 'dog',
    prims: [
      // 坐标轴
      GeoPrim.line(Offset(50, 250), Offset(330, 250), cls: 'sub'),
      GeoPrim.line(Offset(50, 250), Offset(50, 40), cls: 'sub'),
      GeoPrim.text('分钟', Offset(20, 40), cls: 'sub', size: 9.5),
      GeoPrim.text('体重 W →', Offset(280, 256), cls: 'sub', size: 9.5),
      // 可行区（两线下方）
      GeoPrim.plane([
        Offset(50, 250),
        Offset(50, 235),
        Offset(190, 170),
        Offset(320, 170),
        Offset(320, 250),
      ], cls: 'green'),
      // L_phys 线（随体重缓升）
      GeoPrim.line(Offset(50, 235), Offset(300, 95), id: 'lphys', cls: 'teal'),
      GeoPrim.text('L_phys ∝ W^0.25', Offset(64, 78), cls: 'teal', size: 9.5),
      // L_att 水平线
      GeoPrim.line(Offset(50, 170), Offset(320, 170), id: 'latt', cls: 'amber'),
      GeoPrim.text('L_att = 12 × ψ（注意上限）', Offset(170, 152), cls: 'amber', size: 9.5),
      // 取小点
      GeoPrim.point(Offset(190, 170), id: 'cap', cls: 'red'),
      GeoPrim.text('取小 = 13.8 min', Offset(198, 180), cls: 'red', size: 9.5),
      // 用户计划 30 分钟（超上限 → 截断）
      GeoPrim.point(Offset(280, 120), id: 'plan', cls: 'red'),
      GeoPrim.line(Offset(280, 120), Offset(280, 170), cls: 'red', dashed: true),
      GeoPrim.text('计划 30 min → 截断（V07）', Offset(146, 110), cls: 'red', size: 9),
      GeoPrim.text('可行区：两线以下', Offset(64, 226), cls: 'green', size: 9.5),
    ],
    notes: const [
      GeoNote(
        id: 'cap',
        label: '取小点',
        title: '课时上限 = min(L_phys, L_att)',
        verdict: '绿 · 硬上限',
        vcls: 'v-green',
        body: '课时长同时受体能（L_phys）与注意力（L_att）约束，取两者较小值。犬 20 kg：L_phys=30、L_att=12×1.15=13.8 → 上限 13.8 分钟（注意受限）。',
        how: '几何上：两条线一高一低，可行区在两线下方；上限点落在较低那条线（L_att）上——短板决定课时。',
        ref: '13-相牧 E.13.2 / F.5.1 犬簇：W_ref=20 kg、L_phys=30、L_att=12、L_max=4（ψ=1.15）',
      ),
      GeoNote(
        id: 'lphys',
        label: '体能线',
        title: 'L_phys：按体重 0.25 次幂缩放，锚定本簇 W_ref',
        verdict: '绿 · 几何规则',
        vcls: 'v-green',
        body: 'L_phys 随体重按 (W/W_ref)^0.25 增长，必须锚定该簇的 W_ref（犬 20 kg），不得套用 500 kg 马锚。',
        how: '几何上：这是一条斜率平缓的上升线——体重翻倍，体能上限只升约 19%（2^0.25），不是线性放大。',
        ref: '13-相牧 E.13.1 / E.13.3：L_phys = L_phys_ref × (W/W_ref)^0.25',
      ),
      GeoNote(
        id: 'latt',
        label: '注意线',
        title: 'L_att：注意力上限，由 PSI 表决定',
        verdict: '黄 · 短板',
        vcls: 'v-amber',
        body: 'L_att = L_att_ref × ψ(L_max)；ψ 随 L_max 下降（L_max=4 → 1.15，L_max=0 → 0.40）。猫 L_max=1 时 ψ=0.60，4 kg 猫 L_att=4.8 分钟。',
        how: '几何上：L_att 是一条水平线——它不随体重变化，只随物种簇的 PSI 系数整体升降。',
        ref: '13-相牧 E.8 PSI 表 / E.13.2；F.5.1 猫簇 L_phys=20、L_att=6、L_max=1',
      ),
      GeoNote(
        id: 'plan',
        label: '计划点',
        title: '想练 30 分钟 > 上限 → 截断并提示（V07）',
        verdict: '黄 · 截断',
        vcls: 'v-amber',
        body: '用户打算练的时长超过上限时，按上限截断，并在卡面提示"已按上限截断"；单次过长会透支注意力、引发拒训。',
        how: '几何上：计划点在 L_att 水平线之上（可行区外）；把它垂直投到上限线，就是实际执行的课时。',
        ref: '13-相牧 V07 课时长截断；E.13 双约束',
      ),
    ],
  ),

  // 13) 幼龄骨骼闭合 G01：生长板未闭合 + 12/18 月龄两档
  GeoScene(
    key: 'growth_plate',
    tab: '训 · 骨骼闭合 G01',
    title: '训 · 幼龄 G01：骨骼未闭合禁高冲击',
    why: '为什么 6 月龄幼犬不能做跳跃/负重？看生长板这条"线"：它还没闭合，冲击点直接打在线上。',
    species: 'both',
    prims: [
      // 骨骼与生长板
      GeoPrim.line(Offset(50, 120), Offset(150, 120), cls: 'teal'),
      GeoPrim.line(Offset(210, 120), Offset(300, 120), cls: 'teal'),
      GeoPrim.text('骨干', Offset(86, 128), cls: 'sub', size: 9),
      GeoPrim.text('骨骺', Offset(246, 128), cls: 'sub', size: 9),
      GeoPrim.plane([Offset(150, 98), Offset(210, 98), Offset(210, 142), Offset(150, 142)], id: 'plate', cls: 'amber'),
      GeoPrim.text('生长板（未闭合）', Offset(138, 80), cls: 'amber', size: 9.5),
      // 冲击点与力线
      GeoPrim.point(Offset(180, 46), id: 'impact', cls: 'red'),
      GeoPrim.text('高冲击/负重', Offset(190, 36), cls: 'red', size: 9.5),
      GeoPrim.line(Offset(180, 46), Offset(180, 98), cls: 'red', dashed: true),
      // 月龄轴
      GeoPrim.line(Offset(50, 245), Offset(320, 245), cls: 'sub'),
      GeoPrim.text('月龄', Offset(20, 250), cls: 'sub', size: 9.5),
      GeoPrim.plane([Offset(50, 215), Offset(120, 215), Offset(120, 245), Offset(50, 245)], cls: 'red'),
      GeoPrim.plane([Offset(120, 215), Offset(200, 215), Offset(200, 245), Offset(120, 245)], cls: 'amber'),
      GeoPrim.plane([Offset(200, 215), Offset(320, 215), Offset(320, 245), Offset(200, 245)], cls: 'green'),
      GeoPrim.line(Offset(120, 205), Offset(120, 255), cls: 'red', dashed: true),
      GeoPrim.line(Offset(200, 205), Offset(200, 255), cls: 'amber', dashed: true),
      GeoPrim.point(Offset(120, 245), id: 't12', cls: 'red'),
      GeoPrim.point(Offset(200, 245), id: 't18', cls: 'amber'),
      GeoPrim.text('12 月（小型犬/猫）', Offset(52, 258), cls: 'red', size: 9),
      GeoPrim.text('18 月（大型犬保守）', Offset(146, 272), cls: 'amber', size: 9),
      GeoPrim.text('可渐进', Offset(236, 224), cls: 'green', size: 9.5),
    ],
    notes: const [
      GeoNote(
        id: 'plate',
        label: '生长板',
        title: '生长板未闭合：高冲击会打在线上',
        verdict: '黄 · 发育约束',
        vcls: 'v-amber',
        body: '幼龄动物生长板（骺板）尚未闭合，跳跃、急停、负重等高冲击会损伤生长板，影响骨骼发育。',
        how: '几何上：生长板是夹在两段骨头之间的一条"窄面"；冲击力线垂直打在它上面——闭合前这条面是薄弱环节。',
        ref: '13-相牧 F.6 G01：骨骼未闭合，禁高冲击/负重',
      ),
      GeoNote(
        id: 'impact',
        label: '冲击点',
        title: 'G01：只做短时低强度玩耍式互动',
        verdict: '黄 · 限置',
        vcls: 'v-amber',
        body: '命中 G01 时只做短时低强度互动，不做高冲击/负重训练；同时可安排社会化等低冲击内容。',
        how: '几何上：冲击点从上方落到生长板面——力线与骨面垂直；把冲击点移开（改平地嗅闻、社交），力线就不落在板上。',
        ref: '13-相牧 F.6 G01 / F.7.1',
      ),
      GeoNote(
        id: 't12',
        label: '12 月龄点',
        title: '小型犬/猫：12 月龄起解除保守限置',
        verdict: '黄 · 阈值',
        vcls: 'v-amber',
        body: '犬 <12 月龄、猫 <12 月龄按 G01 保守处理；大型犬（>25 kg）因生长周期更长，保守取 18 月龄。',
        how: '几何上：月龄轴上 12 月与 18 月是两条阈值线——红段（禁高冲击）、橙段（大型犬仍保守）、绿段（可渐进）。',
        ref: '13-相牧 F.6 G01：马驹<24 月、大型犬<12–18 月；F.7.1',
      ),
      GeoNote(
        id: 't18',
        label: '18 月龄点',
        title: '大型犬：>25 kg 保守取 18 月龄',
        verdict: '黄 · 保守',
        vcls: 'v-amber',
        body: '大型犬骨骼闭合更晚，原文给出 12–18 月龄区间；程序对 >25 kg 犬保守取 18 月龄，20 月龄后才解除 G01。',
        how: '几何上：大型犬的阈值线整体右移到 18 月——同样的 12 月龄点落在橙段而不是绿段。',
        ref: '13-相牧 F.6 G01；内核 G01：犬 >25 kg 且 <18 月龄命中',
      ),
    ],
  ),

  // 14) 恐惧脱敏 vs 洪水法：阈值线上下
  GeoScene(
    key: 'fear',
    tab: '训 · 恐惧脱敏（G09）',
    title: '训 · 恐惧与洪水法：脱敏阶梯 vs 垂直暴露',
    why: '为什么怕水不能直接按进水里？看恐惧曲线：洪水法是阶跃，脱敏是台阶；阶跃越过阈值点，恐惧反而固着。',
    species: 'both',
    prims: [
      // 坐标轴
      GeoPrim.line(Offset(50, 240), Offset(330, 240), cls: 'sub'),
      GeoPrim.line(Offset(50, 240), Offset(50, 50), cls: 'sub'),
      GeoPrim.text('恐惧强度', Offset(14, 36), cls: 'sub', size: 9.5),
      GeoPrim.text('时间 →', Offset(292, 246), cls: 'sub', size: 9.5),
      // 阈值线
      GeoPrim.line(Offset(50, 120), Offset(330, 120), cls: 'red', dashed: true),
      GeoPrim.text('阈值线（僵住/逃离）', Offset(204, 106), cls: 'red', size: 9.5),
      // 安全区（阈值线以下）
      GeoPrim.plane([
        Offset(100, 240),
        Offset(100, 150),
        Offset(320, 150),
        Offset(320, 240),
      ], id: 'safe', cls: 'green'),
      // 洪水法：垂直阶跃
      GeoPrim.line(Offset(62, 232), Offset(92, 62), id: 'flood', cls: 'red'),
      GeoPrim.text('洪水法（阶跃）', Offset(58, 48), cls: 'red', size: 9.5),
      // 脱敏阶梯
      GeoPrim.line(Offset(100, 230), Offset(140, 230), id: 'ladder', cls: 'green'),
      GeoPrim.line(Offset(140, 230), Offset(140, 205), cls: 'green'),
      GeoPrim.line(Offset(140, 205), Offset(180, 205), cls: 'green'),
      GeoPrim.line(Offset(180, 205), Offset(180, 180), cls: 'green'),
      GeoPrim.line(Offset(180, 180), Offset(220, 180), cls: 'green'),
      GeoPrim.line(Offset(220, 180), Offset(220, 158), cls: 'green'),
      GeoPrim.line(Offset(220, 158), Offset(270, 158), cls: 'green'),
      GeoPrim.point(Offset(160, 205), id: 'under', cls: 'green'),
      GeoPrim.point(Offset(86, 70), id: 'over', cls: 'red'),
      GeoPrim.text('小步阶梯：每次只升一阶', Offset(120, 222), cls: 'green', size: 9.5),
    ],
    notes: const [
      GeoNote(
        id: 'flood',
        label: '洪水法',
        title: '洪水法：垂直阶跃，直接越过阈值线',
        verdict: '红 · 禁止',
        vcls: 'v-red',
        body: '把动物直接暴露在最大强度刺激下（强行按入水、强行抱、长时间关笼）会越过恐惧阈值，导致僵住、逃避甚至攻击，恐惧反而固着。',
        how: '几何上：洪水法是一条陡直的上升线——斜率极大，一步穿过红色阈值线，落在线上方的"超阈值区"。',
        ref: '13-相牧 F.6 G09：恐惧/创伤史禁洪水法，仅系统脱敏 + 反条件化',
      ),
      GeoNote(
        id: 'over',
        label: '越阈点',
        title: '越过阈值：僵住、逃避、攻击',
        verdict: '红 · 禁止',
        vcls: 'v-red',
        body: '一旦越过阈值，动物进入"战/逃/僵"状态，此时学习能力关闭；继续暴露只会加深恐惧记忆。',
        how: '几何上：红点在阈值线上方——超阈值区内没有"学习"，只有应激；必须退回线下。',
        ref: '13-相牧 F.6 G09；F.3.8 W01 应激阈（超基线 2× 即中止）',
      ),
      GeoNote(
        id: 'under',
        label: '阈值下暴露点',
        title: '系统脱敏 + 反条件化：只在阈值线下工作',
        verdict: '绿 · 正确做法',
        vcls: 'v-green',
        body: '把刺激拆成小台阶，每一步都停在阈值线以下，出现放松/愿意接近才进入下一阶；任何阶段出现僵住、躲避、喘粗气就退回上一步。',
        how: '几何上：绿色阶梯全程在阈值线以下——每一阶只升一点，水平段是"停留适应"，竖直段是"升阶"。',
        ref: '13-相牧 F.6 G09：系统脱敏 + 反条件化；F.6 fear_water 分阶段步骤',
      ),
      GeoNote(
        id: 'ladder',
        label: '脱敏阶梯',
        title: '阶梯 vs 阶跃：斜率决定恐惧是否固着',
        verdict: '绿 · 几何规则',
        vcls: 'v-green',
        body: '脱敏的"台阶"高度由动物的放松信号决定，不按时间表硬推；每次 2–5 分钟，做对立即奖励（反条件化）。',
        how: '几何上：阶梯把一段垂直上升拆成多个小直角——总高度相同，但每一步的斜率都有限，不越过阈值线。',
        ref: '13-相牧 F.6 G09 / 阳牧法·阴牧法；F.3.6 正强化与标记延迟',
      ),
    ],
  ),
  // 扩展场景：品种、全生命周期、数学与疾病机制（见 part 文件）
  ..._extraScenesA,
  ..._extraScenesB,
  ..._extraScenesC,
  ..._extraScenesD,
  ..._extraScenesE,
  ..._extraScenesF,
];

// ── 画笔 ────────────────────────────────────────────────────

class GeoPainter extends CustomPainter {
  final GeoScene scene;
  final String? selectedId;
  final double scale;
  final Offset origin;

  GeoPainter({required this.scene, this.selectedId, required this.scale, required this.origin});

  Offset _t(Offset p) => Offset(origin.dx + p.dx * scale, origin.dy + p.dy * scale);

  @override
  void paint(Canvas canvas, Size size) {
    // 背景网格（淡）
    final grid = Paint()
      ..color = const Color(0x14000000)
      ..strokeWidth = 1;
    for (var x = 0.0; x <= kGeoW; x += 30) {
      canvas.drawLine(_t(Offset(x, 0)), _t(Offset(x, kGeoH)), grid);
    }
    for (var y = 0.0; y <= kGeoH; y += 30) {
      canvas.drawLine(_t(Offset(0, y)), _t(Offset(kGeoW, y)), grid);
    }

    // 先画面，再画曲线，再画线/箭头，再画点，最后文字
    for (final p in scene.prims.where((e) => e.kind == GeoKind.curve)) {
      final on = selectedId != null && p.id == selectedId;
      final c = geoColor(p.cls);
      final paint = Paint()
        ..color = c.withValues(alpha: on ? 1.0 : 0.82)
        ..strokeWidth = on ? 3.0 : 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (p.poly.length >= 2) {
        final path = Path();
        path.moveTo(_t(p.poly.first).dx, _t(p.poly.first).dy);
        for (var i = 1; i < p.poly.length; i++) {
          final q = _t(p.poly[i]);
          path.lineTo(q.dx, q.dy);
        }
        if (p.dashed) {
          // 简单虚线近似：沿路径按固定间隔画点
          for (var i = 0; i < p.poly.length; i += 2) {
            final q = _t(p.poly[i]);
            canvas.drawCircle(q, 1.6 * scale, paint);
          }
        } else {
          canvas.drawPath(path, paint);
        }
      }
    }

    for (final p in scene.prims.where((e) => e.kind == GeoKind.plane)) {
      final on = selectedId != null && p.id == selectedId;
      final c = geoColor(p.cls);
      final path = Path();
      for (var i = 0; i < p.poly.length; i++) {
        final q = _t(p.poly[i]);
        if (i == 0) {
          path.moveTo(q.dx, q.dy);
        } else {
          path.lineTo(q.dx, q.dy);
        }
      }
      path.close();
      canvas.drawPath(path, Paint()..color = c.withValues(alpha: on ? 0.30 : 0.12));
      canvas.drawPath(
        path,
        Paint()
          ..color = c.withValues(alpha: on ? 1.0 : 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = on ? 2.4 : 1.4,
      );
    }

    for (final p in scene.prims.where((e) => e.kind == GeoKind.line || e.kind == GeoKind.arrow)) {
      final on = selectedId != null && p.id == selectedId;
      final c = geoColor(p.cls);
      final paint = Paint()
        ..color = c.withValues(alpha: on ? 1.0 : 0.8)
        ..strokeWidth = on ? 3.0 : 1.8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final a = _t(p.a);
      final b = _t(p.b);
      final isArrow = p.kind == GeoKind.arrow;
      // 箭头留一点端距，避免箭头头部被线盖住
      final end = isArrow ? a + (b - a) * 0.94 : b;
      if (p.dashed) {
        final total = (end - a).distance;
        const dash = 6.0, gap = 4.0;
        var d = 0.0;
        while (d < total) {
          final s = a + (end - a) * (d / total);
          final e = a + (end - a) * (math.min(d + dash, total) / total);
          canvas.drawLine(s, e, paint);
          d += dash + gap;
        }
      } else {
        canvas.drawLine(a, end, paint);
      }
      if (isArrow) {
        final ang = math.atan2(end.dy - a.dy, end.dx - a.dx);
        final h = 8.0 * scale;
        final wing = 0.42;
        final l = end + Offset(math.cos(ang + math.pi - wing) * h, math.sin(ang + math.pi - wing) * h);
        final r = end + Offset(math.cos(ang + math.pi + wing) * h, math.sin(ang + math.pi + wing) * h);
        canvas.drawLine(end, l, paint);
        canvas.drawLine(end, r, paint);
      }
    }

    for (final p in scene.prims.where((e) => e.kind == GeoKind.point)) {
      final on = selectedId != null && p.id == selectedId;
      final c = geoColor(p.cls);
      final q = _t(p.a);
      canvas.drawCircle(q, (on ? 7.0 : 5.5) * scale, Paint()..color = c);
      canvas.drawCircle(q, (on ? 7.0 : 5.5) * scale, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
      if (on) {
        canvas.drawCircle(q, 12 * scale, Paint()
          ..color = c.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
      }
    }

    for (final p in scene.prims.where((e) => e.kind == GeoKind.text)) {
      final tp = TextPainter(
        text: TextSpan(
          text: p.text,
          style: TextStyle(
            fontSize: p.size * scale,
            color: geoColor(p.cls),
            height: 1.2,
            fontFamily: 'NotoSansSC',
            fontFamilyFallback: const ['NotoSansSC', 'Microsoft YaHei', 'PingFang SC', 'sans-serif'],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, _t(p.a));
    }
  }

  @override
  bool shouldRepaint(covariant GeoPainter old) => old.selectedId != selectedId || old.scene.key != scene.key;
}

// ── 页面 ────────────────────────────────────────────────────

class GeoExplainPage extends StatefulWidget {
  final String? sceneKey;
  const GeoExplainPage({super.key, this.sceneKey});

  @override
  State<GeoExplainPage> createState() => _GeoExplainPageState();
}

class _GeoExplainPageState extends State<GeoExplainPage> {
  late String _key;
  String? _sel;
  String? _cat; // null = 全部；否则为 tab 首字分类：吃/药/训/全/品/病

  static const List<String> _cats = ['全部', '吃', '药', '训', '全', '品', '病', '急'];

  @override
  void initState() {
    super.initState();
    _key = widget.sceneKey ?? geoScenes.first.key;
    if (!geoScenes.any((s) => s.key == _key)) _key = geoScenes.first.key;
    _sel = geoScenes.firstWhere((s) => s.key == _key).notes.first.id;
    // 卡面跳转进来时，自动切到该场景所属分类
    final tab = geoScenes.firstWhere((s) => s.key == _key).tab;
    if (_cats.contains(tab.split(' · ').first)) _cat = tab.split(' · ').first;
  }

  List<GeoScene> get _visibleScenes => _cat == null || _cat == '全部'
      ? geoScenes
      : geoScenes.where((s) => s.tab.startsWith('$_cat ·')).toList();

  GeoScene get _scene => geoScenes.firstWhere((s) => s.key == _key);

  void _pick(String? id) {
    if (id == null) return;
    if (_scene.notes.any((n) => n.id == id)) {
      setState(() => _sel = id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    return Scaffold(
      appBar: AppBar(title: const Text('解释器')),
      body: Column(
        children: [
          // 分类过滤：全部 / 吃 / 药 / 训 / 全 / 品 / 病
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              children: _cats.map((c) {
                final cKey = c == '全部' ? null : c;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(c, style: const TextStyle(fontSize: 12.5)),
                    selected: _cat == cKey,
                    onSelected: (_) {
                      final list = cKey == null ? geoScenes : geoScenes.where((s) => s.tab.startsWith('$cKey ·')).toList();
                      setState(() {
                        _cat = cKey;
                        if (list.isNotEmpty && !list.any((s) => s.key == _key)) {
                          _key = list.first.key;
                          _sel = list.first.notes.first.id;
                        }
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: _visibleScenes.map((s) {
                final on = s.key == _key;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s.tab, style: const TextStyle(fontSize: 12.5)),
                    selected: on,
                    onSelected: (_) => setState(() {
                      _key = s.key;
                      _sel = s.notes.first.id;
                    }),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 20),
              children: [
                Text(scene.title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF2E7D6B))),
                const SizedBox(height: 2),
                Text(scene.why, style: const TextStyle(fontSize: 12.5, color: Color(0xFF5B6B62), height: 1.45)),
                const SizedBox(height: 8),
                // 几何画布（点·线·面）
                LayoutBuilder(builder: (ctx, box) {
                  final w = box.maxWidth;
                  final scale = w / kGeoW;
                  final h = kGeoH * scale;
                  return Container(
                    height: h,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAFCFB),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFDFE7E2)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: GestureDetector(
                      onTapUp: (d) {
                        // 命中最近的带 id 点
                        String? hit;
                        var best = 22.0;
                        for (final p in scene.prims.where((e) => e.kind == GeoKind.point && e.id != null)) {
                          final q = Offset(p.a.dx * scale, p.a.dy * scale);
                          final dist = (q - d.localPosition).distance;
                          if (dist < best) {
                            best = dist;
                            hit = p.id;
                          }
                        }
                        _pick(hit);
                      },
                      child: CustomPaint(
                        size: Size(w, h),
                        painter: GeoPainter(scene: scene, selectedId: _sel, scale: scale, origin: Offset.zero),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 6),
                const Text('点 = 阈值点 · 线/箭头 = 通路/方向 · 曲线 = 变化趋势 · 面 = 区域/容量/膜（可点图中的圆点）',
                    style: TextStyle(fontSize: 11, color: Color(0xFF5B6B62))),
                const SizedBox(height: 10),
                // 说明卡：为什么 + 怎么如此
                ...scene.notes.map((n) {
                  final on = n.id == _sel;
                  final c = verdictColor(n.vcls);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _sel = n.id),
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: on ? const Color(0xFFF1F8F6) : const Color(0xFFFAFCFB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: on ? const Color(0xFF2E7D6B) : const Color(0xFFDFE7E2), width: on ? 1.5 : 1),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(n.label, style: const TextStyle(fontSize: 11.5, color: Color(0xFF5B6B62))),
                            const SizedBox(height: 2),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              children: [
                                Text(n.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                  decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                                  child: Text(n.verdict, style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w600)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(n.body, style: const TextStyle(fontSize: 12.8, height: 1.55)),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0x0D2E7D6B),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Text('怎么如此 ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF2E7D6B))),
                                Expanded(child: Text(n.how, style: const TextStyle(fontSize: 12, height: 1.5))),
                              ]),
                            ),
                            const SizedBox(height: 4),
                            Text('依据：${n.ref}', style: const TextStyle(fontSize: 11, color: Color(0xFF5B6B62))),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 2),
                const Text('几何图是示意：只表达"位置、通路、缺口、阈值、斜率、比值"这些关系；机制与数值只来自 08-药疗 / 12-饲疗 / 13-相牧 原文。',
                    style: TextStyle(fontSize: 11, color: Color(0xFF5B6B62), height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
