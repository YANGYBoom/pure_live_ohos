import 'dart:async';
import 'dart:collection';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:pure_live/core/index.dart';
import 'package:url_launcher/url_launcher.dart';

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

  /// 网页当前处在哪一步，用来决定底部要不要给一条提示。
  /// 页面里的滑块验证浮层是「预加载 + 隐藏」的，只有真的显示出来才算被挡；
  /// 停在封面上则说明这一页要用户亲手点一下画面才会开始拉流。
  _WebHint _hint = _WebHint.none;

  @override
  void initState() {
    super.initState();
    // 仅 Debug 包开放 ArkWeb 远程调试，方便排查网页播放问题；Release 不开。
    if (kDebugMode) {
      unawaited(InAppWebViewController.setWebContentsDebuggingEnabled(true));
    }
  }

  @override
  void dispose() {
    _autoplayRetry?.cancel();
    final InAppWebViewController? controller = _webView;
    if (controller != null) {
      unawaited(() async {
        try {
          await controller.evaluateJavascript(source: 'window.__plStop && window.__plStop();');
        } on Object {
          // 页面已经销毁时 JS 上下文没了，定时器也跟着没了，忽略即可。
        }
      }());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        InAppWebView(
          key: ValueKey<String>('web-playback-${widget.url}'),
          initialUrlRequest: URLRequest(url: WebUri(widget.url)),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            // 网页端按 UA 做风控：系统 WebView 的默认 UA 会被判成可疑客户端，直接弹
            // 腾讯滑块验证（页面白得像没加载）。用小心的移动端 UA，和接口请求保持一致。
            userAgent:
                'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) '
                'AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148',
            // 网页直播默认要用户先点一下才出声。放开这个限制，让页面自己起播，
            // 不必让用户在内嵌页面里再点一次播放。
            mediaPlaybackRequiresUserGesture: false,
            allowsInlineMediaPlayback: true,
            transparentBackground: false,
            supportZoom: false,
            // 页面在播放前可能先出安全验证（滑动拼图要拖动、可能要滚动），
            // 禁滚动会让验证层直接看不见，看起来就是白屏。
            disableVerticalScroll: false,
            disableHorizontalScroll: false,
            verticalScrollBarEnabled: false,
            horizontalScrollBarEnabled: false,
            // 安全验证（腾讯滑块）依赖第三方域名下的脚本与本地存储，Cookie/存储被
            // 隔离时验证层会加载失败、只剩空白，所以这里显式放开跨站 Cookie 和存储。
            thirdPartyCookiesEnabled: true,
            sharedCookiesEnabled: true,
            domStorageEnabled: true,
            databaseEnabled: true,
          ),
          onWebViewCreated: (controller) {
            _webView = controller;
            controller.addJavaScriptHandler(
              handlerName: 'plWebState',
              callback: (List<dynamic> args) {
                if (!mounted || args.isEmpty) return null;
                final String state = '${args.first}';
                final _WebHint next = state == 'verify'
                    ? _WebHint.verify
                    : (state == 'cover' ? _WebHint.tapToPlay : _WebHint.none);
                if (next == _hint) return null;
                setState(() => _hint = next);
                // 停在封面或被验证挡住时，脚本里的合成点击都点不动页面（合成事件
                // 不算用户手势），再连打只是白耗电，直接停掉等用户亲手点。
                if (next == _WebHint.none) {
                  _scheduleRetry();
                } else {
                  _autoplayRetry?.cancel();
                }
                return null;
              },
            );
          },
          // 页面一加载就在网页内部自轮询「进房」，比等 Dart 侧 evaluateJavascript
          // 往返要早：组件挂载的那一刻就能点掉遮罩，少等 0.3~0.5 秒。
          initialUserScripts: UnmodifiableListView<UserScript>(<UserScript>[
            UserScript(
              source: _bootstrapScript,
              injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
              forMainFrameOnly: true,
            ),
          ]),
          onLoadStop: (controller, _) {
            unawaited(_startPlayback(controller));
            _scheduleRetry();
          },
        ),
        if (_hint != _WebHint.none) _buildHintBar(context),
      ],
    );
  }

  /// 底部提示条。只占一条，绝不覆盖画面：这一页的进度要靠用户点画面/拖滑块，
  /// 一旦被盖住就彻底没法操作，只能被赶去浏览器（这正是之前的毛病）。
  Widget _buildHintBar(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool verify = _hint == _WebHint.verify;
    return Positioned(
      left: 10,
      right: 10,
      bottom: 10,
      child: Material(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: [
              Icon(verify ? Icons.verified_user_outlined : Icons.touch_app_outlined, size: 18, color: Colors.white70),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  verify
                      ? i18nOr('web_room_verify_hint', '请在画面中拖动滑块完成安全验证')
                      : i18nOr('web_room_tap_to_play', '点击画面开始播放'),
                  style: AppTextStyles.t12.copyWith(color: Colors.white, height: 1.35),
                ),
              ),
              TextButton(
                onPressed: () => launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication),
                child: Text(i18nOr('open_in_browser', '浏览器'), style: TextStyle(color: colors.primary)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 页面挂载比 onLoadStop 晚是常态（框架要等自己的 JS 加载完），
  /// 所以用较短的间隔连打几次：进房时间主要就损失在这段等待上。
  void _scheduleRetry() {
    _autoplayRetry?.cancel();
    _autoplayAttempts = 0;
    _autoplayRetry = Timer.periodic(const Duration(milliseconds: 700), (Timer timer) {
      final InAppWebViewController? controller = _webView;
      if (!mounted || controller == null || _autoplayAttempts >= 30) {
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

/// 网页播放页当前需要提示用户做什么。
enum _WebHint {
  /// 页面自己在跑，不需要提示。
  none,

  /// 停在封面上等一次真实点击：脚本里的合成点击不算用户手势，起不了播。
  tapToPlay,

  /// 真的被安全验证挡住，需要用户拖动滑块。
  verify,
}

/// 加载前注入的脚本：文档一开始就挂上，页面组件一出现就进房，
/// 不必等 Dart 侧 evaluateJavascript 往返。
///
/// 同时常驻一个很轻的巡检：只关心页面停在封面、真在播放，还是被安全验证挡住，
/// 状态有变化才回调一次 Dart 侧（正常播放时几乎零开销）。
const String _bootstrapScript =
    '$_webPlayFunction'
    '\n'
    '(function () {'
    '  var tries = 0;'
    '  var fastTimer = null;'
    '  var slowTimer = null;'
    '  var reportTimer = null;'
    '  var reportStopped = false;'
    '  function stopAutoplay() {'
    '    if (fastTimer) clearInterval(fastTimer);'
    '    if (slowTimer) clearInterval(slowTimer);'
    '    fastTimer = null;'
    '    slowTimer = null;'
    '  }'
    '  function attempt() {'
    '    tries += 1;'
    '    var result = "";'
    '    try { result = window.__plWebPlay && window.__plWebPlay(); } catch (error) {}'
    '    /* 进房成功、已点掉封面或撞上验证后都不再高频轮询；后两种要用户操作，'
    '       再点只会让页面重复进房。 */'
    '    if (result === "playing" || result === "waiting" || result === "verify") stopAutoplay();'
    '  }'
    '  fastTimer = setInterval(function () {'
    '    attempt();'
    '    if (fastTimer && tries >= 24) {'
    '      clearInterval(fastTimer);'
    '      fastTimer = null;'
    '      slowTimer = setInterval(function () {'
    '        attempt();'
    '        if (slowTimer && tries >= 64) { clearInterval(slowTimer); slowTimer = null; }'
    '      }, 800);'
    '    }'
    '  }, 120);'
    '  function captchaVisible() {'
    '    var layer = document.querySelector("'
    '#tcaptcha_transform_dy, #tcaptcha_iframe_dy, iframe[src*=\\"turing.captcha\\"], .tcaptcha-transform"'
    '    );'
    '    if (!layer) return false;'
    '    try {'
    '      var cs = getComputedStyle(layer);'
    '      /* 页面一进来就会预建这层验证浮层，默认是 opacity:0 + top:-1000000px，'
    '         只看文字会一直误判成「被验证挡住」，必须确认它真的显示在视口里。 */'
    '      if (cs.display === "none" || cs.visibility === "hidden" || parseFloat(cs.opacity) === 0) return false;'
    '      var r = layer.getBoundingClientRect();'
    '      return r.width > 0 && r.height > 0 && r.bottom > 0 && r.top < window.innerHeight;'
    '    } catch (error) {'
    '      return false;'
    '    }'
    '  }'
    '  function playing() {'
    '    /* 只认播放器区域里的 <video>：页面背景层还有一个 #bgVideoId（语音房/背景视频），'
    '       它自己会播放，不能拿来当「直播已经起播」。 */'
    '    var list = document.querySelectorAll(".livebox video");'
    '    for (var i = 0; i < list.length; i++) {'
    '      if (list[i].readyState > 2 && !list[i].paused && list[i].videoWidth > 0) return true;'
    '    }'
    '    return false;'
    '  }'
    '  var reported = "";'
    '  var coverSince = 0;'
    '  function report() {'
    '    if (reportStopped) return;'
    '    if (!window.flutter_inappwebview) {'
    '      reportTimer = setTimeout(report, 1200);'
    '      return;'
    '    }'
    '    var state = "ok";'
    '    if (captchaVisible()) state = "verify";'
    '    else if (playing()) state = "playing";'
    '    else if (document.querySelector(".cover_box, .loading_img")) {'
    '      /* 正常进房时封面不到一秒就会被脚本点掉，停留超过 2.5 秒才算真卡住，'
    '         避免自动起播过程中底部提示条闪一下。 */'
    '      if (!coverSince) coverSince = Date.now();'
    '      state = Date.now() - coverSince > 2500 ? "cover" : "loading";'
    '    } else {'
    '      coverSince = 0;'
    '    }'
    '    if (state !== reported) {'
    '      reported = state;'
    '      try { window.flutter_inappwebview.callHandler("plWebState", state); } catch (error) {}'
    '    }'
    '    /* 稳定播放后把巡检降到 4 秒一次；状态没变时不再频繁查 DOM。 */'
    '    reportTimer = setTimeout(report, state === "playing" ? 4000 : 1200);'
    '  }'
    '  reportTimer = setTimeout(report, 1200);'
    '  /* WebView 销毁前由 Dart 调用，避免页面存活期间留下了两个常驻定时器。 */'
    '  window.__plStop = function () {'
    '    reportStopped = true;'
    '    stopAutoplay();'
    '    if (reportTimer) clearTimeout(reportTimer);'
    '    reportTimer = null;'
    '  };'
    '})();';

/// Dart 侧的兜底调用（网页内轮询已覆盖大部分场景）。
const String _autoplayScript = '$_webPlayFunction\nwindow.__plWebPlay && window.__plWebPlay();';

/// 自动起播脚本，返回值用来判断走到哪一步（诊断用：cover / video / tap / none）。
///
/// 这个网页把「进入房间并起播」绑在自身组件的方法上（`coverEvent()`），
/// 单纯派发点击事件并不可靠：Vue 的绑定、touch 与 click 的差异都会让合成事件
/// 落空。所以优先直接调用页面自己的处理函数，其次才在画面中央补一次点击。
const String _webPlayFunction = r'''
window.__plWebPlay = function () {
  // 没有播放器容器时什么都不做：页面此时可能还停在安全验证（滑块拼图）上，
  // 提前注入样式会盖掉验证层，用户只看到一片空白。
  if (!document.querySelector('.livebox, video, canvas')) return 'skeleton';
  // 网页底部的「说点什么…」输入框和礼物按钮在纯观看场景里只会挡住画面/误触，
  // 整条 tag_box 一起隐藏（两者是同一个横向条）；say_box_wrap 是浮在画面上的
  // 聊天/送礼弹幕列表；recommend + live_room_wrap 是页面底部的「为您推荐」区块。
  if (!document.getElementById('pure-live-clean') && !window.__plStylesApplied) {
    var style = document.createElement('style');
    style.id = 'pure-live-clean';
    style.textContent =
      '.tag_box{display:none!important;}' +
      '.say_box_wrap{display:none!important;}' +
      // 小心心网页内的主播信息和在线人数与应用标题栏重复，隐藏这两块覆盖层。
      '.top_live_info .userAvatarBox,.top_live_info .online_num{display:none!important;}' +
      '.recommend{display:none!important;}' +
      '.live_room_wrap{display:none!important;}' +
      // 隐藏上面这些区块后页面底部会剩一条空白（输入条/推荐列表的占位），
      // 顺手去掉占位并把页面撑满视口。
      '.tag_box_wrap{display:none!important;}' +
      '.last-div{display:none!important;}' +
      'html,body{height:100%!important;background:#000!important;}' +
      // 网页把 .live-wrap 固定成 95vh、.livebox 再按 top:50% + translate(-51%) 居中，
      // 底部会漏出约 25px 的 body 白底。这里把外层拉到整屏并把播放区改成精确居中，
      // 让画面从顶部铺到屏幕最底部。
      '.live-wrap{height:100vh!important;min-height:100vh!important;max-height:100vh!important;}' +
      '.livebox,.livebox>div{height:100vh!important;min-height:100vh!important;}' +
      '.livebox{top:50%!important;transform:translate(-50%,-50%)!important;}' +
      // <video> 按原始比例等比放大到刚好铺满容器（cover），不拉伸；canvas 不支持
      // object-fit，交给下面的 fitMedia() 按画面比例算尺寸。
      '.livebox video{object-fit:cover!important;width:100%!important;height:100%!important;}';
    (document.head || document.documentElement).appendChild(style);
    window.__plStylesApplied = true;
    /* 画布尺寸只随容器/窗口变化，事件驱动比重算每一轮轮询便宜。 */
    window.addEventListener('resize', fitMedia);
    document.addEventListener('loadedmetadata', fitMedia, true);
  }
  function videos() {
    /* 只处理播放器区域内的视频。页面外层还有一个背景视频 #bgVideoId（在 .live-wrap
       里），如果把它的祖先链也设成 height:100%，会把页面固定的 95vh 布局撑坏，
       .livebox 被顶出屏幕上半截，页面只剩一半高度。 */
    return document.querySelectorAll('.livebox video');
  }
  // 按画面原始宽高比等比缩放铺满容器：取「宽比」和「高比」里更大的那个放大系数，
  // 保证不拉伸、不留黑边，超出容器的部分居中裁掉。video 用 object-fit: cover 即可，
  // canvas 没有 object-fit，只能按内部分辨率手动算 CSS 尺寸并居中。
  function fitMedia() {
    var box = document.querySelector('.livebox');
    if (!box) return;
    var list = document.querySelectorAll('.livebox canvas');
    for (var i = 0; i < list.length; i++) {
      var canvas = list[i];
      var w = canvas.width || 0;
      var h = canvas.height || 0;
      if (!w || !h) continue;
      var host = canvas.parentElement || box;
      var bw = host.clientWidth || box.clientWidth || window.innerWidth;
      var bh = host.clientHeight || box.clientHeight || window.innerHeight;
      if (!bw || !bh) continue;
      var scale = Math.max(bw / w, bh / h);
      var signature = w + 'x' + h + '@' + bw + 'x' + bh;
      /* 同一个尺寸不要反复写内联样式：轮询/I/O 事件可能高频触发。 */
      if (canvas.__plFit === signature) continue;
      canvas.__plFit = signature;
      canvas.style.setProperty('width', Math.round(w * scale) + 'px', 'important');
      canvas.style.setProperty('height', Math.round(h * scale) + 'px', 'important');
      canvas.style.setProperty('max-width', 'none', 'important');
      canvas.style.setProperty('max-height', 'none', 'important');
      canvas.style.setProperty('position', 'absolute', 'important');
      canvas.style.setProperty('left', '50%', 'important');
      canvas.style.setProperty('top', '50%', 'important');
      canvas.style.setProperty('transform', 'translate(-50%,-50%)', 'important');
    }
  }
  // 网页播放器给 <video> 的父级留了约 36px 的底部空间，画面就短出一截。
  // 把视频及其播放器内部的祖先链一起拉满，画面才能铺到屏幕最底部；
  // 到 .livebox 为止，绝不改 .livebox 及其外层节点。
  function fillVideoChain() {
    /* 祖先链只设置一次：页面结构不随轮询改变，重复写同样样式没有收益。 */
    if (window.__plChainDone) return;
    window.__plChainDone = true;
    var list = videos();
    for (var j = 0; j < list.length; j++) {
      var video = list[j];
      video.style.setProperty('height', '100%', 'important');
      video.style.setProperty('width', '100%', 'important');
      video.style.setProperty('object-fit', 'cover', 'important');
      var node = video.parentElement;
      var guard = 0;
      while (node && node !== document.body && guard < 6) {
        if (node.classList && node.classList.contains('livebox')) break;
        node.style.setProperty('height', '100%', 'important');
        node.style.setProperty('min-height', '100%', 'important');
        node = node.parentElement;
        guard += 1;
      }
    }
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
  if (anyPlaying()) {
    fitMedia();
    return 'playing';
  }
  resume();
  fillVideoChain();
  fitMedia();
  var handler = findPageHandler();
  if (!handler) {
    if (!window.innerWidth) return 'none';
    // 生产构建的页面拿不到 Vue 组件实例，只能走合成点击。封面已经消失说明
    // 进房了，别再反复点画面中间，免得误触页面控件。
    if (!document.querySelector('.cover_box, .loading_img')) return 'waiting';
    tapAt(window.innerWidth / 2, window.innerHeight * 0.5);
    return 'tap';
  }
  // 已经点过了：语音房没有 <video>，不能靠 anyPlaying 判断成功，
  // 更不能反复触发（重复进房会让页面自己断线并跳回首页）。
  if (handler.isCover === false) return 'waiting';
  // 房间数据没回来之前不能点：页面此时还没建好播放器，coverEvent 进去也起不了播，
  // 反复调用还会让页面自己断线跳回首页（表现为一片空白）。
  if (!handler.liveInfo || !handler.liveInfo.status) return 'not-ready';
  try {
    handler.coverEvent();
    return 'cover';
  } catch (error) {
    return 'cover-err';
  }
};
''';
