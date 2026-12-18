import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/core/player/core/portrait_stream_support.dart';
import 'package:pure_live/domains/live/presentation/playback/widgets/layout/live_play_content.dart';

/// 播放详情页结构回归。
///
/// 用户报的两个问题都落在这里：
/// 1. 花椒这类竖屏源以前在视频下方有一条可拖拽的弹幕面板，和虎牙的详情页
///    完全不像；
/// 2. 网页播放（小心心）以前直接整屏铺网页，没有信息块、控制行和弹幕列表。
///
/// 这两条都必须靠结构断言盯死：只看「能播」是看不出差别的。
const Key _videoKey = Key('probe-video');
const Key _infoKey = Key('probe-info');
const Key _controlsKey = Key('probe-controls');
const Key _danmakuKey = Key('probe-danmaku');

void _useViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Widget _page({
  required bool isPortraitSource,
  required double sourceAspectRatio,
  bool expandVideo = false,
  PortraitLayoutMode mode = PortraitLayoutMode.balanced,
  bool showInfo = true,
}) {
  return MaterialApp(
    home: Scaffold(
      body: LivePlayNormalLayout(
        video: expandVideo
            ? const SizedBox.expand(key: _videoKey, child: ColoredBox(color: Color(0xFF101820)))
            : const AspectRatio(
                key: _videoKey,
                aspectRatio: 16 / 9,
                child: ColoredBox(color: Color(0xFF101820)),
              ),
        info: showInfo ? const SizedBox(key: _infoKey, height: 72) : null,
        resolution: const SizedBox(key: _controlsKey, height: 48),
        danmaku: const SizedBox.expand(key: _danmakuKey, child: ColoredBox(color: Color(0xFF1C2530))),
        isPortraitSource: isPortraitSource,
        sourceAspectRatio: sourceAspectRatio,
        portraitLayoutMode: mode,
      ),
    ),
  );
}

