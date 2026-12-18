import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/widgets/common_avatar.dart';
import 'package:pure_live/domains/live/data/platforms/sites.dart';
import 'package:pure_live/domains/live/presentation/playback/controllers/live_play_controller.dart';
import 'package:pure_live/domains/recorder/presentation/widgets/record_action_button.dart';
import 'package:pure_live/domains/live/presentation/playback/widgets/button/live_play_menu_button.dart';
import 'package:pure_live/domains/live/presentation/playback/widgets/button/favorite_floating_button.dart';

class LivePlayHeader extends StatelessWidget implements PreferredSizeWidget {
  const LivePlayHeader({
    super.key,
    required this.controller,
    this.compactHeader = false,
    this.showRoomIdentity = true,
  });
  final LivePlayController controller;
  final bool compactHeader;

  /// 视频下方显示房间信息块时，标题栏改用设计图的「直播间」单标题，
  /// 关注按钮随主播信息一起移入信息块；自适应竖屏面板等未提供信息块的布局
  /// 仍保留原标题栏身份与关注入口。
  final bool showRoomIdentity;
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Theme.of(context).colorScheme.surface,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 0,
      title: showRoomIdentity
          ? _buildTitle(context)
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                i18n('live_room_title'),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurface),
              ),
            ),
      actions: [
        if (showRoomIdentity) _buildFavoriteButton(),
        _buildRecordButton(),
        LivePlayMenuButton(controller: controller),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildTitle(BuildContext context) {
    return Row(
      children: [
        Obx(() {
          final detail = controller.state.value.room.detail;
          final colors = Theme.of(context).colorScheme;
          return Container(
            padding: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colors.primary.withValues(alpha: 0.45), width: 1),
            ),
            child: CommonAvatar(avatarUrl: detail?.avatar, radius: 15, fallbackName: detail?.nick),
          );
        }),
        const SizedBox(width: 8),
        Expanded(
          child: Obx(() {
            final detail = controller.state.value.room.detail;
            if (detail == null) {
              return const SizedBox.shrink();
            }
            final platform = detail.platform ?? '';
            final area = detail.area;
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  detail.nick ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  area == null || area.isEmpty
                      ? platformDisplayName(platform)
                      : '${platformDisplayName(platform)} / $area',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            );
          }),
        ),
      ],
    );
  }

  Widget _buildFavoriteButton() {
    return Obx(() {
      final roomState = controller.state.value.room;
      final detail = roomState.detail;
      if (detail == null) {
        return const SizedBox.shrink();
      }
      final awaitingCanonicalIdentity =
          roomState.isLoading && (detail.nick?.trim().isEmpty ?? true) && (detail.title?.trim().isEmpty ?? true);
      if (awaitingCanonicalIdentity) {
        return const SizedBox(
          width: 47,
          child: Center(child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(left: 2, right: 5),
        child: FavoriteFloatingButton(
          key: ValueKey('${detail.platform}:${detail.roomId}'),
          room: detail,
          compact: compactHeader,
        ),
      );
    });
  }

  Widget _buildRecordButton() {
    return Obx(() {
      final room = controller.state.value.room.detail;
      return RecordActionButton(
        room: room,
        recorderController: controller.recorderController,
        onOpenRecordCenter: controller.openRecordCenter,
        compactHeader: compactHeader,
      );
    });
  }
}
