import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/core/models/live_room.dart';
import 'package:pure_live/domains/live/presentation/favorite/favorite_controller.dart';
import 'package:pure_live/domains/live/presentation/hot_areas/hot_areas_controller.dart';

LiveRoom _room(String platform, String id) => LiveRoom(roomId: id, platform: platform, title: id);

void main() {
  test('平台显示里关掉的平台，其关注直播间不再展示', () {
    final Set<String> shown = favoriteShownPlatformIds(<String>[' Douyu ', 'huya']);
    expect(isFavoriteRoomPlatformShown(_room('douyu', '1'), shown), isTrue);
    expect(isFavoriteRoomPlatformShown(_room('HUYA', '2'), shown), isTrue);
    expect(isFavoriteRoomPlatformShown(_room('bilibili', '3'), shown), isFalse);
    // 平台字段缺失时不做隐藏，避免误伤历史数据。
    expect(isFavoriteRoomPlatformShown(_room('', '4'), shown), isTrue);
  });

  test('重新打开平台后，该平台的关注直播间恢复展示', () {
    final LiveRoom room = _room('bilibili', '3');
    expect(isFavoriteRoomPlatformShown(room, favoriteShownPlatformIds(<String>['douyu'])), isFalse);
    expect(isFavoriteRoomPlatformShown(room, favoriteShownPlatformIds(<String>['douyu', 'bilibili'])), isTrue);
  });

  test('已关显示平台的房间在合并页与相邻平台页都被过滤', () {
    final List<LiveRoom> rooms = <LiveRoom>[_room('douyu', '1'), _room('bilibili', '2'), _room('angel_stripchat', '3')];
    final List<String> shown = <String>['douyu', 'angel_stripchat'];
    expect(roomsOnShownPlatforms(rooms, shown).map((room) => room.roomId).toList(), <String>['1', '3']);
    expect(roomsOnShownPlatforms(rooms, shown).where((room) => room.normalizedPlatformId == 'bilibili'), isEmpty);
  });

  test('关注平台栏只包含已显示平台，空的「全部」页仍然存在', () {
    final List<LiveRoom> rooms = <LiveRoom>[_room('douyu', '1'), _room('bilibili', '2')];
    expect(favoriteSiteIdsForRooms(rooms, <String>['douyu']), <String>{'douyu'});
    expect(favoriteSiteIdsForRooms(rooms, <String>['douyu', 'bilibili']), <String>{'douyu', 'bilibili'});
  });

  test('启动校验只跑显示中的平台，未显示的平台留到重新打开后再验', () {
    final List<LiveRoom> rooms = <LiveRoom>[_room('douyu', '1'), _room('bilibili', '2'), _room('angel_stripchat', '3')];
    expect(
      favoriteStartupRefreshRooms(rooms, <String>['douyu', 'bilibili']).map((room) => room.roomId).toList(),
      <String>['1', '2'],
    );
    expect(
      favoriteStartupRefreshRooms(rooms, <String>[
        'douyu',
        'bilibili',
      ], selectedPlatformId: 'bilibili').map((room) => room.roomId).toList(),
      <String>['2'],
    );
  });

  test('一键置顶把平台移到最前面，其余顺序不变', () {
    expect(movePlatformIdToTop(<String>['douyu', 'huya', 'bilibili'], 'bilibili'), <String>[
      'bilibili',
      'douyu',
      'huya',
    ]);
    expect(movePlatformIdToTop(<String>['douyu', 'huya'], 'douyu'), <String>['douyu', 'huya']);
    expect(movePlatformIdToTop(<String>['douyu', 'huya'], 'missing'), <String>['douyu', 'huya']);
  });
}