void main() {
  group('竖屏原生源（花椒这类）', () {
    testWidgets('页面里没有任何可拖拽的底部面板或拖拽手柄', (tester) async {
      _useViewport(tester, const Size(393, 852));
      await tester.pumpWidget(_page(isPortraitSource: true, sourceAspectRatio: 9 / 16));
      expect(tester.takeException(), isNull);

      // 这三个 Key 就是旧的可拖拽三档面板。它们必须一个都不剩 —— 只要还剩
      // 手柄，用户就还能把弹幕区拖到视频上面去。
      expect(find.byKey(const ValueKey('live-play-portrait-sheet')), findsNothing);
      expect(find.byKey(const ValueKey('live-play-portrait-sheet-handle')), findsNothing);
      expect(find.byKey(const ValueKey('live-play-portrait-sheet-scroll')), findsNothing);
      expect(find.byKey(const ValueKey('portrait-fullscreen-enter-hint')), findsNothing);
    });

    testWidgets('结构是视频区 → 信息块 → 控制行 → 弹幕列表，四段不重叠', (tester) async {
      _useViewport(tester, const Size(393, 852));
      await tester.pumpWidget(_page(isPortraitSource: true, sourceAspectRatio: 9 / 16));

      final video = tester.getRect(find.byKey(_videoKey));
      final info = tester.getRect(find.byKey(_infoKey));
      final controls = tester.getRect(find.byKey(_controlsKey));
      final danmaku = tester.getRect(find.byKey(_danmakuKey));

      expect(info.top, greaterThanOrEqualTo(video.bottom - 0.01));
      expect(controls.top, greaterThanOrEqualTo(info.bottom - 0.01));
      expect(danmaku.top, greaterThanOrEqualTo(controls.bottom - 0.01));
      expect(danmaku.height, greaterThan(0));
    });

    testWidgets('竖屏画面不被裁进 16:9 的横条里', (tester) async {
      _useViewport(tester, const Size(393, 852));
      await tester.pumpWidget(_page(isPortraitSource: true, sourceAspectRatio: 9 / 16));

      final video = tester.getSize(find.byKey(_videoKey));
      // 393 宽的 9:16 画面是 698 高；页面放不下时按比例收，但绝不能压回 221
      //（= 393/16*9）那种横条高度。
      expect(video.height, greaterThan(393 / (16 / 9)));
      expect(video.width, closeTo(393, 0.01));
    });
  });

  group('网页播放页结构与原生源一致', () {
    testWidgets('网页播放不是整屏：视频区、信息块、控制行、弹幕列表都在', (tester) async {
      _useViewport(tester, const Size(393, 852));
      // 网页播放的视频区是 16:9 的框（网页内容自己决定里面怎么排），
      // 但它只是页面的一段，不再占满整屏。
      await tester.pumpWidget(_page(isPortraitSource: false, sourceAspectRatio: 16 / 9));

      expect(find.byKey(_videoKey), findsOneWidget);
      expect(find.byKey(_infoKey), findsOneWidget);
      expect(find.byKey(_controlsKey), findsOneWidget);
      expect(find.byKey(_danmakuKey), findsOneWidget);

      final video = tester.getRect(find.byKey(_videoKey));
      final danmaku = tester.getRect(find.byKey(_danmakuKey));
      // 视频区不占满整页高度 —— 占满就意味着信息块和弹幕列表被挤走了。
      expect(video.height, lessThan(852 - 60));
      expect(danmaku.height, greaterThan(0));
    });

    testWidgets('信息块紧贴视频下方，不会掉到控制行下面', (tester) async {
      _useViewport(tester, const Size(393, 852));
      await tester.pumpWidget(_page(isPortraitSource: false, sourceAspectRatio: 16 / 9));

      final video = tester.getRect(find.byKey(_videoKey));
      final info = tester.getRect(find.byKey(_infoKey));
      final controls = tester.getRect(find.byKey(_controlsKey));
      expect(info.top, closeTo(video.bottom, 0.01));
      expect(controls.top, closeTo(info.bottom, 0.01));
    });
  });

  group('resolvePortraitStackVideoHeight', () {
    test('沉浸模式给画面更多高度，均衡模式给列表更多', () {
      double h(PortraitLayoutMode mode) => resolvePortraitStackVideoHeight(
        availableWidth: 393,
        availableHeight: 852,
        sourceAspectRatio: 9 / 16,
        mode: mode,
      );
      expect(h(PortraitLayoutMode.immersive), greaterThan(h(PortraitLayoutMode.balanced)));
    });

    test('再高的画面也留出弹幕保底高度', () {
      final height = resolvePortraitStackVideoHeight(
        availableWidth: 400,
        availableHeight: 700,
        sourceAspectRatio: 9 / 16,
        mode: PortraitLayoutMode.immersive,
        resolutionReserve: 56,
        minimumDanmakuHeight: 140,
      );
      // 700 - 56 - 140 = 504 是画面能用的上限。
      expect(height, lessThanOrEqualTo(504 + 0.01));
    });

    test('退化输入不返回 NaN，源比例未知时退回 16:9', () {
      expect(
        resolvePortraitStackVideoHeight(
          availableWidth: 393,
          availableHeight: 852,
          sourceAspectRatio: double.nan,
          mode: PortraitLayoutMode.balanced,
        ),
        closeTo(393 / (16 / 9), 0.01),
      );
      expect(
        resolvePortraitStackVideoHeight(
          availableWidth: 0,
          availableHeight: 852,
          sourceAspectRatio: 9 / 16,
          mode: PortraitLayoutMode.balanced,
        ),
        0,
      );
      expect(
        resolvePortraitStackVideoHeight(
          availableWidth: 393,
          availableHeight: 0,
          sourceAspectRatio: 9 / 16,
          mode: PortraitLayoutMode.balanced,
        ),
        393 / (9 / 16),
      );
    });
  });
}