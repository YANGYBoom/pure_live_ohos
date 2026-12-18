import 'package:pure_live/core/index.dart';
import 'package:pure_live/domains/live/presentation/playback/controllers/live_play_controller.dart';
import 'package:pure_live/domains/live/presentation/playback/widgets/resolution_selector/playback_choice_button.dart';
import 'package:pure_live/domains/live/presentation/playback/widgets/video_player/web_split_controller.dart';

/// PK / 连麦分屏的单人视角切换入口。
///
/// 之前这个入口只活在内嵌网页底部一条浮在画面上的条里 —— 网页自己的控件和
/// 系统沉浸底栏都能把它盖住，等于不存在。现在它和清晰度、线路并排站在播放器
/// 控制条上：位置固定、不跟网页内容抢层级。
///
/// 只在页面确认有两格以上时才出现。单主播房间硬给一个按钮，点下去什么都不会
/// 发生，比没有按钮更糟。
class SplitSelector extends StatelessWidget {
  const SplitSelector({super.key, required this.controller});

  final LivePlayController controller;

  Future<void> _choose(BuildContext context) async {
    final split = controller.webSplit;
    controller.updateUI(isMenuOpen: true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (sheetContext) => AnimatedBuilder(
          // 页面在面板打开期间仍可能推送新的人数 / 索引，面板要跟着刷新，
          // 否则用户点到的「第三格」可能已经不存在了。
          animation: split,
          builder: (sheetContext, _) => FractionallySizedBox(
            heightFactor: 0.45,
            child: _SplitSheet(split: split, sheetContext: sheetContext),
          ),
        ),
      );
    } finally {
      controller.updateUI(isMenuOpen: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller.webSplit,
      builder: (context, _) {
        final split = controller.webSplit;
        if (!split.hasSplit) return const SizedBox.shrink();
        // 左侧间距由 PlaybackControlsLayout 在相邻 chip 之间补，这里不再自带：
        // 网页播放时它是这一行的第一个 chip，自带间隔会和上面信息块的 16dp
        // 内缩线错开 8dp。
        return PlaybackChoiceButton(
          key: const ValueKey('room-split-selector'),
          icon: split.isFocused ? Icons.fullscreen_exit_rounded : Icons.grid_view_rounded,
          label: split.isFocused ? _focusLabel(split) : i18nOr('web_split_switch', 'PK 分屏'),
          tooltip: i18nOr('web_split_switch_desc', '切换 PK 分屏视角，只看其中一位主播'),
          onPressed: () => _choose(context),
        );
      },
    );
  }

  /// 已进单人视角时，chip 直接显示「正在看谁」，不用打开面板才知道。
  ///
  /// 这里收的是控制器而不是 `SplitSnapshot`：快照类型带 `@visibleForTesting`，
  /// 只允许在定义它的文件和测试里出现，UI 层通过控制器的 getter 读同一份数据。
  String _focusLabel(WebSplitController split) {
    final index = split.focused;
    final names = split.names;
    if (index < 0 || index >= names.length) return i18nOr('web_split_switch', 'PK 分屏');
    final name = names[index].trim();
    return name.isEmpty ? i18nOr('web_split_switch', 'PK 分屏') : name;
  }
}

class _SplitSheet extends StatelessWidget {
  const _SplitSheet({required this.split, required this.sheetContext});

  final WebSplitController split;
  final BuildContext sheetContext;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final names = split.names;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  i18nOr('web_split_switch', 'PK 分屏'),
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(sheetContext).pop(),
                tooltip: MaterialLocalizations.of(sheetContext).closeButtonTooltip,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            itemCount: names.length + (split.isFocused ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              // 最后一格固定是「退出单人视角」，全屏后必须有明确的退出入口，
              // 否则用户会困在单人画面里，连 PK 分数都看不到。
              if (split.isFocused && index == names.length) {
                return ListTile(
                  key: const ValueKey('split-cell-exit'),
                  leading: const Icon(Icons.grid_view_rounded),
                  title: Text(i18nOr('web_split_show_all', '显示全部画面')),
                  onTap: () {
                    final current = split.focused;
                    Navigator.of(sheetContext).pop();
                    if (current >= 0) split.toggleSplitFocus(current);
                  },
                );
              }
              final selected = split.focused == index;
              final label = names[index].trim();
              return ListTile(
                key: ValueKey<String>('split-cell-$index'),
                selected: selected,
                selectedTileColor: colors.primaryContainer,
                leading: Icon(selected ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded),
                title: Text(label.isEmpty ? i18nOr('web_split_unnamed', '主播') : label),
                trailing: selected ? Icon(Icons.check_circle_rounded, color: colors.primary) : null,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  split.toggleSplitFocus(index);
                },
              );
            },
          ),
        ),
        // 声音只能如实说明分不开，不给任何「按下去就只留一个人声音」的假按钮。
        // 实测：video 是 muted 的、音轨数 0、页面无 <audio> 元素，声音由
        // Agora 5.x 走 AudioWorklet 直接输出，前端没有任何可开关的分轨。
        if (split.isFocused && split.audio == SplitAudioMode.merged)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Text(
              i18nOr('web_split_audio_merged', '这个房间把几位主播的声音混成一路，切单人视角时没法只留一个人的声音'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.35),
            ),
          ),
      ],
    );
  }
}