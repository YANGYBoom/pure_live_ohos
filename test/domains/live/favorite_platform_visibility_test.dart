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

  test('一键置顶把平台移到最前面，其余顺序不变', () {
    expect(movePlatformIdToTop(<String>['douyu', 'huya', 'bilibili'], 'bilibili'), <String>['bilibili', 'douyu', 'huya']);
    expect(movePlatformIdToTop(<String>['douyu', 'huya'], 'douyu'), <String>['douyu', 'huya']);
    expect(movePlatformIdToTop(<String>['douyu', 'huya'], 'missing'), <String>['douyu', 'huya']);
  });
}
