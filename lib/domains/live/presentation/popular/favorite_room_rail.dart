import 'package:flutter/material.dart';
import 'package:pure_live/core/models/live_room.dart';
import 'package:pure_live/core/widgets/common_avatar.dart';

/// Keep the user's saved order and never expose disabled platforms.
List<LiveRoom> selectFavoriteRailRooms(Iterable<LiveRoom> rooms, Iterable<String> shownPlatforms, String platform) {
  final shown = shownPlatforms.map((id) => id.trim().toLowerCase()).toSet();
  final selected = platform.trim().toLowerCase();
  if (!shown.contains(selected)) return const [];
  return rooms.where((room) => room.normalizedPlatformId == selected).take(12).toList(growable: false);
}

/// The parent page supplies vertical scrolling, so this composition must shrink-wrap.
class FavoriteRailEmptyState extends StatelessWidget {
  const FavoriteRailEmptyState({super.key, required this.rail, required this.status});

  final Widget rail;
  final Widget status;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [rail, status]);
}

/// Saved rooms only: this rail does not infer a current live status.
class FavoriteRoomRail extends StatelessWidget {
  const FavoriteRoomRail({super.key, required this.rooms, required this.title, required this.onRoomTap});

  final List<LiveRoom> rooms;
  final String title;
  final ValueChanged<LiveRoom> onRoomTap;

  @override
  Widget build(BuildContext context) {
    if (rooms.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final style = theme.textTheme.labelMedium;
    final labelHeight = MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 12) * (style?.height ?? 1.4);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SizedBox(
            height: 56 + labelHeight + 14,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: rooms.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final room = rooms[index];
                final nick = room.nick?.trim() ?? '';
                final roomTitle = room.title?.trim() ?? '';
                final name = nick.isNotEmpty ? nick : (roomTitle.isNotEmpty ? roomTitle : (room.roomId ?? ''));
                return SizedBox(
                  width: 72,
                  child: Semantics(
                    label: name,
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => onRoomTap(room),
                      child: ExcludeSemantics(
                        child: Column(
                          children: [
                            CommonAvatar(avatarUrl: room.avatar, radius: 28, fallbackName: name),
                            const SizedBox(height: 6),
                            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
