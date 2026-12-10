import 'package:pure_live/core/utils/live_quality_label.dart';
import 'package:pure_live/core/index.dart';
import 'package:pure_live/domains/live/presentation/playback/states/player_state.dart';
import 'package:pure_live/domains/live/presentation/playback/controllers/live_play_controller.dart';

class ResolutionSelector extends StatelessWidget {
  const ResolutionSelector({super.key, required this.controller});

  final LivePlayController controller;

  Future<void> _choose(BuildContext context) async {
    controller.updateUI(isMenuOpen: true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (sheetContext) => FractionallySizedBox(
          heightFactor: 0.65,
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
                        child: Text(i18n('toolbox_select_quality'), style: Theme.of(sheetContext).textTheme.titleLarge),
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
                    itemCount: state.player.qualites.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final selected = index == state.player.currentQuality;
                      return ListTile(
                        selected: selected,
                        selectedTileColor: colors.primaryContainer,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        title: Text(state.player.qualites[index].playbackLabel),
                        trailing: selected ? Icon(Icons.check_circle_rounded, color: colors.primary) : null,
                        onTap: switching
                            ? null
                            : () async {
                                // Resolve live state at selection time; never reuse a stale URL/line snapshot.
                                final current = controller.state.value;
                                if (!current.room.success || index >= current.player.qualites.length) return;
                                Navigator.of(sheetContext).pop();
                                await controller.setResolution(
                                  ReloadDataType.changeQuality,
                                  index,
                                  current.player.currentLineIndex,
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
    if (!state.room.success || state.player.qualites.isEmpty) return const SizedBox.shrink();
    final switching = controller.playerController.isStreamSwitching.value;
    return TextButton(
      key: const ValueKey('room-quality-selector'),
      onPressed: switching ? null : () => _choose(context),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (switching) ...[
            const SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 1.8)),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(state.player.qualitySafe.playbackLabel, maxLines: 1, overflow: TextOverflow.ellipsis)),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
        ],
      ),
    );
  });
}
