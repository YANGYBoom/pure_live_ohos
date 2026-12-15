import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/core/models/live_room.dart';
import 'package:pure_live/core/source_check/source_check_result_store.dart';
import 'package:pure_live/features/source_check/source_check_controller.dart';
import 'package:pure_live/features/source_check/source_check_service.dart';

SourceCheckRoomResult _result({
  required bool playable,
  required SourceCheckReason reason,
  LiveStatus status = LiveStatus.live,
}) {
  return SourceCheckRoomResult(
    room: LiveRoom(roomId: '1', platform: 'fake', nick: 'nick'),
    platformName: 'Fake',
    status: status,
    playable: playable,
    reason: reason,
  );
}

void main() {
  test('可播放结果归到可播放分类', () {
    expect(
      sourceCheckCategoryOf(_result(playable: true, reason: SourceCheckReason.none)),
      SourceCheckCategory.playable,
    );
  });

  test('平台明确离线归到未开播', () {
    expect(
      sourceCheckCategoryOf(_result(playable: false, reason: SourceCheckReason.offline, status: LiveStatus.offline)),
      SourceCheckCategory.offline,
    );
  });

  test('回放、封禁、取流失败归到不可播放', () {
    for (final SourceCheckReason reason in <SourceCheckReason>[
      SourceCheckReason.replay,
      SourceCheckReason.banned,
      SourceCheckReason.noQuality,
      SourceCheckReason.noUrl,
      SourceCheckReason.probeFailed,
    ]) {
      expect(
        sourceCheckCategoryOf(_result(playable: false, reason: reason)),
        SourceCheckCategory.unplayable,
        reason: reason.name,
      );
    }
  });

  test('请求异常与超时归到错误', () {
    for (final SourceCheckReason reason in <SourceCheckReason>[SourceCheckReason.error, SourceCheckReason.timeout]) {
      expect(
        sourceCheckCategoryOf(_result(playable: false, reason: reason)),
        SourceCheckCategory.error,
        reason: reason.name,
      );
    }
  });

  test('平台未给出有效状态归到未知', () {
    expect(
      sourceCheckCategoryOf(_result(playable: false, reason: SourceCheckReason.unknown, status: LiveStatus.unknown)),
      SourceCheckCategory.unknown,
    );
  });
}
