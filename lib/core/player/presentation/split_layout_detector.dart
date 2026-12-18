import 'dart:math' as math;
import 'dart:typed_data';

/// 从解码帧里认出「画面被切成几块」。
///
/// ## 为什么要这么做
///
/// 多人 PK / 连麦平台（虎牙、斗鱼）不会在接口里告诉前端「这一间正在 PK、
/// 有几个人、谁在第几格」。详情响应里连一个相关字段都没有，解码器拿到的也
/// 只是服务端拼好的一路混合画面 —— 一位主播和三路 PK 在解码层完全一样。
///
/// 但画面本身是诚实的：多人布局在合成时必然留下分隔带（虎牙队长居中是
/// 中间一块大画面 + 两侧小画面，斗鱼是田字格，格子之间都有边），这些带子
/// 在像素上是「整行/整列都很安静」的窄条 —— 要么接近纯黑，要么接近纯色，
/// 和两侧正常画面有明显落差。找到它们，格数和每格的矩形就都有了。
///
/// ## 它不做什么
///
/// 不做人脸/人体检测。那需要模型推理，开销不该出现在进房路径上，而且在
/// 直播画质、弹幕遮挡、美颜滤镜下准确率并不可靠。分隔带是布局结构的必然
/// 产物，比识别人体稳得多。
///
/// 代价说明：「无边框无缝拼接」的布局会被认成单人房。主流平台的多人布局
/// 都带边，但这确实是个已知盲区，所以调用方要允许用户手动覆盖。
///
/// ## 判据
///
/// 候选分隔带必须同时满足：
/// - **安静**：整条带的像素方差极低（纯色），或平均亮度极低（黑边）；
/// - **窄**：沿扫描轴的厚度不超过 [maxSeamShare]，否则那是整块黑边而不
///   是分隔线（4:3 内容放在 16:9 画布里的左右立柱就是这条挡掉的）；
/// - **两侧不同**：带子左右（或上下）的平均色差要够大，否则只是画面里
///   一片平坦区域（比如天空、白墙），不是格子边界；
/// - **不贴边**：贴着画面边缘的安静带是画幅黑边，交给画幅逻辑处理。
class SplitLayoutDetector {
  const SplitLayoutDetector({
    this.maxCells = 4,
    this.maxSeamShare = 0.06,
    this.minCellShare = 0.14,
    this.seamFlatness = 0.86,
    this.seamContrast = 26,
    this.minSeamPixels = 2,
  });

  /// 单边最多认几格。超过 4 格（16 人）的布局极端罕见，认错代价也大，
  /// 所以到 4 就停。
  final int maxCells;

  /// 一条分隔带沿扫描轴最宽占该轴多少。超过就当成整块黑边（画幅问题）。
  final double maxSeamShare;

  /// 一格最小占该轴多少。太小的格子更像装饰边而不是真格子。
  final double minCellShare;

  /// 判定「安静」的阈值：平坦度（1 - 归一化标准差）要达到这个值。
  final double seamFlatness;

  /// 分隔带两侧的最小平均色差（0-255）。低于这个值说明只是画面里一片
  /// 平坦区域，不是格子边界。
  final double seamContrast;

  /// 一条带子至少要有几个像素厚才认。1px 的线可能是画面里的细线。
  final int minSeamPixels;

  /// 识别结果。`cells` 按「先上后下、先左后右」排列，且**不含**分隔带像素。
  SplitLayout? detect(Uint8List rgba, {required int width, required int height}) {
    if (width < 48 || height < 48) return null;
    if (rgba.lengthInBytes < width * height * 4) return null;

    final columnSeams = _findSeams(rgba, width: width, height: height, alongX: true, mainExtent: width);
    final rowSeams = _findSeams(rgba, width: width, height: height, alongX: false, mainExtent: height);

    final xSpans = _spansFrom(columnSeams, mainExtent: width);
    final ySpans = _spansFrom(rowSeams, mainExtent: height);
    if (xSpans == null && ySpans == null) return null;

    final columns = xSpans ?? <_Span>[_Span(0, width)];
    final rows = ySpans ?? <_Span>[_Span(0, height)];
    final int columnCount = columns.length;
    final int rowCount = rows.length;
    if (columnCount * rowCount <= 1) return null;
    if (columnCount > maxCells || rowCount > maxCells) return null;

    final cells = <SplitCell>[];
    // 排序规则：先按行，再按列。面板里从左到右、从上到下，用户点第几个就是
    // 第几个，不需要再换算。
    for (var row = 0; row < rowCount; row++) {
      for (var column = 0; column < columnCount; column++) {
        final col = columns[column];
        final line = rows[row];
        cells.add(
          SplitCell(
            index: cells.length,
            row: row,
            column: column,
            left: col.start / width,
            top: line.start / height,
            width: (col.end - col.start) / width,
            height: (line.end - line.start) / height,
          ),
        );
      }
    }

    return SplitLayout(
      columns: columnCount,
      rows: rowCount,
      cells: List<SplitCell>.unmodifiable(cells),
      confidence: _confidence(<_Seam>[...columnSeams, ...rowSeams]),
    );
  }

