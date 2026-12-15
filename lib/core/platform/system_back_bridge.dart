import 'package:flutter/services.dart';
import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/perf/trace_log.dart';
import 'package:pure_live/core/platform/platform_utils.dart';
import 'package:pure_live/domains/live/domain/global_player_service.dart';
import 'package:pure_live/domains/live/presentation/playback/controllers/live_play_controller.dart';
import 'package:pure_live/domains/live/presentation/playback/states/ui_state.dart';

/// 鸿蒙系统返回键的 Dart 端。
///
/// 原生 `Index.onBackPress()` 不再吞掉返回键，而是通过
/// `pure_live/system_back` 原样转给这里，由这里决定语义：
///
/// 1. 播放页处于全屏 / 小窗 / 竖屏全屏 → 先退出该展示态，页面不退出；
/// 2. 有对话框、底部弹层 → 关掉它；
/// 3. 注册了页面级返回处理的模块（如站点浏览）→ 交给它，例如退网页历史；
/// 4. 还有可 pop 的路由 → pop（走 Navigator，`LiveRouteObserver.didPop`
///    才会执行收尾，首页底栏才会恢复）；
/// 5. 已经在首页 → 退出应用。
///
/// 之前没有这层：返回键在 ArkUI 里被吞成 `eventHub.emit` 的无人监听事件，
/// 引擎自己的 popRoute 又会直接弹掉直播间路由 —— 全屏状态不退、底栏状态也
/// 收不回来。
class SystemBackBridge {
  SystemBackBridge._();

  static const MethodChannel _channel = MethodChannel('pure_live/system_back');

  static bool _attached = false;

  /// 页面级返回处理。内嵌在首页里的模块（如站点浏览）不占路由，
  /// 系统返回必须先交给它们，否则会直接越过页面去退应用。
  static final List<Future<bool> Function()> _handlers = [];

  static void addHandler(Future<bool> Function() handler) {
    if (!_handlers.contains(handler)) _handlers.add(handler);
  }

  static void removeHandler(Future<bool> Function() handler) => _handlers.remove(handler);

  static void attach() {
    if (!PlatformUtils.isOhos || _attached) return;
    _attached = true;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method != 'onBack') return null;
      await handle();
      return null;
    });
  }

  /// 处理一次返回键。公开给测试与其它平台复用。
  static Future<void> handle() async {
    plTrace('[back] handle route=${Get.currentRoute}');

    // 1. 播放页的展示态优先。全屏时返回 = 退出全屏，而不是离开直播间。
    if (_isLivePlayRoute(Get.currentRoute) && Get.isRegistered<LivePlayController>()) {
      final controller = Get.find<LivePlayController>();
      final player = GlobalPlayerService.instance.player;
      final bool presentationActive =
          player.isInPip.value ||
          player.isSystemFullscreen.value ||
          player.isWindowFullscreen.value ||
          controller.state.value.ui.screenMode != VideoMode.normal;
      plTrace(
        '[back] fullscreen=${player.isSystemFullscreen.value} window=${player.isWindowFullscreen.value} '
        'mode=${controller.state.value.ui.screenMode} pip=${player.isInPip.value}',
      );
      if (presentationActive) {
        await controller.exitPresentationForSystemBack();
        return;
      }
    }

    // 2. 弹出层（对话框 / 底部弹层 / 菜单）先关掉。
    if (Get.isDialogOpen == true || Get.isBottomSheetOpen == true) {
      plTrace('[back] dismiss overlay');
      Get.back();
      return;
    }

    // 3. 页面自己的返回语义（内嵌模块不占路由，必须在 pop 之前处理）。
    for (final handler in List<Future<bool> Function()>.of(_handlers).reversed) {
      if (await handler()) return;
    }

    // 4. 还有页面就 pop —— 必须走 Navigator，RouteObserver 才会收到 didPop。
    final navigator = Get.key.currentState;
    if (navigator != null && navigator.canPop()) {
      plTrace('[back] pop route');
      await navigator.maybePop();
      return;
    }

    // 5. 首页：返回键退出应用。
    plTrace('[back] exit app');
    await SystemNavigator.pop();
  }

  static bool _isLivePlayRoute(String route) {
    final name = route.split('?').first;
    return name == RoutePath.kLivePlay;
  }
}
