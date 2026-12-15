import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// 把只能网页播的直播间内嵌在播放页里。
///
/// 小心心这类平台只有自建 RTC 播放器，接口不给媒体地址；跳到站点页面去看会丢掉
/// 播放页上下文（返回后还停在网页上）。这里直接在视频区域跑一个 WebView，
/// 页面自带的播放遮罩、退出网页都跟着播放页一起生死。
class WebPlaybackView extends StatefulWidget {
  const WebPlaybackView({super.key, required this.url});

  final String url;

  @override
  State<WebPlaybackView> createState() => _WebPlaybackViewState();
}

class _WebPlaybackViewState extends State<WebPlaybackView> {
  InAppWebViewController? _webView;
  Timer? _autoplayRetry;
  int _autoplayAttempts = 0;

  @override
  void dispose() {
    _autoplayRetry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InAppWebView(
      key: ValueKey<String>('web-playback-${widget.url}'),
      initialUrlRequest: URLRequest(url: WebUri(widget.url)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        // 网页直播默认要用户先点一下才出声。放开这个限制，让页面自己起播，
        // 不必让用户在内嵌页面里再点一次播放。
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        transparentBackground: false,
        supportZoom: false,
        disableHorizontalScroll: true,
        verticalScrollBarEnabled: false,
        horizontalScrollBarEnabled: false,
      ),
      onWebViewCreated: (controller) => _webView = controller,
      onLoadStop: (controller, _) {
        unawaited(_startPlayback(controller));
        _scheduleRetry();
      },
    );
  }

  /// 起播脚本执行得比页面挂载早是常态（框架要等自己的 JS 加载完），
  /// 所以按固定间隔再试几次，直到页面真的开始播。
  void _scheduleRetry() {
    _autoplayRetry?.cancel();
    _autoplayAttempts = 0;
    _autoplayRetry = Timer.periodic(const Duration(milliseconds: 1500), (Timer timer) {
      final InAppWebViewController? controller = _webView;
      if (!mounted || controller == null || _autoplayAttempts >= 20) {
        timer.cancel();
        return;
      }
      _autoplayAttempts += 1;
      unawaited(_startPlayback(controller));
    });
  }

  /// 起播：先放开页面里 `<video>` 的 `play()`，再直接调用页面自己的「开始观看」
  /// 处理函数（`coverEvent`），最后才退回到在画面中央补一次点击。
  Future<void> _startPlayback(InAppWebViewController controller) async {
    try {
      final Object? result = await controller.evaluateJavascript(source: _autoplayScript);
      // 已经进房（或在播）就把重试停掉：语音房没有 <video>，再多点几次只会
      // 让网页重复进房，最后自己断线跳回首页。
      if (result is String && (result == 'cover' || result == 'waiting' || result == 'playing')) {
        _autoplayRetry?.cancel();
      }
    } on Object catch (error) {
      developer.log('web playback autoplay skipped', error: error);
    }
  }
}

/// 自动起播脚本，返回值用来判断走到哪一步（诊断用：cover / video / tap / none）。
///
/// 这个网页把「进入房间并起播」绑在自身组件的方法上（`coverEvent()`），
/// 单纯派发点击事件并不可靠：Vue 的绑定、touch 与 click 的差异都会让合成事件
/// 落空。所以优先直接调用页面自己的处理函数，其次才在画面中央补一次点击。
const String _autoplayScript = r'''
(function () {
  // 网页底部的「说点什么…」输入框和礼物按钮在纯观看场景里只会挡住画面/误触，
  // 整条 tag_box 一起隐藏（两者是同一个横向条）。
  if (!document.getElementById('pure-live-clean')) {
    var style = document.createElement('style');
    style.id = 'pure-live-clean';
    style.textContent = '.tag_box{display:none!important;}';
    (document.head || document.documentElement).appendChild(style);
  }
  function videos() {
    return document.querySelectorAll('video');
  }
  function anyPlaying() {
    var list = videos();
    for (var i = 0; i < list.length; i++) {
      if (!list[i].paused && list[i].readyState > 2) return true;
    }
    return false;
  }
  function resume() {
    var list = videos();
    for (var i = 0; i < list.length; i++) {
      if (!list[i].paused) continue;
      try {
        var result = list[i].play();
        if (result && result.catch) result.catch(function () {});
      } catch (error) {}
    }
  }
  function findPageHandler() {
    var nodes = [document.querySelector('.livebox'), document.querySelector('#app'), document.body];
    for (var i = 0; i < nodes.length; i++) {
      var instance = nodes[i] && nodes[i].__vueParentComponent;
      var depth = 0;
      while (instance && depth < 12) {
        var proxy = instance.proxy;
        if (proxy && typeof proxy.coverEvent === 'function') return proxy;
        instance = instance.parent;
        depth += 1;
      }
    }
    return null;
  }
  function tapAt(x, y) {
    var node = document.elementFromPoint(x, y);
    if (!node) return;
    var base = {
      bubbles: true,
      cancelable: true,
      view: window,
      clientX: x,
      clientY: y,
      screenX: x,
      screenY: y
    };
    try {
      var touch = new Touch({ identifier: 1, target: node, clientX: x, clientY: y, screenX: x, screenY: y });
      var touchBase = { bubbles: true, cancelable: true, targetTouches: [touch], changedTouches: [touch] };
      node.dispatchEvent(new TouchEvent('touchstart', Object.assign({ touches: [touch] }, touchBase)));
      node.dispatchEvent(new TouchEvent('touchend', Object.assign({ touches: [] }, touchBase)));
    } catch (error) {}
    try {
      node.dispatchEvent(new PointerEvent('pointerdown', base));
      node.dispatchEvent(new PointerEvent('pointerup', base));
      node.dispatchEvent(new MouseEvent('mousedown', base));
      node.dispatchEvent(new MouseEvent('mouseup', base));
      node.dispatchEvent(new MouseEvent('click', base));
    } catch (error) {}
  }
  if (anyPlaying()) return 'playing';
  resume();
  var handler = findPageHandler();
  if (!handler) {
    if (!window.innerWidth) return 'none';
    tapAt(window.innerWidth / 2, window.innerHeight * 0.5);
    return 'tap';
  }
  // 已经点过了：语音房没有 <video>，不能靠 anyPlaying 判断成功，
  // 更不能反复触发（重复进房会让页面自己断线并跳回首页）。
  if (handler.isCover === false) return 'waiting';
  // 等页面把房间数据取回来再点，和真人进房后的点击时序一致。
  if (!handler.liveInfo || !handler.liveInfo.status) return 'not-ready';
  try {
    handler.coverEvent();
    return 'cover';
  } catch (error) {
    return 'cover-err';
  }
})();
''';
