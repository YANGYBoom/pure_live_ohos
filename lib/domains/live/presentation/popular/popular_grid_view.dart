import 'package:remixicon/remixicon.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/platform/glass_nav_bar.dart';
import 'package:pure_live/core/source_check/source_check_result_store.dart';
import 'package:pure_live/domains/live/presentation/widgets/room_card.dart';
import 'package:pure_live/domains/live/presentation/widgets/source_check_status.dart';
import 'package:pure_live/domains/live/data/favorite_room_controller.dart';
import 'package:pure_live/domains/live/presentation/popular/favorite_room_rail.dart';

class PopularGridView extends StatefulWidget {
  final String tag;
  const PopularGridView(this.tag, {super.key});

  @override
  State<PopularGridView> createState() => _PopularGridViewState();
}

class _PopularGridViewState extends State<PopularGridView> {
  /// 直播源检测的分类筛选，null 表示「全部」。
  final Rx<SourceCheckCategory?> _checkFilter = Rxn<SourceCheckCategory>();

  BasePageScrollAndStateBone<LiveRoom> get controller =>
      Get.find<BasePageScrollAndStateBone<LiveRoom>>(tag: widget.tag);

  @override
  void dispose() {
    _checkFilter.close();
    super.dispose();
  }

  Widget _buildFavoriteRail() {
    return Obx(() {
      final favorites = FavoriteRoomController.to;
      return FavoriteRoomRail(
        rooms: selectFavoriteRailRooms(favorites.favoriteRooms.v, favorites.hotAreasList, widget.tag),
        title: i18n('favorites_title'),
        onRoomTap: (room) => AppNavigator.toLiveRoomDetail(liveRoom: room),
      );
    });
  }

  Widget _buildFeaturedHeading(BuildContext context, LiveRoom room) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 9),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 17,
            decoration: BoxDecoration(color: colors.primary, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              i18n('featured_today'),
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: colors.onSurface, fontWeight: FontWeight.w700),
            ),
          ),
          if (room.isLiveNow)
            DecoratedBox(
              decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle_rounded, size: 10, color: colors.primary),
                    const SizedBox(width: 5),
                    Text(
                      i18n('live_now'),
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: colors.onPrimaryContainer, fontWeight: FontWeight.w600),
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
        final crossAxisCount = width > 1280 ? 5 : (width > 960 ? 4 : (width > 640 ? 3 : 2));
        return Column(
          children: [
            // 计数只统计当前平台列表，切换平台后随列表一起变化。
            Obx(() {
              final SourceCheckResultStore store = SourceCheckResultStore.instance;
              store.revision.value;
              return SourceCheckCategoryFilterBar(
                selection: _checkFilter,
                rooms: controller.list,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              );
            }),
            Expanded(
              child: BasePageView<BasePageScrollAndStateBone<LiveRoom>, LiveRoom>(
                controller: controller,
                showScrollToTopBtn: SettingsService.to.page.showScrollToTopBtn.v,
                pageSizeOptions: SettingsService.to.page.pageSizeOptions,
                showPageSizeSelector: SettingsService.to.page.showPageSizeSelector.v,
                emptyBuilder: (c) => FavoriteRailEmptyState(
                  rail: _buildFavoriteRail(),
                  status: AppStatusView(
                      type: AppStatusType.empty,
                      icon: RemixIcons.fire_fill,
                      title: i18n("empty_live_title"),
                      subtitle: i18n("empty_live_subtitle"),
                      buttonText: i18n('refresh'),
                      onButtonPressed: () => controller.refreshData(),
                  ),
                ),
                contentBuilder: (context, list, scrollController) {
                  // contentBuilder 在 LayoutBuilder 中执行，不属于 BasePageView 的 Obx
                  // 依赖收集范围，这里自带 Obx 才能响应筛选与检测结果变化。
                  return Obx(() {
                    final SourceCheckResultStore checkStore = SourceCheckResultStore.instance;
                    // 订阅检测结果与筛选值：检测结束或切换分类时列表立即重排。
                    checkStore.revision.value;
                    final SourceCheckCategory? category = checkStore.hasAnyResult ? _checkFilter.value : null;
                    final List<LiveRoom> rooms = checkStore.arrange(list, category: category);
                    final spacing = SettingsService.to.theme.liveGridCrossAxisSpacing;
                    final mainAxisSpacing = SettingsService.to.theme.liveGridMainAxisSpacing;
                    final int featuredCount = rooms.isEmpty ? 0 : 1;
                    final int gridRoomCount = rooms.length - featuredCount;
                    final int rows = (gridRoomCount + crossAxisCount - 1) ~/ crossAxisCount;
                    // The first current-platform result gets a larger editorial card.
                    // Remaining rooms keep the existing responsive grid and card settings.
                    return CustomScrollView(
                      controller: scrollController,
                      scrollCacheExtent: ScrollCacheExtent.pixels(width > 680 ? 480 : 320),
                      semanticChildCount: rooms.length,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      slivers: [
                        if (rooms.isEmpty && list.isNotEmpty)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                              child: Text(
                                i18n('source_check_filter_empty'),
                                style: AppTextStyles.t12.copyWith(color: Theme.of(context).hintColor),
                              ),
                            ),
                          ),
                        SliverToBoxAdapter(child: _buildFavoriteRail()),
                        if (featuredCount > 0)
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildFeaturedHeading(context, rooms.first),
                                  RepaintBoundary(
                                    child: IndexedSemantics(
                                      index: 0,
                                      child: RoomCard(
                                        key: ValueKey('${rooms.first.platform}:${rooms.first.roomId}'),
                                        room: rooms.first,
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
                                  padding: EdgeInsets.only(bottom: row + 1 < rows ? mainAxisSpacing : 0),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      for (var column = 0; column < crossAxisCount; column++) ...[
                                        if (column > 0) SizedBox(width: spacing),
                                        Expanded(
                                          child: row * crossAxisCount + column < gridRoomCount
                                              ? RepaintBoundary(
                                                  child: IndexedSemantics(
                                                    index: row * crossAxisCount + column + featuredCount,
                                                    child: RoomCard(
                                                      key: ValueKey(
                                                        '${rooms[row * crossAxisCount + column + featuredCount].platform}:${rooms[row * crossAxisCount + column + featuredCount].roomId}',
                                                      ),
                                                      room: rooms[row * crossAxisCount + column + featuredCount],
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
                          SliverToBoxAdapter(child: SizedBox(height: 12 + GlassNavBar.contentInset)),
                      ],
                    );
                  });
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