  /// 在一张图里找所有贯穿分隔带。
  ///
  /// `alongX == true` 时逐列扫描（找竖直的分隔线），否则逐行扫描。
  /// `mainExtent` 是扫描轴的长度，也就是带子厚度所在的那个轴。
  List<_Seam> _findSeams(
    Uint8List rgba, {
    required int width,
    required int height,
    required bool alongX,
    required int mainExtent,
  }) {
    final seams = <_Seam>[];
    final double maxThickness = mainExtent * maxSeamShare;
    var index = 0;
    while (index < mainExtent) {
      final score = _quietScore(rgba, width: width, height: height, alongX: alongX, at: index);
      if (score < seamFlatness) {
        index++;
        continue;
      }
      // 连续安静的一段：候选分隔带。
      var start = index;
      var end = index;
      var weakest = score;
      while (index + 1 < mainExtent) {
        final next = _quietScore(rgba, width: width, height: height, alongX: alongX, at: index + 1);
        if (next < seamFlatness) break;
        index++;
        end = index;
        weakest = math.min(weakest, next);
      }
      final int thickness = end - start + 1;
      index = end + 2;

      if (thickness < minSeamPixels) continue;
      // 太厚 = 整块黑边（画幅问题），不是格子边界。
      if (thickness > maxThickness) continue;
      // 贴边的安静带同样是画幅黑边。
      if (start <= 1 || end >= mainExtent - 2) continue;

      // 两侧色差必须够大，否则只是一片平坦画面。
      final before = _neighborMean(rgba, width: width, height: height, alongX: alongX, at: start - 1);
      final after = _neighborMean(rgba, width: width, height: height, alongX: alongX, at: end + 1);
      if (_colorDistance(before, after) < seamContrast) continue;

      seams.add(_Seam(start: start, end: end, strength: weakest));
    }
    return seams;
  }

  /// 把分隔带序列转成「一格一格的区间」。
  ///
  /// 格子严格止于隔带边界，不把隔带劈成两半塞进裁剪矩形 —— 否则裁出来的
  /// 每一格边缘都会挂一条黑线。
  List<_Span>? _spansFrom(List<_Seam> seams, {required int mainExtent}) {
    if (seams.isEmpty) return null;
    final double minCell = mainExtent * minCellShare;
    final spans = <_Span>[];
    var cursor = 0;
    for (final seam in seams) {
      // 相邻隔带离得太近，留出来的不是格子而是碎片，直接把这条并掉。
      if (seam.start - cursor < minCell) continue;
      spans.add(_Span(cursor, seam.start));
      cursor = seam.end;
    }
    if (spans.isEmpty) return null;
    if (mainExtent - cursor < minCell) return null;
    spans.add(_Span(cursor, mainExtent));
    return spans.length > 1 ? spans : null;
  }

  /// 一条线（列或行）有多「安静」：0 是热闹，1 是纯色。
  ///
  /// 只采样不遍历全部像素：进房路径上一次分析要快，全画布逐像素在现代手机上
  /// 大概几十毫秒，采样到 1/8 就够判断，视觉上等价。
  double _quietScore(
    Uint8List rgba, {
    required int width,
    required int height,
    required bool alongX,
    required int at,
  }) {
    final int extent = alongX ? height : width;
    final int step = math.max(1, extent ~/ 120);
    var samples = 0;
    var sum = 0.0;
    var sumSquares = 0.0;
    for (var position = 2; position < extent - 2; position += step) {
      final int offset = alongX ? (position * width + at) : (at * width + position);
      final int index = offset * 4;
      final double luma = 0.2126 * rgba[index] + 0.7152 * rgba[index + 1] + 0.0722 * rgba[index + 2];
      sum += luma;
      sumSquares += luma * luma;
      samples++;
    }
    if (samples == 0) return 0;
    final mean = sum / samples;
    final variance = math.max(0.0, sumSquares / samples - mean * mean);
    // 纯色（无论黑白）方差接近 0；正常画面方差通常远超 40。
    final flat = (1 - math.sqrt(variance) / 34).clamp(0.0, 1.0).toDouble();
    // 黑边额外加分：分隔线常常是纯黑，那种情况方差本来就极低，但亮度也低。
    final darkness = mean < 24 ? 0.12 : 0.0;
    return (flat + darkness).clamp(0.0, 1.0).toDouble();
  }

