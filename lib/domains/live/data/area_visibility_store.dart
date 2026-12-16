import 'package:flutter/foundation.dart';
import 'package:pure_live/core/models/live_area.dart';
import 'package:pure_live/core/storage/hive_pref_util.dart';

/// 「我的 → 直播平台分区管理」里手动隐藏的分区。
///
/// 键是平台 id（`douyu` / `angel_stripchat` …），值是 [LiveArea.identityKey]
/// 的字符串列表：带上平台和命名空间，插件平台的同名分区不会互相误伤。
/// 分区页拉完目录后按这份列表过滤，管理页读写的也是同一份数据。
///
/// 另外记录「整个平台已关闭所有分区」的标记和之后手动打开的白名单：
/// 平台目录会变（虎牙等接口不同请求返回的分区 ID 会有增减），如果只按当时
/// 抓到的 ID 列表隐藏，后面新冒出来的分区就不在隐藏列表里，会莫名其妙重新
/// 显示出来。有标记时，任何新出现的分区默认算隐藏，只有用户亲手打开过的
/// 才放行。
class AreaVisibilityStore {
  AreaVisibilityStore._();

  static final AreaVisibilityStore instance = AreaVisibilityStore._();

  static const String _prefix = 'hidden_areas_';
  static const String _hideAllPrefix = 'hidden_all_';
  static const String _allowedPrefix = 'allowed_areas_';

  /// 任何一次显隐变更都会 +1：分区页监听它重新拉取分类，
  /// 管理页改完返回时不用用户手动刷新。
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  String _storageKey(String platformId) => '$_prefix${platformId.trim().toLowerCase()}';

  String _hideAllKey(String platformId) => '$_hideAllPrefix${platformId.trim().toLowerCase()}';

  String _allowedKey(String platformId) => '$_allowedPrefix${platformId.trim().toLowerCase()}';

  bool _hideAllEnabled(String platformId) => HivePrefUtil.getBool(_hideAllKey(platformId)) ?? false;

  Set<String> _allowedFor(String platformId) {
    final List<String>? stored = HivePrefUtil.getStringList(_allowedKey(platformId));
    if (stored == null || stored.isEmpty) return <String>{};
    return stored.where((String key) => key.trim().isNotEmpty).toSet();
  }

  Set<String> hiddenFor(String platformId) {
    final String id = platformId.trim().toLowerCase();
    if (id.isEmpty) return <String>{};
    final List<String>? stored = HivePrefUtil.getStringList(_storageKey(id));
    if (stored == null || stored.isEmpty) return <String>{};
    return stored.where((String key) => key.trim().isNotEmpty).toSet();
  }

  bool isVisible(String platformId, LiveArea area) {
    final String? key = area.identityKey;
    if (key == null) return true;
    return !hiddenFor(platformId).contains(key);
  }

  /// 平台是否已通过「关闭所有分区」进入整体隐藏状态。
  bool hasHideAllMarker(String platformId) => _hideAllEnabled(platformId);

  /// 平台的所有分区当前是否都不可见。
  ///
  /// 房间列表（推荐、热门等）拿不到分区 id，无法逐条判断；但只要整个平台
  /// 的分区都被关掉了，就按平台隐藏处理，别再从别的入口把这批房间露出来。
  bool isPlatformAreasAllHidden(String platformId) {
    final String id = platformId.trim().toLowerCase();
    if (id.isEmpty) return false;
    if (_hideAllEnabled(id)) return _allowedFor(id).isEmpty;
    return false;
  }

