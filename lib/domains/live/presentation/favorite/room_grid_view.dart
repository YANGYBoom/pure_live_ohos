import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/platform/glass_nav_bar.dart';
import 'package:pure_live/core/platform/platform_utils.dart';
import 'package:pure_live/core/source_check/source_check_result_store.dart';
import 'package:pure_live/domains/live/presentation/favorite/favorite_controller.dart';
import 'package:pure_live/domains/live/presentation/widgets/room_card.dart';
import 'package:pure_live/domains/live/presentation/widgets/room_card_layout.dart';
import 'package:pure_live/domains/live/presentation/widgets/source_check_status.dart';

@visibleForTesting
bool shouldWrapFavoritePullToRefresh({required double viewportWidth, required bool isMobilePlatform}) {
  // A wide Android/iOS tablet still uses the touch-first home shell and must
  // keep pull-to-refresh. Width alone only selects the responsive grid; it is
  // not a reliable desktop-platform signal.
  return isMobilePlatform || viewportWidth <= 680;
}

class RoomGridView extends StatefulWidget {
  const RoomGridView({
    super.key,
    required this.siteId,
    required this.scrollController,
    required this.displayList,
    this.emptyBuilder,
    this.groupByLiveStatus = false,
  });

  final String siteId;
  final ScrollController scrollController;
  final List<LiveRoom> displayList;
  final WidgetBuilder? emptyBuilder;

  /// 关注页要求把已开播（含录播）和未开播分成两组显示。
  final bool groupByLiveStatus;

  @override
  State<RoomGridView> createState() => _RoomGridViewState();
}

class _RoomGridViewState extends State<RoomGridView> {
  /// 直播源检测的分类筛选，null 表示「全部」。
  final Rx<SourceCheckCategory?> _checkFilter = Rxn<SourceCheckCategory>();

  FavoriteController get controller => Get.find<FavoriteController>();

