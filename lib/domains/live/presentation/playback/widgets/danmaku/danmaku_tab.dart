import 'package:pure_live/core/index.dart';
import 'package:pure_live/domains/live/presentation/playback/pages/super_chat_page.dart';
import 'package:pure_live/domains/live/presentation/playback/pages/keyword_block_page.dart';
import 'package:pure_live/domains/live/presentation/playback/pages/danmaku_settings_page.dart';
import 'package:pure_live/domains/live/presentation/playback/controllers/live_play_controller.dart';
import 'package:pure_live/domains/live/presentation/playback/widgets/danmaku/danmaku_list_view.dart';

class DanmakuTabView extends GetView<LivePlayController> {
  const DanmakuTabView({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final state = controller.state.value;
      // 网页播放（小心心这类）没有原生 VideoController，插件也不提供弹幕：
      // 这里如果沿用「无 controller = loading」，用户会看到一个永远转圈的
      // 弹幕区，而它永远不会开始。如实说明该平台不提供弹幕，把空间还给列表。
      if (controller.hasWebPlayback) {
        return ColoredBox(
          color: Theme.of(context).colorScheme.surface,
          child: AppStatusView(
            key: const ValueKey('web-playback-danmaku-unavailable'),
            type: AppStatusType.empty,
            title: i18nOr('web_playback_no_danmaku', '这个平台在网页里播，不提供弹幕'),
            subtitle: '',
          ),
        );
      }
      if (state.room.detail == null || state.player.videoController == null) {
        return AppStatusView(type: AppStatusType.loading, title: "", subtitle: "");
      }
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Column(
          children: [
            DanmakuSectionTabBar(controller: controller.tabController, tabs: controller.tabs),
            Expanded(
              child: TabBarView(
                controller: controller.tabController,
                physics: const PureLiveBoundedScrollPhysics(),
                children: [
                  SettingsService.to.danmaku.hideDanmaku.v
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(i18n('danmaku_display_disabled_hint'), textAlign: TextAlign.center),
                          ),
                        )
                      : DanmakuListView(room: state.room.detail!, controller: controller),
                  // RxList mutations do not invalidate this outer Obx unless
                  // its value is read while building. Snapshot it here so new
                  // SC entries appear immediately without switching tabs.
                  Obx(() => SuperChatPage(messages: controller.superChats.toList(growable: false))),
                  DanmakuSettingsPage(controller: state.player.videoController!),
                  const KeywordBlockPage(),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }
}

/// The four portrait room sections are navigation, not a free-scrolling chip
/// strip. Giving them equal bounded widths keeps the row fixed while the
/// associated [TabBarView] remains swipeable between its first and last page.
class DanmakuSectionTabBar extends StatelessWidget {
  const DanmakuSectionTabBar({super.key, required this.tabs, this.controller});

  final List<String> tabs;
  final TabController? controller;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 四个中文标签在 2 倍字号下无法塞满一行；此时改为可横向滚动的标签条，
    // 避免文字被裁成「弹幕列」「醒目留」。常字号仍保持等宽填满，符合设计图。
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final width = MediaQuery.sizeOf(context).width;
    final scrollable = textScale > 1.2 || width < 360;
    return Container(
      color: colors.surface,
      child: ScrollableTabBar(
        key: const ValueKey('live-danmaku-section-tabs'),
        isScrollable: scrollable,
        tabAlignment: scrollable ? TabAlignment.start : TabAlignment.fill,
        physics: const PureLiveBoundedScrollPhysics(),
        labelPadding: EdgeInsets.symmetric(horizontal: scrollable ? 12 : 4),
        controller: controller,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        indicatorPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 3),
          borderRadius: BorderRadius.circular(2),
          insets: const EdgeInsets.symmetric(horizontal: 14),
        ),
        // The underline is the only selected affordance; suppress the M3
        // square selected overlay that briefly appears on tab switch.
        overlayColor: ScrollableTabBar.noSelectionOverlay,
        splashFactory: ScrollableTabBar.noSelectionSplash,
        labelColor: Theme.of(context).colorScheme.onSurface,
        unselectedLabelColor: Theme.of(context).colorScheme.onSurfaceVariant,
        labelStyle: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w400),
        tabs: tabs.map((name) => Tab(text: name)).toList(growable: false),
      ),
    );
  }
}
