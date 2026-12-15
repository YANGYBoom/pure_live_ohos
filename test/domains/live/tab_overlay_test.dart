import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/core/widgets/scrollable_tab_bar.dart';
import 'package:pure_live/domains/live/presentation/playback/widgets/danmaku/danmaku_tab.dart';

void main() {
  testWidgets('ScrollableTabBar suppresses the square selected overlay by default', (tester) async {
    final controller = TabController(length: 3, vsync: tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ScrollableTabBar(
            controller: controller,
            tabs: const [
              Tab(text: 'A'),
              Tab(text: 'B'),
              Tab(text: 'C'),
            ],
          ),
        ),
      ),
    );

    final inks = tester.widgetList<InkWell>(find.descendant(of: find.byType(TabBar), matching: find.byType(InkWell)));
    expect(inks, isNotEmpty);
    for (final ink in inks) {
      expect(ink.overlayColor?.resolve(<WidgetState>{WidgetState.selected}), Colors.transparent);
      expect(ink.splashFactory, same(NoSplash.splashFactory));
    }

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('danmaku section tabs keep the underline as the only selected affordance', (tester) async {
    final controller = TabController(length: 4, vsync: tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DanmakuSectionTabBar(controller: controller, tabs: const ['弹幕', 'SC', '设置', '屏蔽']),
        ),
      ),
    );

    final inks = tester.widgetList<InkWell>(find.descendant(of: find.byType(TabBar), matching: find.byType(InkWell)));
    expect(inks, isNotEmpty);
    for (final ink in inks) {
      expect(ink.overlayColor?.resolve(<WidgetState>{WidgetState.selected}), Colors.transparent);
      expect(ink.splashFactory, same(NoSplash.splashFactory));
    }
    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    expect(tabBar.indicator, isA<UnderlineTabIndicator>());

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
