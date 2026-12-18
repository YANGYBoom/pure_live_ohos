import 'package:pure_live/core/index.dart';

/// 封面上的「PK」标签，用来在直播列表里一眼认出在对战的房间。
///
/// 单独做成一个组件，而不是复用 [CountChip]，是因为它的语义不同：
/// CountChip 表达一个可以变动的数量，这个标签表达一个二元状态。状态标签
/// 不需要跟随数字宽度抖动，也不该跟着主题色走 —— 换主题时如果它变成淡色，
/// 在一排封面里就彻底失去了「扫一眼能看见」的作用。
class PkBadge extends StatelessWidget {
  const PkBadge({super.key, this.dense = false});

  /// 紧凑模式：小卡片、窄列表。字号和留白同时缩，只缩字号会让胶囊显得空。
  final bool dense;

  /// 固定的战斗红。刻意不走主题色：这是个状态标记，不是品牌色。
  static const Color _pkColor = Color(0xFFE5314B);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: i18nOr('room_badge_pk_semantic', '正在 PK 对战'),
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('room-card-pk-badge'),
        padding: EdgeInsets.symmetric(horizontal: dense ? 6 : 7, vertical: dense ? 2 : 3),
        decoration: BoxDecoration(
          color: _pkColor,
          borderRadius: BorderRadius.circular(dense ? 6 : 7),
        ),
        child: Text(
          'PK',
          maxLines: 1,
          // 小屏上封面被压得很扁，缩写比全称活得久：'PK' 两个字母几乎不可能溢出。
          style: AppTextStyles.t11.copyWith(
            fontSize: dense ? 9.5 : 11,
            height: 1.15,
            letterSpacing: 0.3,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// 该房间要不要显示 PK 标签。
///
/// 抽成顶层函数是为了让「什么时候显示」这条规则能被单测盯住。三个条件缺一不可：
/// - [LiveRoom.isPk] 必须为 true。null（平台没告诉我们）和 false（明确没在 PK）
///   都不显示：宁可漏标，也不要在一个纯单播房间上挂个 PK。
/// - 必须正在直播。下播之后 state 里可能还留着最后一轮的快照，标签留在一个
///   黑屏房间上只会误导。
/// - 回放/轮播不显示，它们不是「正在对战」。
bool shouldShowPkBadge(LiveRoom room) {
  if (room.isPk != true) return false;
  if (!room.isLiveNow) return false;
  return true;
}

/// 控制条上的「只看一位」（PK 单个主播画面）该不该出现。
///
/// 判断**不看平台的 `isPk` 字段**，只看两件本地事实：
///
/// 1. 画面里认出了两格以上（[hasDetectedSplit]）；
/// 2. 或者用户已经手动选了一块区域（[hasManualRegion]）—— 那时候必须留入口，
///    否则用户裁进单人画面以后没有地方退出来。
///
/// 为什么不看 `isPk`：19 个平台里只有 B 站下发这个字段，虎牙、斗鱼的详情响应
/// 里连一个 PK 相关的键都没有，而虎牙多人 PK 恰恰是这个功能最常用的场景。
/// 按字段判断的代价不是「多一个按钮」，是「功能在这两个平台上不存在」。
///
/// 这也是「进房后按画面里的人数判断」这条新方法落在控件上的唯一出口：
/// 识别结果来自 `VideoController.hasDetectedSplit`，它后面是解码帧 → 分隔带
/// 检测 → 格数，和平台数据没有关系。
bool shouldShowSplitRegionEntry({bool hasDetectedSplit = false, bool hasManualRegion = false}) =>
    hasDetectedSplit || hasManualRegion;