  @override
  void dispose() {
    _checkFilter.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraint) {
        final width = constraint.maxWidth;
        return Obx(() {
          final SourceCheckResultStore checkStore = SourceCheckResultStore.instance;
          // 订阅检测结果与筛选值：检测结束或切换分类时列表立即重排。
          checkStore.revision.value;
          final SourceCheckCategory? category = checkStore.hasAnyResult ? _checkFilter.value : null;
          final List<LiveRoom> rooms = checkStore.arrange(widget.displayList, category: category);
          final dense = SettingsService.to.app.enableDenseFavorites.v;
          final spacing = SettingsService.to.theme.liveGridCrossAxisSpacing;
          final mainAxisSpacing = SettingsService.to.theme.liveGridMainAxisSpacing;
          final roomCardAppearance = SettingsService.to.roomCard.resolve();
          final isVerifyingFavorites = controller.isVerifyingFavorites.value;
          // 手机上保持双列（与热门 / 分区一致）；旧实现在窄屏退化成单列，
          // 卡片被拉成一整屏，标题和主播名之间的留白显得特别空。
          var crossAxisCount = width > 1280 ? 4 : (width > 960 ? 3 : 2);
          if (dense) {
            crossAxisCount = width > 1280 ? 5 : (width > 960 ? 4 : (width > 640 ? 3 : 2));
          }

          Widget buildEmptyScrollable(ScrollPhysics physics) {
            return CustomScrollView(
              controller: widget.scrollController,
              physics: physics,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: widget.displayList.isEmpty
                      ? widget.emptyBuilder?.call(context) ??
                            AppStatusView(
                              type: AppStatusType.empty,
                              icon: Icons.favorite_rounded,
                              title: i18n('empty_favorite_online_title'),
                              subtitle: i18n('empty_favorite_online_subtitle'),
                            )
                      : Center(
                          child: Text(
                            i18n('source_check_filter_empty'),
                            style: AppTextStyles.t12.copyWith(color: Theme.of(context).hintColor),
                          ),
                        ),
                ),
              ],
            );
          }

          Widget buildScrollable(ScrollPhysics physics) {
            if (rooms.isEmpty) return buildEmptyScrollable(physics);

            final itemWidth = (width - 24 - spacing * (crossAxisCount - 1)) / crossAxisCount;
            final gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: spacing,
              mainAxisSpacing: mainAxisSpacing,
              mainAxisExtent: RoomCardLayoutMetrics.gridMainAxisExtent(
                itemWidth: itemWidth,
                appearance: roomCardAppearance,
                dense: dense,
                textScaler: MediaQuery.textScalerOf(context),
              ),
            );
            RoomCard cardFor(LiveRoom room) => RoomCard(
              key: ValueKey('${room.platform}:${room.roomId}'),
              room: room,
              dense: dense,
              statusPending: isVerifyingFavorites || room.isLiveStatusPending,
              statusPendingLabel: isVerifyingFavorites
                  ? i18n('favorite_status_verifying')
                  : i18n('favorite_status_unknown'),
              // 关注页每个封面的左上角都要能看出来自哪个平台。
              forceCoverPlatformBadge: true,
            );

            // 关注页：已开播（含录播）在上，未开播在下，各带分组标题。
            if (widget.groupByLiveStatus) {
              final live = rooms.where((room) => room.isPlayableNow).toList();
              final offline = rooms.where((room) => !room.isPlayableNow).toList();
              Widget sectionHeader(String label, int count) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                    child: Row(
                      children: [
                        Text(label, style: AppTextStyles.t15.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(width: 6),
                        Text(
                          '$count',
                          style: AppTextStyles.t12.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                );
              }

              Widget sectionGrid(List<LiveRoom> sectionRooms) {
                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  sliver: SliverGrid.builder(
                    gridDelegate: gridDelegate,
                    itemCount: sectionRooms.length,
                    itemBuilder: (context, index) => cardFor(sectionRooms[index]),
                  ),
                );
              }

              final grouped = CustomScrollView(
                controller: widget.scrollController,
                physics: physics,
                scrollCacheExtent: ScrollCacheExtent.pixels(width > 680 ? 480 : 320),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  if (live.isNotEmpty) sectionHeader(i18n('online_room_title'), live.length),
                  if (live.isNotEmpty) sectionGrid(live),
                  if (offline.isNotEmpty) sectionHeader(i18n('offline_room_title'), offline.length),
                  if (offline.isNotEmpty) sectionGrid(offline),
                  SliverToBoxAdapter(child: SizedBox(height: 12 + GlassNavBar.contentInset)),
                ],
              );
              if (!checkStore.hasAnyResult) return grouped;
              return Column(
                children: [
                  SourceCheckCategoryFilterBar(selection: _checkFilter, rooms: widget.displayList),
                  Expanded(child: grouped),
                ],
              );
            }

            final Widget grid = GridView.builder(
              padding: EdgeInsets.only(left: 12, right: 12, top: 12, bottom: 12 + GlassNavBar.contentInset),
              controller: widget.scrollController,
              physics: physics,
              scrollCacheExtent: ScrollCacheExtent.pixels(width > 680 ? 480 : 320),
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: true,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              gridDelegate: gridDelegate,
              itemCount: rooms.length,
              itemBuilder: (context, index) => cardFor(rooms[index]),
            );

            if (!checkStore.hasAnyResult) return grid;
            return Column(
              children: [
                SourceCheckCategoryFilterBar(selection: _checkFilter, rooms: widget.displayList),
                Expanded(child: grid),
              ],
            );
          }

          if (!shouldWrapFavoritePullToRefresh(viewportWidth: width, isMobilePlatform: PlatformUtils.isMobile)) {
            return buildScrollable(const PureLiveScrollPhysics(parent: AlwaysScrollableScrollPhysics()));
          }

          // EasyRefresh must own the exact physics installed on the vertical
          // child. Supplying PureLiveScrollPhysics directly made Android's
          // outer ClampingScrollPhysics consume boundary movement before the
          // refresh header could observe it, so the callback existed while the
          // pull animation never armed.
          return buildFavoritePullToRefresh(
            siteId: widget.siteId,
            onRefresh: controller.refreshData,
            childBuilder: (_, physics) => buildScrollable(physics),
          );
        });
      },
    );
  }
}

@visibleForTesting
Widget buildFavoritePullToRefresh({
  required String siteId,
  required Future<void> Function() onRefresh,
  required ERChildBuilder childBuilder,
}) {
  return EasyRefresh.builder(
    key: ValueKey('favorite_pull_to_refresh_$siteId'),
    header: MaterialHeader(
      key: ValueKey('favorite_pull_to_refresh_indicator_$siteId'),
      triggerOffset: 72,
      triggerWhenRelease: true,
      clamping: true,
    ),
    triggerAxis: Axis.vertical,
    onRefresh: onRefresh,
    childBuilder: childBuilder,
  );
}
