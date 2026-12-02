import 'dart:math' as math;

import 'package:remixicon/remixicon.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/platform/glass_nav_bar.dart';
import 'package:pure_live/domains/live/presentation/widgets/room_card.dart';

class PopularGridView extends StatelessWidget {
  final String tag;
  const PopularGridView(this.tag, {super.key});

  BasePageScrollAndStateBone<LiveRoom> get controller =>
      Get.find<BasePageScrollAndStateBone<LiveRoom>>(tag: tag);

  Widget _buildFeaturedHeading(BuildContext context, LiveRoom room) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 9),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 17,
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              i18n('featured_today'),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (room.isLiveNow)
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle_rounded, size: 10, color: colors.primary),
                    const SizedBox(width: 5),
                    Text(
                      i18n('live_now'),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraint) {
        final width = constraint.maxWidth;
        final crossAxisCount = width > 1280
            ? 5
            : (width > 960 ? 4 : (width > 640 ? 3 : 2));
        return BasePageView<BasePageScrollAndStateBone<LiveRoom>, LiveRoom>(
          controller: controller,
          showScrollToTopBtn: SettingsService.to.page.showScrollToTopBtn.v,
          pageSizeOptions: SettingsService.to.page.pageSizeOptions,
          showPageSizeSelector: SettingsService.to.page.showPageSizeSelector.v,
          emptyBuilder: (c) => AppStatusView(
            type: AppStatusType.empty,
            icon: RemixIcons.fire_fill,
            title: i18n("empty_live_title"),
            subtitle: i18n("empty_live_subtitle"),
            buttonText: i18n('refresh'),
            onButtonPressed: () => controller.refreshData(),
          ),
          contentBuilder: (context, list, scrollController) {
            final spacing = math
                .max(12, SettingsService.to.theme.crossAxisSpacing.v)
                .toDouble();
            final mainAxisSpacing = math
                .max(16, SettingsService.to.theme.mainAxisSpacing.v)
                .toDouble();
            final int featuredCount = list.isEmpty ? 0 : 1;
            final int gridRoomCount = list.length - featuredCount;
            final int rows =
                (gridRoomCount + crossAxisCount - 1) ~/ crossAxisCount;
            // The first current-platform result gets a larger editorial card.
            // Remaining rooms keep the existing responsive grid and card settings.
            return CustomScrollView(
              controller: scrollController,
              scrollCacheExtent: ScrollCacheExtent.pixels(
                width > 680 ? 480 : 320,
              ),
              semanticChildCount: list.length,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                if (featuredCount > 0)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildFeaturedHeading(context, list.first),
                          RepaintBoundary(
                            child: IndexedSemantics(
                              index: 0,
                              child: RoomCard(
                                key: ValueKey(
                                  '${list.first.platform}:${list.first.roomId}',
                                ),
                                room: list.first,
                                dense: false,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (rows > 0)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 17,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            i18n('popular_live_streams'),
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (rows > 0)
                  SliverPadding(
                    padding: EdgeInsets.only(
                      left: 12,
                      right: 12,
                      top: 0,
                      bottom: 12 + GlassNavBar.contentInset,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, row) => Padding(
                          padding: EdgeInsets.only(
                            bottom: row + 1 < rows
                                ? mainAxisSpacing
                                : 0,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (
                                var column = 0;
                                column < crossAxisCount;
                                column++
                              ) ...[
                                if (column > 0) SizedBox(width: spacing),
                                Expanded(
                                  child:
                                      row * crossAxisCount + column <
                                          gridRoomCount
                                      ? RepaintBoundary(
                                          child: IndexedSemantics(
                                            index:
                                                row * crossAxisCount +
                                                column +
                                                featuredCount,
                                            child: RoomCard(
                                              key: ValueKey(
                                                '${list[row * crossAxisCount + column + featuredCount].platform}:${list[row * crossAxisCount + column + featuredCount].roomId}',
                                              ),
                                              room:
                                                  list[row * crossAxisCount +
                                                      column +
                                                      featuredCount],
                                              dense: true,
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ],
                          ),
                        ),
                        childCount: rows,
                        addAutomaticKeepAlives: false,
                        addRepaintBoundaries: false,
                        addSemanticIndexes: false,
                      ),
                    ),
                  ),
                if (featuredCount > 0 && rows == 0)
                  SliverToBoxAdapter(
                    child: SizedBox(height: 12 + GlassNavBar.contentInset),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
