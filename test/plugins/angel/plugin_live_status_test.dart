import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/core/models/live_area.dart';
import 'package:pure_live/core/models/live_room.dart';
import 'package:pure_live/plugins/angel/site/plugin_live_site.dart';

AngelPluginLiveSite _siteWith(Future<String> Function(String function, Map<String, Object?> payload) invoker) {
  return AngelPluginLiveSite(siteId: 'angel_xiaoxinxin', displayName: '小心心直播', invoker: invoker);
}

LiveRoom _room(String roomId) => LiveRoom(roomId: roomId, platform: 'angel_xiaoxinxin');

String _detail(String liveState) => jsonEncode(<String, Object?>{
  'roomId': 'xxx_1_2',
  'userId': '2',
  'userName': '主播',
  'roomTitle': '标题',
  'liveState': liveState,
});

void main() {
  test('插件返回 liveState=1 时刷新后为在播', () async {
    final site = _siteWith((String function, Map<String, Object?> payload) async {
      expect(function, 'getRoomDetail');
      return _detail('1');
    });

    final refreshed = await site.getRoomDetailForRefresh(_room('xxx_1_2'));
    expect(refreshed.liveStatus, LiveStatus.live);
  });

  test('插件返回 liveState=3 时刷新后为未开播（小心心的下播状态）', () async {
    final site = _siteWith((String function, Map<String, Object?> payload) async => _detail('3'));

    final refreshed = await site.getRoomDetailForRefresh(_room('xxx_1_2'));
    expect(refreshed.liveStatus, LiveStatus.offline);
  });

  test('列表里 liveState=3 的房间也按未开播处理', () async {
    final site = _siteWith((String function, Map<String, Object?> payload) async {
      expect(function, 'getRooms');
      return jsonEncode(<Object?>[
        <String, Object?>{'roomId': 'xxx_1_2', 'userId': '2', 'liveState': '1'},
        <String, Object?>{'roomId': 'xxx_3_4', 'userId': '4', 'liveState': '3'},
      ]);
    });

    final rooms = await site.getCategoryRooms(LiveArea(platform: 'angel_xiaoxinxin', areaId: 'hot', areaType: ''));
    expect(rooms.map((LiveRoom r) => r.liveStatus).toList(), <LiveStatus>[LiveStatus.live, LiveStatus.offline]);
  });
}
