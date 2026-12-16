import 'package:remixicon/remixicon.dart';
import 'package:pure_live/core/index.dart';
import 'package:pure_live/domains/live/presentation/hot_areas/hot_areas_controller.dart';
import 'package:pure_live/domains/live/presentation/widgets/platform_tab.dart';
import 'package:pure_live/domains/live/data/favorite_room_controller.dart';

class HotAreasPage extends GetView<HotAreasController> {
  const HotAreasPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(i18n('platform_display'))),
      body: ListView(
        physics: const PureLiveScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          _buildTipBanner(theme),
          const SizedBox(height: 16),
          context.buildGroupTitle(i18n('platform_display')),
          Obx(() {
            if (controller.sites.isEmpty) return const SizedBox.shrink();
            final visibleCount = FavoriteRoomController.to.hotAreasList.length;

            return Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: theme.dividerColor.withValues(alpha: 0.05), width: 0.5),
              ),
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: controller.sites.length,
                onReorderItem: (oldIndex, newIndex) => controller.onReorder(oldIndex, newIndex),
                itemBuilder: (context, index) {
                  final item = controller.sites[index];
                  final bool isShow = controller.isSiteVisible(item.id);
                  final bool canReorder = isShow && visibleCount > 1;
                  final bool isTop = FavoriteRoomController.to.hotAreasList.v.firstOrNull == item.id;

                  Widget buildControls() => Row(
                    key: ValueKey('platform-controls-${item.id}'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        key: ValueKey('platform-switch-${item.id}'),
                        value: isShow,
                        activeThumbColor: theme.colorScheme.primary,
                        onChanged: (bool value) => controller.onChanged(item.id, value),
                      ),
                      if (canReorder && !isTop) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: i18n('move_to_top'),
                          child: InkResponse(
                            key: ValueKey('platform-top-${item.id}'),
                            onTap: () => controller.moveToTop(item.id),
                            radius: 22,
                            child: const SizedBox.square(
                              dimension: kMinInteractiveDimension,
                              child: Center(child: Icon(Remix.arrow_up_double_line, size: 20)),
                            ),
                          ),
                        ),
                      ],
                      if (canReorder) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: i18n('drag_to_sort_tip'),
                          child: ReorderableDragStartListener(
                            key: ValueKey('platform-drag-${item.id}'),
                            index: index,
                            child: const SizedBox.square(
                              dimension: kMinInteractiveDimension,
                              child: Center(child: Icon(RemixIcons.sort_asc, size: 20)),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );

                  // 整行也可以长按拖拽：单独的拖拽把手很难点中。
                  return ReorderableDelayedDragStartListener(
                    key: ValueKey(item.id),
                    index: index,
                    enabled: canReorder,
                    child: Material(
                      color: Colors.transparent,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final title = Text(
                            item.name,
                            key: ValueKey('platform-title-${item.id}'),
                            style: AppTextStyles.t15.copyWith(fontWeight: FontWeight.w600),
                          );
                          final controls = buildControls();
                          final stackControls =
                              constraints.maxWidth < 360 || MediaQuery.textScalerOf(context).scale(1) > 1.5;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            title: stackControls
                                ? Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [title, const SizedBox(height: 6), controls],
                                  )
                                : title,
                            leading: PlatformLogo(site: item, size: 24),
                            trailing: stackControls ? null : controls,
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            );
          }),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildTipBanner(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Remix.information_line, size: 18, color: theme.colorScheme.primary.withValues(alpha: 0.8)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${i18n('drag_to_sort_tip')}\n${i18n('at_least_one_platform_required')}',
              style: AppTextStyles.t13.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
