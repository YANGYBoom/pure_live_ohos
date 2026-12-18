import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:media_core/screenshot/screenshot_options.dart';
import 'package:media_core/screenshot/screenshot_format.dart';
import 'package:media_core/screenshot/player_screenshot.dart' show PlayerScreenshot, ScreenshotSource;

import 'package:pure_live/core/player/core/portrait_stream_support.dart'
    show ActiveVideoContentObservation, NormalizedVideoInsets;
import 'package:pure_live/core/player/presentation/active_video_content_analyzer.dart';
import 'package:pure_live/core/player/presentation/split_layout_detector.dart';

/// 一次「数一数画面里有几个主播」的结果。
enum SplitProbeStatus {
  /// 还没开始，或正在等首帧。
  idle,

  /// 拿到了帧，但解码不出像素（引擎只给了表面、或格式不认识）。
  undecodable,

  /// 帧拿到了、像素也解出来了，但识别不出分屏 —— 单人画面。
  single,

  /// 确认多人画面。
  split,

  /// 取帧或解码抛错。调用方应当回退到手动选分区。
  failed,
}

/// 探测结果。`layout` 只在 [SplitProbeStatus.split] 下非空。
class SplitProbeResult {
  const SplitProbeResult._(
    this.status, {
    this.layout,
    this.width = 0,
    this.height = 0,
    this.source,
    this.detail,
  });

  const SplitProbeResult.idle() : this._(SplitProbeStatus.idle);

  const SplitProbeResult.single({int width = 0, int height = 0})
    : this._(SplitProbeStatus.single, width: width, height: height);

  const SplitProbeResult.undecodable(String detail) : this._(SplitProbeStatus.undecodable, detail: detail);

  const SplitProbeResult.failed(String detail) : this._(SplitProbeStatus.failed, detail: detail);

  const SplitProbeResult.split(
    SplitLayout layout, {
    required int width,
    required int height,
    ScreenshotSource source = ScreenshotSource.engine,
  }) : this._(SplitProbeStatus.split, layout: layout, width: width, height: height, source: source);

  final SplitProbeStatus status;
  final SplitLayout? layout;

  /// 被分析的那一帧的尺寸，调试用。
  final int width;
  final int height;

  /// 这一帧是从哪条路由来的。表面帧带黑边、坐标需要搬一次，这个信息留在
  /// 结果里便于排查「裁出来的位置偏了」这类问题。
  final ScreenshotSource? source;

  /// 失败原因，只用于日志。
  final String? detail;

  bool get isSplit => status == SplitProbeStatus.split && (layout?.isSplit ?? false);

  /// 是否还在等结果。等待期间界面既不该显示按钮，也不该报错。
  bool get isPending => status == SplitProbeStatus.idle;

  @override
  String toString() =>
      'SplitProbeResult(${status.name}, ${layout ?? 'no layout'}, ${width}x$height'
      '${detail == null ? '' : ', $detail'})';
}

/// 取一帧、解成 RGBA、认出分屏。
///
/// ## 为什么不放在 LiveRoom 字段上
///
/// 虎牙、斗鱼的详情响应里连一个 PK 字段都没有，解码器拿到的也只是服务端
/// 拼好的一路混合流 —— 一个主播和三路 PK 在解码层完全一样。所以判断只能
/// 落在画面上，而画面只有播放起来之后才有。
///
/// ## 为什么只探一次
///
/// 这是一个「进房时」的判断，不是持续监控。取帧要等解码器交出完整帧，解码
/// 成 RGBA 又是几十毫秒，放在播放路径上反复跑会掉帧。PK 结束或开始时画面
/// 本身会重排（重新初始化），那时候本来就会重建播放器，自然再探一次。
///
/// 唯一的例外是 [SplitLayoutDetector] 的已知盲区：无边框无缝拼接会被认成
/// 单人房。这种情况由用户在面板里手动选分区兜底，不需要再探。
class SplitLayoutProbe {
  const SplitLayoutProbe({
    required this.capture,
    this.detector = const SplitLayoutDetector(),
    this.maxAnalysisWidth = 480,
  });

  /// 取帧。调用方负责选路由（优先引擎帧，拿原始解码分辨率）。
  final Future<PlayerScreenshot?> Function() capture;

  final SplitLayoutDetector detector;

  /// 分析前把长边缩到这个宽度以内。
  ///
  /// 判据全是「整行整列是否安静」这类统计量，缩到 480 宽之后 8px 的分隔带
  /// 还剩 2px，仍然能被 `minSeamPixels` 抓住，但计算量降到 1/16。
  final int maxAnalysisWidth;

