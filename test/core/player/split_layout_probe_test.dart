import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_core/screenshot/player_screenshot.dart';
import 'package:media_core/screenshot/screenshot_format.dart';
import 'package:pure_live/core/player/presentation/split_layout_detector.dart';
import 'package:pure_live/core/player/presentation/split_layout_probe.dart';

/// 取帧探测的失败路径。
///
/// 这里测的不是「识别得准不准」（那是 split_layout_detector_test.dart 的活），
/// 而是「取不到帧的时候会不会炸」。这条链路要跨三个平台、两种取帧路由，
/// 每一种失败都必须落成一个状态值，而不是一个未捕获异常 —— 它跑在进房后的
/// `onPlaying` 回调里，抛出去会跟着播放状态机一起抖。
///
/// ## 箭头闭包的坑（写这些用例时踩到的真问题）
///
/// 直接写 `capture: () async => throw StateError(...)` 或
/// `capture: () async => PlayerScreenshot(...)` 都会失败，报
/// `detail == 'capture: _TypeError'`，真实的 `StateError` 被吞掉。
///
/// 原因是推断：这两种箭头体推断出来的运行时函数类型分别是
/// `Future<Never>` 和 `Future<PlayerScreenshot>` —— **非可空**，
/// 与字段声明的 `Future<PlayerScreenshot?>` 不是同一个类型。Dart 在**调用**处
/// 插的类型检查于是抛 `_TypeError`，业务异常根本没机会被 catch 拿到。
///
/// 所以下面每条用例都用局部函数显式标注返回类型。生产代码不受影响：它里面有
/// `return null` 那条分支，推断出来本来就是可空类型。
void main() {
  const SplitLayoutDetector detector = SplitLayoutDetector();

  group('取帧失败 → 状态化，不抛异常', () {
    test('取帧返回 null：undecodable', () async {
      Future<PlayerScreenshot?> capture() async => null;
      final result = await SplitLayoutProbe(capture: capture).run();
      expect(result.status, SplitProbeStatus.undecodable);
      expect(result.layout, isNull);
      expect(result.isSplit, isFalse);
      expect(result.detail, 'no bytes');
    });

    test('取帧返回空字节：同样是 undecodable', () async {
      Future<PlayerScreenshot?> capture() async =>
          PlayerScreenshot(bytes: Uint8List(0), format: ScreenshotFormat.png);
      final result = await SplitLayoutProbe(capture: capture).run();
      expect(result.status, SplitProbeStatus.undecodable);
    });

    test('取帧抛异常：failed，且异常不外泄', () async {
      Future<PlayerScreenshot?> capture() async => throw StateError('engine gone');
      final result = await SplitLayoutProbe(capture: capture).run();
      // 关键：这里没有 expect(throws...)。run() 的契约是不抛。
      expect(result.status, SplitProbeStatus.failed);
      expect(
        result.detail,
        contains('StateError'),
        reason: '真实异常类型必须活下来，不能被类型转换盖成 _TypeError',
      );
    });

    test('字节不是图片：解码失败 → failed，不是崩溃', () async {
      Future<PlayerScreenshot?> capture() async =>
          PlayerScreenshot(bytes: Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6, 7, 8]), format: ScreenshotFormat.png);
      final result = await SplitLayoutProbe(capture: capture).run();
      // 引擎报的格式和实际字节不一致是真会发生的（有的后端把裸帧当 png 报）。
      expect(result.status, SplitProbeStatus.failed);
      expect(result.detail, contains('decode'));
    });

    test('取帧超时：当成 null 处理，不挂住进房流程', () async {
      Future<PlayerScreenshot?> capture() => Future<PlayerScreenshot?>.delayed(
        const Duration(seconds: 30),
        () => null,
      );
      // 内部超时是 4 秒，所以这条要跑 4 秒左右。重点是「会返回」，
      // 不是「多快返回」。
      final result = await SplitLayoutProbe(capture: capture).run();
      expect(result.status, SplitProbeStatus.undecodable);
    }, timeout: const Timeout(Duration(seconds: 30)));
  });

  group('探测结果的状态语义', () {
    test('idle 是「还没跑」：不算多人也不算失败', () {
      const result = SplitProbeResult.idle();
      expect(result.status, SplitProbeStatus.idle);
      expect(result.isPending, isTrue);
      expect(result.isSplit, isFalse);
    });

    test('single 是「确认单人」：和 idle 必须能分开', () {
      // 这两个状态在界面上看起来一样（都不显示按钮），但语义完全不同：
      // idle 是「还不知道」，single 是「数过了，就一个人」。
      const idle = SplitProbeResult.idle();
      const single = SplitProbeResult.single(width: 480, height: 270);
      expect(idle.isPending, isTrue);
      expect(single.isPending, isFalse);
      expect(single.status, SplitProbeStatus.single);
    });

    test('split 携带的 layout 可直接用，尺寸一并记下', () {
      final layout = detector.detect(_twoCellFrame(), width: 320, height: 180);
      expect(layout, isNotNull);
      final result = SplitProbeResult.split(layout!, width: 320, height: 180);
      expect(result.isSplit, isTrue);
      expect(result.layout!.cellCount, 2);
      expect(result.width, 320);
      expect(result.height, 180);
      // 默认路由是引擎帧：没有黑边，坐标就是画面坐标。
      expect(result.source?.isEngine, isTrue);
    });

    test('failed 与 undecodable 都带原因，便于日志定位', () {
      expect(const SplitProbeResult.failed('capture: TimeoutException').detail, contains('TimeoutException'));
      expect(const SplitProbeResult.undecodable('codec returned no pixels').detail, isNotNull);
    });
  });

  group('探测器的可调参数', () {
    test('maxAnalysisWidth 只影响分析分辨率，不改变判据', () {
      // 同一个布局、不同分析分辨率都该认出 2 格。分隔带按比例缩放，判据里
      // 全部是比例（maxSeamShare / minCellShare）而不是像素数，所以缩放安全。
      final layout = detector.detect(_twoCellFrame(), width: 320, height: 180);
      expect(layout!.cellCount, 2);

      final half = detector.detect(_twoCellFrame(width: 160, height: 90), width: 160, height: 90);
      // 160×90 时 8px 隔带只剩 4px，仍在 minSeamPixels 之上。
      expect(half?.cellCount, 2);
    });
  });

  group('坐标重映射：表面帧的黑边不能带进裁剪矩形', () {
    test('引擎帧原样使用：坐标就是画面坐标', () {
      final layout = detector.detect(_twoCellFrame(), width: 320, height: 180)!;
      final result = SplitProbeResult.split(layout, width: 320, height: 180);
      expect(result.source?.isEngine, isTrue);
      expect(result.layout!.cells.first.left, layout.cells.first.left);
      expect(result.layout!.cells.last.right, closeTo(1.0, 0.01));
    });

    test('表面帧的格子被搬进画面本体坐标', () {
      // 模拟一块 16:9 截图里放了 4:3 的画面：左右各 12.5% 黑边。
      final layout = detector.detect(_twoCellFrame(), width: 320, height: 180)!;
      final rebased = rebaseSplitLayout(layout, left: 0.125, right: 0.125);
      expect(rebased.cells.first.left, closeTo(0, 1e-9));
      expect(rebased.cells.first.left + rebased.cells.first.width, lessThan(0.5));
      expect(rebased.cells.last.left + rebased.cells.last.width, closeTo(1, 1e-9));
      // 上下没有黑边，纵向坐标不该被动。
      expect(rebased.cells.first.top, layout.cells.first.top);
      expect(rebased.cells.first.height, layout.cells.first.height);
    });

    test('重映射后每格都仍是合法裁剪矩形', () {
      // 这是「先算两条边、再由边推宽度」的原因：各自独立换算会让贴边的右格
      // 变成 right=1.0031，SplitRegion.isValid 判假，裁剪静默失效。
      final layout = detector.detect(_twoCellFrame(), width: 320, height: 180)!;
      for (final insets in <List<double>>[
        <double>[0.125, 0.125, 0, 0],
        <double>[0, 0, 0.2, 0.2],
        <double>[0.1, 0.1, 0.1, 0.1],
      ]) {
        final rebased = rebaseSplitLayout(
          layout,
          left: insets[0],
          top: insets[2],
          right: insets[1],
          bottom: insets[3],
        );
        for (final cell in rebased.cells) {
          expect(cell.left, greaterThanOrEqualTo(0));
          expect(cell.top, greaterThanOrEqualTo(0));
          expect(cell.left + cell.width, lessThanOrEqualTo(1.0001), reason: 'insets=$insets cell=$cell');
          expect(cell.top + cell.height, lessThanOrEqualTo(1.0001), reason: 'insets=$insets cell=$cell');
          expect(cell.width, greaterThan(0));
          expect(cell.height, greaterThan(0));
        }
      }
    });

    test('无黑边时返回原对象，不引入浮点抖动', () {
      // 恒等重映射里每格都过一遍 (x-0)/1，会产生 1e-17 级误差，
      // 让 SplitRegion 的 == 在应该相等的时候判不等。所以必须返回原对象。
      final layout = detector.detect(_twoCellFrame(), width: 320, height: 180)!;
      final same = rebaseSplitLayout(layout);
      expect(identical(same, layout), isTrue);
    });
  });
}

/// 320×180（或按比例缩小的）左右两格画面，中间是一道黑隔带。
Uint8List _twoCellFrame({int width = 320, int height = 180}) {
  final data = Uint8List(width * height * 4);
  final int seamStart = (width * 0.4875).round();
  final int seamEnd = (width * 0.5125).round();
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final int value = (x >= seamStart && x < seamEnd)
          ? 0
          : ((x < seamStart ? 60 : 150) + _grain(x, y)).clamp(0, 255).toInt();
      final int offset = (y * width + x) * 4;
      data[offset] = value;
      data[offset + 1] = value;
      data[offset + 2] = value;
      data[offset + 3] = 255;
    }
  }
  return data;
}

int _grain(int x, int y) => (x * 7 + y * 11) % 80 - 40;