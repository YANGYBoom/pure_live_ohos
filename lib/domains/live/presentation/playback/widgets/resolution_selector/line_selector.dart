import 'package:pure_live/core/index.dart';
import 'package:pure_live/domains/live/presentation/playback/states/player_state.dart';
import 'package:pure_live/domains/live/presentation/playback/controllers/live_play_controller.dart';

class LineSelector extends StatelessWidget {
  const LineSelector({super.key, required this.controller});
  final LivePlayController controller;

  String _name(int index) => i18n('toolbox_line', args: {'index': (index + 1).toString()});

  Future<void> _choose(BuildContext context) async {
    controller.updateUI(isMenuOpen: true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (sheetContext) => FractionallySizedBox(
          heightFactor: 0.55,
          child: Obx(() {
            final state = controller.state.value;
            final switching = controller.playerController.isStreamSwitching.value;
            final colors = Theme.of(sheetContext).colorScheme;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(i18n('select_play_line'), style: Theme.of(sheetContext).textTheme.titleLarge),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        tooltip: MaterialLocalizations.of(sheetContext).closeButtonTooltip,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                if (switching) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: state.player.lineCount,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final selected = index == state.player.currentLineIndex;
                      return ListTile(
                        selected: selected,
                        selectedTileColor: colors.primaryContainer,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        leading: const Icon(Icons.route_rounded),
                        title: Text(_name(index)),
                        trailing: selected ? Icon(Icons.check_circle_rounded, color: colors.primary) : null,
                        onTap: switching
                            ? null
                            : () async {
                                final current = controller.state.value;
                                if (!current.room.success ||
                                    !current.player.hasPlaybackSource ||
                                    index >= current.player.lineCount) {
                                  return;
                                }
                                Navigator.of(sheetContext).pop();
                                await controller.setResolution(
                                  ReloadDataType.changeLine,
                                  current.player.currentQuality,
                                  index,
                                );
                              },
                      );
                    },
                  ),
                ),
              ],
            );
          }),
        ),
      );
    } finally {
      controller.updateUI(isMenuOpen: false);
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final state = controller.state.value;
    if (!state.room.success || !state.player.hasPlaybackSource || state.player.lineCount <= 0) {
      return const SizedBox.shrink();
    }
    final currentIndex = state.player.currentLineIndex.clamp(0, state.player.lineCount - 1);
    final switching = controller.playerController.isStreamSwitching.value;
    return TextButton(
      key: const ValueKey('room-line-selector'),
      onPressed: switching ? null : () => _choose(context),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(_name(currentIndex), maxLines: 1, overflow: TextOverflow.ellipsis)),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
        ],
      ),
    );
  });
}
