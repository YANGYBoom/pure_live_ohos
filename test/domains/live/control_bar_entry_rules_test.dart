import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/core/player/presentation/danmaku/player_danmaku_actions.dart';
import 'package:pure_live/domains/live/presentation/playback/states/ui_state.dart';
import 'package:pure_live/domains/live/presentation/playback/widgets/video_player/video_controller_panel.dart';
import 'package:pure_live/domains/live/presentation/widgets/pk_badge.dart';

/// 控制条两个按钮的显隐规则。
///
/// 用户提的两条：
/// 1. 「只看一位」按钮只在多主播画面里显示；
/// 2. 画幅比例按钮只在横屏出现，竖屏隐藏。
///
/// 第 1 条判断依据改过一次：最早按平台 `isPk` 字段，后来改成「进房时看画面
/// 里有几个人」。这一版的规则只认两个本地事实 —— 画面里认出格子了，或者用户
/// 已经手动裁过 —— 平台字段完全不参与。原因写在 [shouldShowSplitRegionEntry]
/// 的注释里：只有 B 站填那个字段，按它判断等于在虎牙、斗鱼上关掉这个功能。
void main() {
  group('「只看一位」按钮 · 按画面认出的格数判断', () {
    test('认出两格以上：显示', () {
      expect(shouldShowSplitRegionEntry(hasDetectedSplit: true), isTrue);
    });

    test('确认单人画面：隐藏', () {
      expect(shouldShowSplitRegionEntry(hasDetectedSplit: false), isFalse);
    });

    test('手动裁过但画面已回到单人：仍然显示', () {
      // 用户裁进单人画面后，画面本身只剩一格，识别不出分屏了。这时候必须留
      // 退出入口 —— 否则用户被锁在一个裁过的视角里，只能退出直播间才能恢复。
      expect(
        shouldShowSplitRegionEntry(hasDetectedSplit: false, hasManualRegion: true),
        isTrue,
        reason: '裁剪生效时入口不能消失，否则没有退路',
      );
    });

    test('识别中（既没结果也没手动）：隐藏', () {
      // 探测还在跑的那一两百毫秒里按钮不出现。宁可晚一点点出现，也不要在
      // 单人房上闪一下 —— 闪一下比不出现更让人以为点错了。
      expect(shouldShowSplitRegionEntry(), isFalse);
    });

    test('参数全部取反一样成立：这条规则不依赖平台数据', () {
      // 两个输入都只有 true/false，没有「平台没说」这个第三态。表驱动跑完
      // 四种组合，确认没有隐藏的第三态漏网。
      final cases = <List<bool>, bool>{
        <bool>[false, false]: false,
        <bool>[true, false]: true,
        <bool>[false, true]: true,
        <bool>[true, true]: true,
      };
      cases.forEach((List<bool> input, bool expected) {
        expect(
          shouldShowSplitRegionEntry(hasDetectedSplit: input[0], hasManualRegion: input[1]),
          expected,
          reason: 'split=${input[0]} manual=${input[1]}',
        );
      });
    });
  });

  group('画幅比例按钮 · 横屏才显示', () {
    test('手机横屏：显示', () {
      expect(shouldShowVideoFitAction(852, 393), isTrue);
    });

    test('手机竖屏：隐藏', () {
      expect(shouldShowVideoFitAction(393, 852), isFalse);
    });

    test('桌面宽窗口：显示', () {
      expect(shouldShowVideoFitAction(1280, 800), isTrue);
    });

    test('拖动成竖长条的桌面窗口：隐藏', () {
      // 桌面端 MediaQuery.orientation 只反映设备朝向，窗口拖成竖条也不会变。
      // 这里用真实宽高比，所以拖窄了就跟着收。
      expect(shouldShowVideoFitAction(600, 900), isFalse);
    });

    test('正方形：隐藏', () {
      // 正方形既不是横屏也不是竖屏，按「只在横屏显示」的规则就该藏。
      // 这里单独列一条，是因为它容易被并进「退化输入一律显示」里 —— 但
      // 600×600 是**合法**尺寸，不是退化，不该享受容错待遇。
      expect(shouldShowVideoFitAction(600, 600), isFalse);
    });

    test('真退化输入（0 / NaN / Infinity）：宁可显示，不要凭空藏掉一个可用控件', () {
      // 这些值来自布局尚未完成的一帧，不是用户的真实意图。此时藏掉按钮
      // 会让用户在窗口拖拽过程中看到按钮忽隐忽现，不如先画出来。
      for (final size in <List<double>>[
        [0, 900],
        [900, 0],
        [double.nan, 900],
        [900, double.infinity],
        [double.nan, double.nan],
      ]) {
        expect(
          shouldShowVideoFitAction(size[0], size[1]),
          isTrue,
          reason: 'width=${size[0]} height=${size[1]}',
        );
      }
    });
  });

  group('顶栏标题 · 同一句话不能在一屏里印两遍', () {
    // 用户报的「这个标题重复了吧」有两层：
    // 1. 信息块里 title 和 introduction 是同一句话（已由
    //    isDuplicateRoomIntroduction 挡掉）；
    // 2. 控制条顶栏浮层印一遍标题，视频下方的信息块又印一遍。这一组盯的是第 2 层。
    //
    // 判据只有「这个模式下视频下面还有没有信息块」：有就交给信息块，没有
    // （视频独占屏幕）就由顶栏兜底。

    test('普通播放页：顶栏不印，标题交给下方的信息块', () {
      expect(
        shouldShowRoomTitleInTopBar(VideoMode.normal),
        isFalse,
        reason: 'normal 模式下 LivePlayRoomInfo 已经在画标题，顶栏再印就是重复',
      );
    });

    test('窗口全屏 / 系统全屏 / 竖屏全屏：顶栏必须印', () {
      // 这三种模式视频独占屏幕，没有信息块。此时不印标题，用户全屏进去
      // 就不知道自己在看谁的房间。
      for (final VideoMode mode in <VideoMode>[
        VideoMode.widescreen,
        VideoMode.fullscreen,
        VideoMode.portraitFullscreen,
      ]) {
        expect(
          shouldShowRoomTitleInTopBar(mode),
          isTrue,
          reason: '$mode 没有信息块，顶栏是标题的唯一落点',
        );
      }
    });

    test('枚举新增模式时这条规则不能默认变成「重复」', () {
      // VideoMode 以后可能加档（例如画中画独立模式）。除了 normal 之外
      // 都没有信息块，必须印标题 —— 用穷举兜住这一点。
      for (final VideoMode mode in VideoMode.values) {
        expect(
          shouldShowRoomTitleInTopBar(mode),
          mode != VideoMode.normal,
          reason: '$mode 的判定与「有无信息块」不一致',
        );
      }
    });
  });
}