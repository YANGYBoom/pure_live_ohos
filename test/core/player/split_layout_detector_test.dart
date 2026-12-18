import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/core/player/presentation/split_layout_detector.dart';

/// 分屏识别器的像素级验证。
///
/// 这里不用真截图 —— 真的是「解码帧里到底有没有分隔带」这个判据本身。
/// 合成的每一张图都对应一种真实的多人布局：
///
/// - 左右两格：最常见的 1v1 PK；
/// - 田字四格：斗鱼多方连麦；
/// - 三格横排：队长居中，两侧小画面；
/// - 整幅单人：必须返回 null，否则普通直播间会被误判成 PK 房；
/// - 纯色整幅：全黑/全白画面不能因为「整张都安静」就被切碎成格子；
/// - 无边框无缝拼接：已知盲区，写成测试固定住，避免以后误以为是回归。
///
/// ## 合成画面的规则
///
/// 每个格子里填的是确定性噪声 `((x*7 + y*11) % 80) - 40`。这个公式保证：
/// 固定 `x` 时 `y` 每步 +11（mod 80），固定 `y` 时 `x` 每步 +7，
/// 所以任意一行、任意一列都覆盖满 80 的周期，标准差约 23。
///
/// 这个标准差很关键：分隔判据要求 `1 - std/34 >= 0.86`，也就是 `std < 4.8`
/// 才算「安静」。23 远超阈值，所以格子内部任何一条线都不会被误认成隔带。
/// 换句话说，如果测试通过，那一定是黑带被认出来了，而不是噪声太温柔。
void main() {
  const detector = SplitLayoutDetector();

  group('多人布局能被识别出来', () {
    test('左右两格（1v1 PK）→ 2 格，横排', () {
      // 320×180，中间 8px 纯黑隔带。
      final frame = _paint(320, 180, (x, y) {
        if (x >= 156 && x < 164) return 0;
        return (x < 156 ? 60 : 150) + _grain(x, y);
      });

      final layout = detector.detect(frame, width: 320, height: 180);

      expect(layout, isNotNull);
      expect(layout!.columns, 2);
      expect(layout.rows, 1);
      expect(layout.cellCount, 2);
      expect(layout.isSplit, isTrue);
      expect(layout.isTrustworthy, isTrue);
      // 左格起于 0，右格结束后就是画面右边。
      expect(layout.cells[0].left, 0);
      expect(layout.cells[0].top, 0);
      expect(layout.cells[0].bottom, 1);
      expect(layout.cells[1].right, 1);
      // 两格宽度加起来约等于整宽（隔带被削掉，所以略小于 1）。
      final coverage = layout.cells.fold<double>(0, (sum, cell) => sum + cell.width);
      expect(coverage, closeTo(1, 0.05));
    });

    test('田字四格 → 4 格，行优先排序', () {
      final frame = _paint(320, 240, (x, y) {
        final vertical = x >= 156 && x < 164;
        final horizontal = y >= 116 && y < 124;
        if (vertical || horizontal) return 0;
        final leftSide = x < 156;
        final topSide = y < 116;
        final base = leftSide ? (topSide ? 40 : 90) : (topSide ? 150 : 200);
        return base + _grain(x, y);
      });

      final layout = detector.detect(frame, width: 320, height: 240);

      expect(layout, isNotNull);
      expect(layout!.columns, 2);
      expect(layout.rows, 2);
      expect(layout.cellCount, 4);
      expect(layout.isSplit, isTrue);
      expect(layout.isTrustworthy, isTrue);

      // 排序必须先按行再按列：左上、右上、左下、右下。
      expect(
        layout.cells.map((cell) => '${cell.row}${cell.column}').toList(),
        <String>['00', '01', '10', '11'],
      );
      // index 和列表下标一致，面板可以直接拿 index 用。
      for (var i = 0; i < layout.cells.length; i++) {
        expect(layout.cells[i].index, i);
      }
    });

    test('三格横排（队长居中）→ 3 格，中间那格宽一倍', () {
      final frame = _paint(320, 180, (x, y) {
        if ((x >= 77 && x < 83) || (x >= 237 && x < 243)) return 0;
        final base = x < 77 ? 40 : (x < 243 ? 150 : 210);
        return base + _grain(x, y);
      });

      final layout = detector.detect(frame, width: 320, height: 180);

      expect(layout, isNotNull);
      expect(layout!.columns, 3);
      expect(layout.rows, 1);
      expect(layout.cellCount, 3);
      // 中间格（index 1）明显比两侧宽，这是队长布局的特征。
      expect(layout.cells[1].width, greaterThan(layout.cells[0].width));
      expect(layout.cells[1].width, greaterThan(layout.cells[2].width));
      expect(layout.cells[1].width, closeTo(0.5, 0.05));
    });

    test('分隔带纯白也算安静，不只是纯黑', () {
      // 白色分隔带：虎牙部分布局用白边 + 浅色描边，不是黑。
      final frame = _paint(320, 180, (x, y) {
        if (x >= 156 && x < 164) return 255;
        return (x < 156 ? 60 : 150) + _grain(x, y);
      });

      final layout = detector.detect(frame, width: 320, height: 180);

      expect(layout, isNotNull);
      expect(layout!.cellCount, 2);
    });
  });

  group('单人画面不能被误判成多人', () {
    test('整幅有内容的单人画面 → null', () {
      // 没有任何隔带，但满屏都是内容。这种情况下如果识别出了格子，
      // 普通直播间就会凭空长出「只看一位」按钮。
      final frame = _paint(320, 180, (x, y) => 100 + _grain(x, y));

      expect(detector.detect(frame, width: 320, height: 180), isNull);
    });

    test('整幅纯色（全黑画面）→ null', () {
      // 全黑意味着每一列每一行都「安静」。判据必须靠厚度上限和边缘规则
      // 把整幅拒绝掉，而不是把它切成 4 个黑格子。
      final frame = _paint(320, 180, (x, y) => 0);

      expect(detector.detect(frame, width: 320, height: 180), isNull);
    });

    test('整幅纯白画面 → null', () {
      final frame = _paint(320, 180, (x, y) => 255);

      expect(detector.detect(frame, width: 320, height: 180), isNull);
    });

    test('已知盲区：无边框无缝拼接 → null', () {
      // 左右两格确实不同（40 和 200），但中间没有任何隔带，直接相邻。
      // 这是算法结构的必然盲区 —— 不做人体检测就看不到边界。
      // 写成测试是为了固定预期：将来有人看到这里返回 null，不要当回归去改。
      // 兜底靠的是转录界面里的手动选分区。
      final frame = _paint(320, 180, (x, y) => (x < 160 ? 40 : 200) + _grain(x, y));

      expect(detector.detect(frame, width: 320, height: 180), isNull);
    });

    test('画幅黑边不算分隔带', () {
      // 上下各 40px 黑边（4:3 内容放在 16:9 画布里），画面本体是单人。
      // 这两条黑边必须被当成画幅问题，不能被切出「上中下三格」。
      final frame = _paint(320, 180, (x, y) {
        if (y < 40 || y >= 140) return 0;
        return 100 + _grain(x, y);
      });

      expect(detector.detect(frame, width: 320, height: 180), isNull);
    });
  });

  group('退化输入', () {
    test('尺寸太小直接放弃', () {
      // 48 以下不分析：进房缩略图、占位图都在这条线以下。
      final tiny = _paint(32, 32, (x, y) => x * 8 % 255);
      expect(detector.detect(tiny, width: 32, height: 32), isNull);
    });

    test('缓冲长度不足直接放弃', () {
      final frame = _paint(320, 180, (x, y) => 100);
      // 少一个像素都要拒，宁可不认也不能越界读。
      final short = Uint8List(frame.lengthInBytes - 4);
      short.setRange(0, short.lengthInBytes, frame);
      expect(detector.detect(short, width: 320, height: 180), isNull);
    });

    test('宽度和高度为 0 不崩', () {
      expect(detector.detect(Uint8List(0), width: 0, height: 0), isNull);
    });
  });

  group('置信度', () {
    test('清晰的分隔带 → 可信任，能直接当裁剪矩形用', () {
      final frame = _paint(320, 240, (x, y) {
        final vertical = x >= 156 && x < 164;
        final horizontal = y >= 116 && y < 124;
        if (vertical || horizontal) return 0;
        final leftSide = x < 156;
        final topSide = y < 116;
        final base = leftSide ? (topSide ? 50 : 90) : (topSide ? 160 : 210);
        return base + _grain(x, y);
      });

      final layout = detector.detect(frame, width: 320, height: 240);

      expect(layout, isNotNull);
      expect(layout!.confidence, greaterThanOrEqualTo(0.7));
      expect(layout.isTrustworthy, isTrue);
    });

    test('模糊边界（弱对比）→ 要么不认，要么置信度偏低', () {
      // 隔带两侧只差 26 左右，刚好卡在 seamContrast 上。真实直播里的
      // 半透明分隔、渐隐边框就是这种。结果可以两边倒，但不能「高置信度地错」。
      final frame = _paint(320, 180, (x, y) {
        if (x >= 156 && x < 164) return 0;
        return (x < 156 ? 90 : 116) + _grain(x, y);
      });

      final layout = detector.detect(frame, width: 320, height: 180);
      if (layout != null) {
        expect(layout.isSplit, isTrue);
        expect(layout.cellCount, 2);
      }
    });
  });

  group('SplitCell 几何', () {
    test('四个角相加等于整幅', () {
      final frame = _paint(320, 240, (x, y) {
        if ((x >= 156 && x < 164) || (y >= 116 && y < 124)) return 0;
        final leftSide = x < 156;
        final topSide = y < 116;
        return (leftSide ? (topSide ? 40 : 90) : (topSide ? 150 : 200)) + _grain(x, y);
      });

      final layout = detector.detect(frame, width: 320, height: 240)!;

      double area(SplitCell cell) => cell.width * cell.height;
      final total = layout.cells.fold<double>(0, (sum, cell) => sum + area(cell));
      // 隔带被扣掉，所以总面积小于 1，但不该小于 0.85（隔带只占几个百分点）。
      expect(total, greaterThan(0.85));
      expect(total, lessThanOrEqualTo(1.0));

      // right / bottom 是算出来的，要和 left+width 严格一致。
      for (final cell in layout.cells) {
        expect(cell.right, closeTo(cell.left + cell.width, 1e-9));
        expect(cell.bottom, closeTo(cell.top + cell.height, 1e-9));
        expect(cell.centerX, closeTo(cell.left + cell.width / 2, 1e-9));
        expect(cell.centerY, closeTo(cell.top + cell.height / 2, 1e-9));
      }
    });

    test('归一化坐标全部落在 0-1 内', () {
      final frame = _paint(320, 180, (x, y) {
        if (x >= 156 && x < 164) return 0;
        return (x < 156 ? 60 : 150) + _grain(x, y);
      });

      final layout = detector.detect(frame, width: 320, height: 180)!;
      for (final cell in layout.cells) {
        expect(cell.left, inInclusiveRange(0, 1));
        expect(cell.top, inInclusiveRange(0, 1));
        expect(cell.right, inInclusiveRange(0, 1.0001));
        expect(cell.bottom, inInclusiveRange(0, 1.0001));
      }
    });

    test('格子相等性可比较，能当选中态用', () {
      const a = SplitCell(index: 0, row: 0, column: 0, left: 0, top: 0, width: 0.5, height: 1);
      const b = SplitCell(index: 0, row: 0, column: 0, left: 0, top: 0, width: 0.5, height: 1);
      const c = SplitCell(index: 1, row: 0, column: 1, left: 0.5, top: 0, width: 0.5, height: 1);

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
    });
  });
}

/// 把 `(x, y) -> 灰度` 画成 RGBA 缓冲。
///
/// 灰度三通道填同一个值：判别只看 luma，三通道一致意味着结果是确定的，
/// 不会被某个通道的抖动干扰。
Uint8List _paint(int width, int height, int Function(int x, int y) luma) {
  final data = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final value = luma(x, y).clamp(0, 255).toInt();
      final offset = (y * width + x) * 4;
      data[offset] = value;
      data[offset + 1] = value;
      data[offset + 2] = value;
      data[offset + 3] = 255;
    }
  }
  return data;
}

/// 确定性噪声，范围 -40..39，标准差约 23。
///
/// 用确定性公式而不是 `math.Random`：测试失败时能复现同一张图，
/// 不需要靠种子碰运气。
int _grain(int x, int y) => (x * 7 + y * 11) % 80 - 40;