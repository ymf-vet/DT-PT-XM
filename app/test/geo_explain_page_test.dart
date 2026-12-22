// 解释器页面渲染测试：标题、图、说明卡（为什么 + 怎么如此）都出现。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/ui/geo_explain.dart';

void main() {
  testWidgets('GeoExplainPage：渲染首个场景 + 说明卡（为什么/怎么如此）', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GeoExplainPage()));
    await tester.pumpAndSettle();

    expect(find.text('解释器'), findsOneWidget);
    expect(find.text('药 · 对乙酰氨基酚（猫）'), findsWidgets);
    // 画布存在
    expect(find.byType(CustomPaint), findsWidgets);
    // 说明卡在首屏下方：拖动列表让它出现
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.textContaining('怎么如此'), findsWidgets);
    expect(find.textContaining('依据：'), findsWidgets);
  });

  testWidgets('GeoExplainPage：切到热应激场景显示 28°C', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GeoExplainPage(sceneKey: 'heat')));
    await tester.pumpAndSettle();
    expect(find.textContaining('28'), findsWidgets);
    expect(find.textContaining('热应激'), findsWidgets);
  });

  testWidgets('GeoExplainPage：切到牛磺酸场景显示 200/400', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GeoExplainPage(sceneKey: 'taurine')));
    await tester.pumpAndSettle();
    expect(find.textContaining('牛磺酸'), findsWidgets);
    expect(find.textContaining('200'), findsWidgets);
  });
}