  /// 跑一次探测。不抛异常 —— 每个失败都变成对应状态，调用方只管看结果。
  Future<SplitProbeResult> run() async {
    PlayerScreenshot? shot;
    try {
      // 先把待取的 Future 收进一个显式声明的变量。
      //
      // 别把 `capture().timeout(...)` 写成一行：`capture` 的返回类型是
      // `Future<PlayerScreenshot?>`，但**总是抛异常**的闭包会被推断成
      // `Future<Never>`。`Future<Never>.timeout` 返回的仍是 `Future<Never>`，
      // 赋给 `PlayerScreenshot?` 时就地抛 `_TypeError` —— 真正的业务异常被
      // 这层类型转换盖掉，日志里只剩一个看不出原因的 `_TypeError`。
      // 显式声明成 `Future<PlayerScreenshot?>` 是一次合法的向上转型，
      // 泛型参数落定，后面的 timeout 也就正常了。
      final Future<PlayerScreenshot?> pending = capture();
      shot = await pending.timeout(const Duration(seconds: 4), onTimeout: () => null);
    } on Object catch (error) {
      return SplitProbeResult.failed('capture: ${error.runtimeType}');
    }
    if (shot == null || shot.isEmpty) {
      return const SplitProbeResult.undecodable('no bytes');
    }

    final DecodedFrame? frame;
    try {
      frame = await decodeRgba(shot.bytes, maxWidth: maxAnalysisWidth);
    } on Object catch (error) {
      return SplitProbeResult.failed('decode: ${error.runtimeType}');
    }
    if (frame == null) return const SplitProbeResult.undecodable('codec returned no pixels');

    final layout = detector.detect(frame.rgba, width: frame.width, height: frame.height);
    if (layout == null || !layout.isSplit) {
      return SplitProbeResult.single(width: frame.width, height: frame.height);
    }

    // 表面帧（surface 路由）里带着播放器适配后留下的黑边，格子坐标是相对
    // 「这块截图」而不是相对「解码画面」。裁剪层要的是后者，所以把坐标从
    // 截图空间搬到画面空间。引擎帧本身就是解码画面，黑边为 0，这一步是
    // 恒等变换 —— 统一走同一条路，不按 source 分叉，免得两种路由算出两套结果。
    final NormalizedVideoInsets insets = shot.source.isSurface
        ? _contentInsets(frame.rgba, width: frame.width, height: frame.height)
        : NormalizedVideoInsets.none;
    return SplitProbeResult.split(
      rebaseSplitLayout(
        layout,
        left: insets.left,
        top: insets.top,
        right: insets.right,
        bottom: insets.bottom,
      ),
      width: frame.width,
      height: frame.height,
      source: shot.source,
    );
  }

  /// 用现成的黑边分析器找「画面本体」在截图里的位置。
  ///
  /// 拿不到可靠结论就返回 [NormalizedVideoInsets.none]：坐标原样保留。宁可
  /// 在裁表面帧时偏几条边，也不能因为一次误判把整块画面搬到视口外。
  NormalizedVideoInsets _contentInsets(Uint8List rgba, {required int width, required int height}) {
    final ActiveVideoContentObservation? observation = const ActiveVideoContentAnalyzer().analyzeRgba(
      rgba,
      width: width,
      height: height,
    );
    if (observation == null || !observation.isReliable || !observation.insets.isValid) {
      return NormalizedVideoInsets.none;
    }
    return observation.insets;
  }
}

/// 把归一化坐标从「截图空间」搬进「画面本体空间」。
///
/// 截图里画面本体只占 `[left, 1-right] × [top, 1-bottom]`，格子的坐标要按这个
/// 矩形重新归一化，否则裁剪层会按整块截图去放大，把画面往一边推。
///
/// 已经是画面本体（insets 全 0）时返回原对象，不做浮点运算 —— 恒等变换里
/// 叠一次 `(x - 0) / 1` 会引入 1e-17 级的抖动，让 `SplitRegion ==` 在应该相等
/// 的时候判不等。
///
/// 公开只为让坐标换算能被单测盯住：这里的错误不会抛异常，只表现为「裁出来
/// 偏了一点」，而偏差在真机上很难和别的原因区分开。
SplitLayout rebaseSplitLayout(
  SplitLayout layout, {
  double left = 0,
  double top = 0,
  double right = 0,
  double bottom = 0,
}) {
  final double widthFraction = (1 - left - right).clamp(0.0, 1.0);
  final double heightFraction = (1 - top - bottom).clamp(0.0, 1.0);
  if (left <= 0.001 && top <= 0.001 && right <= 0.001 && bottom <= 0.001) return layout;
  if (widthFraction <= 0 || heightFraction <= 0) return layout;
  // 先换算两条**边**，再由边推宽度。
  //
  // 不能各自独立换算 left 和 width：截图空间里最右那格的 right 正好是 1.0
  // （贴着截图边），而截图右边有 12.5% 是黑边，1.0 这个坐标本身就已经在画面
  // 本体之外。独立 clamp 之后 width 仍是旧的 0.4906，left 被压到 0.5125，
  // right 就变成 1.0031 —— 超出画面，SplitRegion.isValid 直接拒绝，裁剪静默
  // 失效。由边推宽度则天然自洽。
  final List<SplitCell> rebased = <SplitCell>[
    for (final SplitCell cell in layout.cells) _rebasedCell(cell, left, top, widthFraction, heightFraction),
  ];
  return SplitLayout(
    columns: layout.columns,
    rows: layout.rows,
    cells: List<SplitCell>.unmodifiable(rebased),
    confidence: layout.confidence,
  );
}