  _Rgb _neighborMean(
    Uint8List rgba, {
    required int width,
    required int height,
    required bool alongX,
    required int at,
  }) {
    final int extent = alongX ? height : width;
    final int step = math.max(1, extent ~/ 60);
    var samples = 0;
    var r = 0.0, g = 0.0, b = 0.0;
    for (var position = 2; position < extent - 2; position += step) {
      final int offset = alongX ? (position * width + at) : (at * width + position);
      final int index = offset * 4;
      r += rgba[index];
      g += rgba[index + 1];
      b += rgba[index + 2];
      samples++;
    }
    if (samples == 0) return const _Rgb(0, 0, 0);
    return _Rgb(r / samples, g / samples, b / samples);
  }

  static double _colorDistance(_Rgb a, _Rgb b) {
    final dr = a.r - b.r;
    final dg = a.g - b.g;
    final db = a.b - b.b;
    // 近似欧氏距离：够用，且比真的 Lab 换算便宜。
    return math.sqrt(dr * dr + dg * dg + db * db) / math.sqrt(3);
  }

  double _confidence(List<_Seam> seams) {
    if (seams.isEmpty) return 0;
    final mean = seams.map((s) => s.strength).reduce((a, b) => a + b) / seams.length;
    // 分隔越多越确定，但不要因为格数多就给满分 —— 4 格和 2 格的可信度没差别。
    final countBonus = math.min(seams.length, 3) * 0.05;
    return (mean * 0.85 + countBonus).clamp(0.0, 1.0).toDouble();
  }
}

/// 识别出的一格。坐标全部归一化到 0-1，直接能当裁剪矩形用。
class SplitCell {
  const SplitCell({
    required this.index,
    required this.row,
    required this.column,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  /// 从 0 开始的顺序索引，和 [SplitLayout.cells] 的下标一致。
  final int index;
  final int row;
  final int column;
  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;

  /// 格子的中心点，归一化。给「高亮当前格」这类用途。
  double get centerX => left + width / 2;
  double get centerY => top + height / 2;

  /// 某一格比另一格明显大（虎牙队长位就是这种）。宽、高都至少是对方的
  /// [ratio] 倍才算。
  bool isLargerThan(SplitCell other, {double ratio = 1.3}) =>
      width >= other.width * ratio && height >= other.height * ratio;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SplitCell &&
          other.index == index &&
          other.row == row &&
          other.column == column &&
          other.left == left &&
          other.top == top &&
          other.width == width &&
          other.height == height;

  @override
  int get hashCode => Object.hash(index, row, column, left, top, width, height);

  @override
  String toString() =>
      'SplitCell(#$index r$row c$column '
      '${left.toStringAsFixed(3)},${top.toStringAsFixed(3)} '
      '${width.toStringAsFixed(3)}x${height.toStringAsFixed(3)})';
}

/// 一次识别的完整结果。
class SplitLayout {
  const SplitLayout({required this.columns, required this.rows, required this.cells, required this.confidence});

  final int columns;
  final int rows;
  final List<SplitCell> cells;

  /// 0-1。低置信度的结果调用方可以选择不用（回退到手动选分区）。
  final double confidence;

  /// 是不是多主播画面。这是「要不要按 PK 房处理」的唯一依据。
  bool get isSplit => cells.length > 1;

  int get cellCount => cells.length;

  /// 置信度够不够高到可以直接拿来当裁剪矩形。
  bool get isTrustworthy => isSplit && confidence >= 0.7;

  /// 画面里最大的那一格。虎牙队长布局里就是主位。
  SplitCell get largest => cells.reduce((a, b) => (b.width * b.height > a.width * a.height) ? b : a);

  /// 归一化坐标落在哪一格。返回 null 表示落在某个分隔带上。
  SplitCell? cellAt(double normalizedX, double normalizedY) {
    for (final cell in cells) {
      if (normalizedX >= cell.left &&
          normalizedX < cell.right &&
          normalizedY >= cell.top &&
          normalizedY < cell.bottom) {
        return cell;
      }
    }
    return null;
  }

  @override
  String toString() => 'SplitLayout(${columns}x$rows, ${cells.length} cells, ${confidence.toStringAsFixed(2)})';
}

/// 一条分隔带在扫描轴上的位置。
class _Seam {
  const _Seam({required this.start, required this.end, required this.strength});

  final int start;
  final int end;
  final double strength;
}

/// 一格在扫描轴上的区间 `[start, end)`。
///
/// 单轴区间表示就够了，因为竖格和横格都只用自己那条轴说话：列区间给宽度，
/// 行区间给高度，交叉以后才是矩形。
class _Span {
  const _Span(this.start, this.end);

  final int start;
  final int end;
}

class _Rgb {
  const _Rgb(this.r, this.g, this.b);
  final double r;
  final double g;
  final double b;
}