  Future<void> setHidden(String platformId, String key, {required bool hidden}) async {
    final String id = platformId.trim().toLowerCase();
    if (id.isEmpty) return;
    final Set<String> keys = hiddenFor(id);
    final bool changed = hidden ? keys.add(key) : keys.remove(key);
    // 「关闭所有」之后用户手动打开/关闭的分区要记进白名单：下次目录刷新时
    // 即使分区 ID 发生变化，也只有白名单里的分区保持可见。
    final bool hideAll = _hideAllEnabled(id);
    final Set<String> allowed = hideAll ? _allowedFor(id) : <String>{};
    final bool allowedChanged = hideAll && (hidden ? allowed.remove(key) : allowed.add(key));
    if (!changed && !allowedChanged) return;
    if (allowedChanged) {
      await HivePrefUtil.setStringList(_allowedKey(id), allowed.toList()..sort());
    }
    if (changed) {
      await HivePrefUtil.setStringList(_storageKey(id), keys.toList()..sort());
    }
    revision.value += 1;
  }

  /// 恢复某个平台的全部分区。
  Future<void> showAll(String platformId) async {
    final String id = platformId.trim().toLowerCase();
    if (id.isEmpty) return;
    final bool hadState = hiddenFor(id).isNotEmpty || _hideAllEnabled(id) || _allowedFor(id).isNotEmpty;
    if (!hadState) return;
    await HivePrefUtil.setBool(_hideAllKey(id), false);
    await HivePrefUtil.setStringList(_allowedKey(id), const <String>[]);
    await HivePrefUtil.setStringList(_storageKey(id), const <String>[]);
    revision.value += 1;
  }

  /// 一次性隐藏某个平台给定的全部分区（用于「全部关闭」）。
  Future<void> hideAll(String platformId, Iterable<String> keys) async {
    final String id = platformId.trim().toLowerCase();
    if (id.isEmpty) return;
    final Set<String> next = keys.map((String key) => key.trim()).where((String key) => key.isNotEmpty).toSet();
    if (next.isEmpty) return;
    final Set<String> current = hiddenFor(id);
    final bool alreadyAll = _hideAllEnabled(id) && _allowedFor(id).isEmpty;
    if (alreadyAll && current.length == next.length && current.containsAll(next)) return;
    await HivePrefUtil.setBool(_hideAllKey(id), true);
    await HivePrefUtil.setStringList(_allowedKey(id), const <String>[]);
    await HivePrefUtil.setStringList(_storageKey(id), next.toList()..sort());
    revision.value += 1;
  }

  /// 一次性恢复所有给定平台的全部分区显示（用于「全部打开」）。
  Future<void> showAllPlatforms(Iterable<String> platformIds) async {
    bool changed = false;
    for (final String platformId in platformIds) {
      final String id = platformId.trim().toLowerCase();
      if (id.isEmpty) continue;
      if (hiddenFor(id).isEmpty && !_hideAllEnabled(id) && _allowedFor(id).isEmpty) continue;
      await HivePrefUtil.setBool(_hideAllKey(id), false);
      await HivePrefUtil.setStringList(_allowedKey(id), const <String>[]);
      await HivePrefUtil.setStringList(_storageKey(id), const <String>[]);
      changed = true;
    }
    if (changed) revision.value += 1;
  }

  /// 目录加载后校准隐藏列表：平台处于「关闭所有」状态时，把当前目录里
  /// 不在白名单中的分区全部补进隐藏列表，新出现的分区也会被自动隐藏。
  ///
  /// 不递增 [revision]：这个方法本身就在刷新目录的流程里调用，递增会导致
  /// 分区页刷新死循环。
  Future<void> reconcile(String platformId, Iterable<String> allKeys) async {
    final String id = platformId.trim().toLowerCase();
    if (id.isEmpty || !_hideAllEnabled(id)) return;
    final Set<String> keys = allKeys.map((String key) => key.trim()).where((String key) => key.isNotEmpty).toSet();
    if (keys.isEmpty) return;
    final Set<String> next = keys.difference(_allowedFor(id));
    final Set<String> current = hiddenFor(id);
    if (current.length == next.length && current.containsAll(next)) return;
    await HivePrefUtil.setStringList(_storageKey(id), next.toList()..sort());
  }
}