SplitCell _rebasedCell(SplitCell cell, double insetLeft, double insetTop, double widthFraction, double heightFraction) {
  final double left = ((cell.left - insetLeft) / widthFraction).clamp(0.0, 1.0);
  final double top = ((cell.top - insetTop) / heightFraction).clamp(0.0, 1.0);
  final double right = ((cell.right - insetLeft) / widthFraction).clamp(0.0, 1.0);
  final double bottom = ((cell.bottom - insetTop) / heightFraction).clamp(0.0, 1.0);
  return SplitCell(
    index: cell.index,
    row: cell.row,
    column: cell.column,
    left: left,
    top: top,
    // 边算完再相减，宽度自动落在剩余空间里，不可能越界。
    width: (right - left).clamp(0.0, 1.0),
    height: (bottom - top).clamp(0.0, 1.0),
  );
}

/// 解码后的原始像素。
class DecodedFrame {
  const DecodedFrame({required this.rgba, required this.width, required this.height});
  final Uint8List rgba;
  final int width;
  final int height;
}

/// 把编码后的图片字节解成 RGBA8888。
///
/// 抽成顶层函数是为了能单独测：解码失败的真实原因是「引擎给的是 PNG 但
/// 平台 codec 不认」这种环境问题，它不该被埋在探测类的私有方法里。
///
/// 用 [ui.ImageDescriptor] 先读尺寸、再按目标宽度实例化解码器：这样既不会
/// 为了知道宽高先解一次全尺寸，也不会把本来只有 320 宽的帧**放大**到 480 ——
/// 直接给 `instantiateImageCodec` 传 `targetWidth` 是无条件缩放的，小于目标
/// 的图会被放大，白花一次全量解码的时间。
Future<DecodedFrame?> decodeRgba(Uint8List bytes, {required int maxWidth}) async {
  if (bytes.isEmpty) return null;
  final ui.ImmutableBuffer buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final ui.ImageDescriptor descriptor = await ui.ImageDescriptor.encoded(buffer);
  try {
    final int sourceWidth = descriptor.width;
    final int sourceHeight = descriptor.height;
    if (sourceWidth <= 0 || sourceHeight <= 0) return null;
    final int targetWidth = (maxWidth > 0 && sourceWidth > maxWidth) ? maxWidth : sourceWidth;
    final ui.Codec codec = await descriptor.instantiateCodec(targetWidth: targetWidth);
    final ui.FrameInfo info = await codec.getNextFrame();
    final ui.Image image = info.image;
    try {
      final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      return DecodedFrame(rgba: data.buffer.asUint8List(), width: image.width, height: image.height);
    } finally {
      image.dispose();
      codec.dispose();
    }
  } finally {
    descriptor.dispose();
    buffer.dispose();
  }
}

/// 首选「引擎帧」还是「表面帧」。
///
/// 引擎帧是解码器交出的原始画面，不含任何应用图层，分辨率也是源的原始
/// 分辨率 —— 判据要的就是这个。但有的引擎不提供引擎帧（鸿蒙侧走的是纹理
/// 渲染），这时候只能退到表面帧：它带上了适配缩放，画面内容一样，只是分辨率
/// 变成屏幕分辨率，对「有没有分隔带」没有影响。
const ScreenshotOptions kSplitProbeCaptureOptions = ScreenshotOptions(
  format: ScreenshotFormat.png,
  route: ScreenshotRoute.auto,
  includeSubtitles: false,
  timeout: Duration(seconds: 3),
);