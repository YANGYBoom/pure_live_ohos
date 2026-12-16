import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pure_live/core/models/live_area.dart';
import 'package:pure_live/core/models/live_category.dart';
import 'package:pure_live/core/models/live_play_quality.dart';
import 'package:pure_live/core/models/live_room.dart';
import 'package:pure_live/core/storage/hive_pref_util.dart';
import 'package:pure_live/shared/platforms/live_danmaku.dart';
import 'package:pure_live/shared/platforms/live_site.dart';

// 模块内部相对导入。
import '../model/plugin_room.dart';
import 'plugin_danmaku.dart';

/// 调用插件导出函数的入口。生产环境是 [AngelPluginSession.callRaw]，
/// 测试和离线工具可以注入假实现。
typedef AngelPluginInvoker = Future<String> Function(String function, Map<String, Object?> payload);

/// 把 Angel Live 插件包装成 pure_live 的 [LiveSite]。
///
/// 只做四件事：翻译入参、翻译返回值、缓存一次播放信息、把播放头挂到房间上。
/// 所有平台差异都留在插件里——这里不写任何平台分支，否则插件体系就失去意义。
class AngelPluginLiveSite extends LiveSite implements LiveSiteRoomRefresher {
  AngelPluginLiveSite({
    required String siteId,
    required String displayName,
    required this.invoker,
    this.supportsHomeFeed = false,
    this.hiddenAreaGroupIds = const <String>{},
    this.hiddenAreaIds = const <String>{},
    this.playbackCacheTtl = const Duration(seconds: 20),
  }) {
    id = siteId;
    name = displayName;
  }

  final AngelPluginInvoker invoker;
  final bool supportsHomeFeed;

  /// 不展示的分区组 id（聚合类插件里用来砍掉不需要的子平台/分组）。
  final Set<String> hiddenAreaGroupIds;

  /// 不展示的单个分区：既认分区 id，也认 `父分组|分区` 组合，
  /// 用来删掉某个平台下的单个二级分区（例如来秀的「男主播」）。
  final Set<String> hiddenAreaIds;

  /// 房间详情和清晰度列表都会要播放信息。插件一次取流可能带签名和风控，
  /// 短期内重复调用既慢又容易触发限流，所以缓存一小段时间。
  final Duration playbackCacheTtl;

  final Map<String, _PlaybackCacheEntry> _playbackCache = <String, _PlaybackCacheEntry>{};
  List<LiveArea>? _categoryAreas;

  /// 首次目录装配后是否已经做过一次静默复查（每个进程一次）。
  bool _catalogueRevalidated = false;

  /// 单次插件调用的最长等待时间，超时按失败处理，避免界面无限转圈。
  static const Duration _callTimeout = Duration(seconds: 15);

  /// 空分区的记忆时间。分区动辄上百个（Stripchat 每个性别分组下都有几十个标签），
  /// 逐个探测会让分区页慢上好几秒，所以只做「打开时发现是空就记一笔」：
  /// 记过的分区在 [emptyAreaTtl] 内不再出现在分区页。
  static const Duration emptyAreaTtl = Duration(hours: 6);

  String get _emptyAreaPrefKey => 'angelEmptyAreas_$id';

  Map<String, Object?> _readEmptyAreas() {
    final String? raw = HivePrefUtil.getString(_emptyAreaPrefKey);
    if (raw == null || raw.isEmpty) {
      return <String, Object?>{};
    }
    try {
      final Object? decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, Object?>.from(decoded) : <String, Object?>{};
    } on FormatException {
      return <String, Object?>{};
    }
  }

  Set<String> _activeEmptyAreas() {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final Set<String> active = <String>{};
    _readEmptyAreas().forEach((String key, Object? value) {
      final int at = value is int ? value : int.tryParse('$value') ?? 0;
      if (now - at < emptyAreaTtl.inMilliseconds) {
        active.add(key);
      }
    });
    return active;
  }

  /// 打开分区发现一条房间都没有时记一笔，下次分区页就不再展示它。
  void _rememberEmptyArea(String areaType, String areaId) {
    if (areaId.isEmpty) {
      return;
    }
    final Map<String, Object?> known = _readEmptyAreas();
    known['$areaType|$areaId'] = DateTime.now().millisecondsSinceEpoch;
    unawaited(HivePrefUtil.setString(_emptyAreaPrefKey, jsonEncode(known)));
    _categoryAreas = null;
    // 分区页可能正停在后台：通知它立刻重新拉取，返回时就不用再看一眼空分区。
    AngelAreaInvalidation.notify(id);
  }

  /// 房间号 → 主播 user id。插件弹幕要用它拿鉴权/入组参数，而 `start()` 只拿得到
  /// `danmakuData`（房间号），所以在这里留一份最近一次列表/详情的结果。
  final Map<String, String> _userIds = <String, String>{};

  @override
  Future<List<LiveCategory>> getCategores(int page, int pageSize) async {
    final List<LiveArea> areas = await _loadCategoryAreas();
    // Angel 的目录通常是「栏目 -> 全部」两层结构。宿主只显示一个栏目标签
    // 时会自动把子项展开成网格，因此所有栏目都放进这个合成根节点。
    return <LiveCategory>[LiveCategory(id: '${id}_all_categories', name: name, children: areas)];
  }

  Future<List<LiveArea>> _loadCategoryAreas() async {
    final List<LiveArea>? cached = _categoryAreas;
    if (cached != null) {
      return cached;
    }

    final List<LiveArea> areas = await _fetchAreas();
    _categoryAreas = areas;
    // 冷启动时插件引擎/插件目录可能还没最终就绪，第一次 getCategories 拿到的
    // 目录会偏薄（Stripchat 只剩每个分组的一条「全部」，标签要等下一次调用才
    // 回来），页面就会一直显示不完整，直到用户手动刷新。这里在首次装配后补一次
    // 静默复查：结果有变化才替换并通知分区页，用户不需要自己刷。
    if (!_catalogueRevalidated) {
      _catalogueRevalidated = true;
      unawaited(_revalidateCatalogue(areas));
    }
    return areas;
  }

  /// 首次装好目录后的静默复查，防止冷启动时的半成品目录被缓存住。
  ///
  /// 冷启动时插件引擎、插件目录都可能还在就位过程中，第一次 `getCategories`
  /// 回来的目录会偏薄（Stripchat 只剩每个分组的一条「全部」，标签要等下一次
  /// 调用才回来），缓存住之后分区页就一直显示不全，用户只能手动下拉刷新。
  /// 这里最多复查 3 次、每次间隔 2 秒：一旦和上一次一致就停，有变化就替换缓存
  /// 并通知分区页重绘，所以既不会漏掉稍后才就位的目录，也不会无限调用插件。
  Future<void> _revalidateCatalogue(List<LiveArea> first) async {
    List<LiveArea> current = first;
    for (int attempt = 0; attempt < 3; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (_categoryAreas == null) {
        return;
      }
      final List<LiveArea> again;
      try {
        again = await _fetchAreas();
      } on Object catch (error) {
        debugPrint('catalogue revalidate failed for $id: $error');
        return;
      }
      if (_categoryAreas == null) {
        return;
      }
      if (listEquals(_areaKeys(current), _areaKeys(again))) {
        return;
      }
      _categoryAreas = again;
      current = again;
      AngelAreaInvalidation.notify(id);
    }
  }

  static List<String> _areaKeys(List<LiveArea> areas) =>
      areas.map((LiveArea area) => area.identityKey ?? '').toList(growable: false);

  Future<List<LiveArea>> _fetchAreas() async {
    final List<PluginCategoryDto> groups = await _call<List<PluginCategoryDto>>(
      'getCategories',
      const <String, Object?>{},
      (Object? json) => _asList(json).map(PluginCategoryDto.fromJson).toList(),
    );

    // 先算出「要展示哪些分区」，再统一决定名字：聚合类插件（例如直播聚合）
    // 会把同名标签挂在多个父分组下（女主播/情侣/男主播/跨性别 各有一份「新主播」），
    // 直接摊平会让分区页出现大量重名项。
    final List<({PluginCategoryDto group, PluginCategoryDto entry, String title})> planned =
        <({PluginCategoryDto group, PluginCategoryDto entry, String title})>[];
    final Set<String> seenKeys = <String>{};
    // 同一个分区被多个父分组重复挂载时只留第一份：Stripchat 这类插件把一整套
    // 标签（新主播/学生/…）同时挂在女主播、情侣、男主播、跨性别四个分组下，
    // 直接摊平就是四份一模一样的卡片。父分组内的去重交给 seenKeys。
    final Set<String> seenAreaIds = <String>{};
    final Set<String> emptyAreas = _activeEmptyAreas();
    for (final PluginCategoryDto group in groups) {
      if (hiddenAreaGroupIds.contains(group.id)) continue;
      final bool hasChildren = group.children.isNotEmpty;
      final List<PluginCategoryDto> entries = hasChildren ? group.children : <PluginCategoryDto>[group];
      final bool isSingleAllEntry =
          entries.length == 1 &&
          (entries.single.title.trim().toLowerCase() == '全部' || entries.single.title.trim().toLowerCase() == 'all');
      for (final PluginCategoryDto entry in entries) {
        final String areaId = entry.id.isNotEmpty ? entry.id : group.id;
        final String parent = group.id.isNotEmpty ? group.id : group.parentId;
        // 只有「父分组 + 子项」的组合才唯一：同名标签在不同性别分组下是不同内容。
        if (!seenKeys.add('$parent|$areaId')) continue;
        // 只对自带 id 的子项去重：没有 id 时 areaId 会退回父分组 id，
        // 那样会把同一分组里的其它分区一起吞掉。
        if (entry.id.isNotEmpty && !seenAreaIds.add(areaId)) continue;
        // 打开过、确认没有内容的分区先不展示。
        if (emptyAreas.contains('$parent|$areaId')) continue;
        if (hiddenAreaIds.contains(areaId) || hiddenAreaIds.contains('$parent|$areaId')) continue;
        planned.add((group: group, entry: entry, title: isSingleAllEntry ? group.title : entry.title));
      }
    }

    final Map<String, int> nameCounts = <String, int>{};
    for (final ({PluginCategoryDto group, PluginCategoryDto entry, String title}) item in planned) {
      nameCounts[item.title] = (nameCounts[item.title] ?? 0) + 1;
    }

    final List<LiveArea> areas = <LiveArea>[];
    for (final ({PluginCategoryDto group, PluginCategoryDto entry, String title}) item in planned) {
      final PluginCategoryDto group = item.group;
      final PluginCategoryDto entry = item.entry;
      final String rawTitle = item.title;
      final String groupTitle = group.title.trim();
      // 重名时带上父分组名（「🌍女主播 · 新主播」），既保留区分度又不丢信息。
      final String displayTitle = (nameCounts[rawTitle] ?? 0) > 1 && groupTitle.isNotEmpty && groupTitle != rawTitle
          ? '$groupTitle · $rawTitle'
          : rawTitle;
      areas.add(
        LiveArea(
          platform: id,
          areaType: group.id.isNotEmpty ? group.id : group.parentId,
          typeName: name,
          areaId: entry.id.isNotEmpty ? entry.id : group.id,
          areaName: displayTitle,
          areaPic: entry.icon.isNotEmpty ? entry.icon : group.icon,
          shortName: displayTitle,
        ),
      );
    }
    return areas;
  }

  @override
  Future<List<LiveRoom>> getCategoryRooms(LiveArea category, {int page = 1, int pageSize = 30}) async {
    final List<PluginRoomDto> rooms = await _call<List<PluginRoomDto>>('getRooms', <String, Object?>{
      'id': category.areaId ?? '',
      'parentId': category.areaType ?? '',
      'page': page,
    }, (Object? json) => _asList(json).map(PluginRoomDto.fromJson).toList());
    // 第一页为空说明这个分区当前没有内容，记下来，下次分区页就不再展示。
    if (rooms.isEmpty && page <= 1) {
      _rememberEmptyArea(category.areaType ?? '', category.areaId ?? '');
    }
    return rooms.map(_toRoom).toList();
  }

  @override
  Future<List<LiveRoom>> getRecommendRooms({int page = 1, int pageSize = 30}) async {
    if (page < 1 || pageSize < 1) {
      return const <LiveRoom>[];
    }

    if (supportsHomeFeed) {
      final Object? feed = await _call<Object?>('getHomeFeed', const <String, Object?>{}, (Object? json) => json);
      final List<PluginRoomDto> feedRooms = _homeFeedRooms(feed);
      if (feedRooms.isNotEmpty) {
        final int start = (page - 1) * pageSize;
        if (start >= feedRooms.length) {
          return const <LiveRoom>[];
        }
        return feedRooms.skip(start).take(pageSize).map(_toRoom).toList();
      }
    }

    // 老插件未提供首页推荐能力时，回退到它的「热门」或「推荐」分区。
    final List<LiveArea> areas = await _loadCategoryAreas();
    if (areas.isEmpty) {
      return const <LiveRoom>[];
    }
    final LiveArea selected = areas.firstWhere(_isHotArea, orElse: () => areas.first);
    return getCategoryRooms(selected, page: page, pageSize: pageSize);
  }

  List<PluginRoomDto> _homeFeedRooms(Object? feed) {
    final Map<String, Object?> payload = _asMap(feed);
    final List<Map<String, Object?>> sections = _asList(payload['sections']).map(_asMap).toList();
    Map<String, Object?>? selected;
    for (final Map<String, Object?> section in sections) {
      if (_asList(section['items']).isEmpty) {
        continue;
      }
      final String sectionId = '${section['id'] ?? ''}'.toLowerCase();
      final String title = '${section['title'] ?? ''}'.toLowerCase();
      if (sectionId == 'hot' || RegExp(r'热门|推荐|hot|popular|featured', caseSensitive: false).hasMatch(title)) {
        selected = section;
        break;
      }
    }
    if (selected == null) {
      for (final Map<String, Object?> section in sections) {
        if (_asList(section['items']).isNotEmpty) {
          selected = section;
          break;
        }
      }
    }

    final List<Object?> items = selected == null
        ? _asList(payload['items'] ?? payload['rooms'])
        : _asList(selected['items']);
    final List<PluginRoomDto> rooms = <PluginRoomDto>[];
    final Set<String> seenRoomIds = <String>{};
    for (final Object? item in items) {
      final Map<String, Object?> itemMap = _asMap(item);
      final Object? roomValue = itemMap['room'] ?? itemMap['data'] ?? item;
      final PluginRoomDto room = PluginRoomDto.fromJson(roomValue);
      if (room.hasIdentity && seenRoomIds.add(room.roomId)) {
        rooms.add(room);
      }
    }
    return rooms;
  }

  bool _isHotArea(LiveArea area) {
    final String title = '${area.areaName ?? ''} ${area.shortName ?? ''}'.toLowerCase();
    return RegExp(r'热门|推荐|hot|popular|featured', caseSensitive: false).hasMatch(title);
  }

  @override
  Future<List<LiveRoom>> searchRooms(String keyword, {int page = 1, int pageSize = 30}) async {
    final List<PluginRoomDto> rooms = await _call<List<PluginRoomDto>>('search', <String, Object?>{
      'keyword': keyword,
      'page': page,
    }, (Object? json) => _asList(json).map(PluginRoomDto.fromJson).toList());
    return rooms.map(_toRoom).toList();
  }

  @override
  Future<LiveRoom> getRoomDetail(LiveRoom liveroom) async {
    final PluginRoomDto detail = await _call<PluginRoomDto>('getRoomDetail', <String, Object?>{
      'roomId': liveroom.roomId ?? '',
    }, PluginRoomDto.fromJson);
    // 播放头必须挂在房间上：插件的每条线路都可能要求独立的 UA / Referer，
    // 而纯播放层只从 LiveRoom.httpHeaders 取。这里走缓存（TTL 见
    // playbackCacheTtl）：进房时缓存本来就是空的，仍然会真实解析一次；
    // 但刷新/重进同一个房间不必再让插件把所有线路重新探测一遍。
    final List<PluginPlaybackDto> playback = await _playbackFor(liveroom.roomId ?? '');
    return _merge(liveroom, detail, _headersOf(playback));
  }

  @override
  Future<LiveRoom> getRoomDetailForRefresh(LiveRoom liveroom) async {
    final PluginRoomDto detail = await _call<PluginRoomDto>('getRoomDetail', <String, Object?>{
      'roomId': liveroom.roomId ?? '',
    }, PluginRoomDto.fromJson);
    return _merge(liveroom, detail, null);
  }

  @override
  Future<List<LivePlayQuality>> getPlayQualites({required LiveRoom liveroom}) async {
    final List<PluginPlaybackDto> playback = await _playbackFor(liveroom.roomId ?? '');
    final List<LivePlayQuality> qualities = <LivePlayQuality>[];
    for (final PluginPlaybackDto group in playback) {
      for (final PluginPlaybackLineDto line in group.qualitys) {
        if (!line.hasPlayableUrl) {
          continue;
        }
        final String label = _qualityLabel(group, line, playback.length);
        qualities.add(
          LivePlayQuality(
            quality: label,
            id: '${group.cdn}|${line.qn}|${line.url.hashCode}',
            sort: line.qn,
            data: <String, Object?>{
              'cdn': group.cdn,
              'qn': line.qn,
              'url': line.url,
              'headers': line.headers,
              'userAgent': line.userAgent,
              'liveCodeType': line.liveCodeType,
            },
            declaredAspectRatio: line.width != null && line.height != null && line.height! > 0
                ? line.width! / line.height!
                : null,
          ),
        );
      }
    }
    return qualities;
  }

  @override
  Future<List<String>> getPlayUrls({required LiveRoom liveroom, required LivePlayQuality quality}) async {
    final Object? data = quality.data;
    if (data is! Map) {
      return const <String>[];
    }
    final Object? url = data['url'];
    if (url is! String || url.isEmpty) {
      return const <String>[];
    }
    return <String>[url];
  }

  /// 弹幕由插件驱动：宿主建连、插件解析帧，见 [PluginDanmaku]。
  /// `danmakuData` 里存的是房间号，`userId` 从最近一次列表/详情里取。
  @override
  LiveDanmaku getDanmaku() =>
      PluginDanmaku(invoker: invoker, userIdProvider: (String roomId) => _userIds[roomId] ?? '');

  /// 平台只用自建播放器（例如声网 RTC）时，接口不会给可直接播放的媒体地址。
  /// 插件可以额外导出一个网页直播间地址，宿主据此退回应用内浏览器。
  /// 插件没实现这个导出、或返回的东西不是 http(s) 地址，一律当作没有兜底入口。
  Future<String?> externalPlaybackUrl(LiveRoom liveroom) async {
    final String roomId = liveroom.roomId?.trim() ?? '';
    if (roomId.isEmpty) {
      return null;
    }
    try {
      final Map<String, Object?> payload = await _call<Map<String, Object?>>('getExternalPlayUrl', <String, Object?>{
        'roomId': roomId,
      }, _asMap);
      final String url = '${payload['url'] ?? ''}'.trim();
      return url.startsWith('https://') || url.startsWith('http://') ? url : null;
    } on Object {
      return null;
    }
  }

  Future<List<PluginPlaybackDto>> _playbackFor(String roomId) async {
    if (roomId.isEmpty) {
      return const <PluginPlaybackDto>[];
    }
    final _PlaybackCacheEntry? cached = _playbackCache[roomId];
    if (cached != null && cached.isFresh(playbackCacheTtl)) {
      return cached.playback;
    }
    final List<PluginPlaybackDto> playback = await _call<List<PluginPlaybackDto>>('getPlayback', <String, Object?>{
      'roomId': roomId,
    }, (Object? json) => _asList(json).map(PluginPlaybackDto.fromJson).toList());
    _playbackCache[roomId] = _PlaybackCacheEntry(playback: playback, createdAt: DateTime.now());
    return playback;
  }

  Future<T> _call<T>(String function, Map<String, Object?> payload, T Function(Object? json) parse) async {
    // 插件里的网络请求走宿主 HTTP，遇到平台限流/接口不响应时一次调用能拖到分钟级；
    // 播放页会一直在 loading 里出不来，所以这里限死单次调用的等待时间。
    final String raw = await invoker(function, payload).timeout(_callTimeout);
    return parse(raw.isEmpty ? null : jsonDecode(raw));
  }

  LiveRoom _toRoom(PluginRoomDto dto) {
    _rememberUserId(dto);
    return LiveRoom(
      roomId: dto.roomId,
      userId: dto.userId,
      title: dto.roomTitle,
      nick: dto.userName,
      cover: dto.roomCover,
      avatar: dto.userHeadImg,
      watching: dto.liveWatchedCount ?? '0',
      platform: id,
      danmakuData: dto.roomId,
      // 分类/搜索列表里的房间本来就是在播房间，插件常常留空状态；内置适配器
      // 也是这么处理的（列表先按在播渲染，真正的状态交给详情刷新）。
      liveStatus: _liveStatusOf(dto.liveState, assumeLiveWhenBlank: true),
    );
  }

  LiveRoom _merge(LiveRoom room, PluginRoomDto dto, Map<String, String>? headers) {
    _rememberUserId(dto);
    return room.copyWith(
      roomId: dto.roomId.isEmpty ? room.roomId : dto.roomId,
      userId: dto.userId.isEmpty ? room.userId : dto.userId,
      title: dto.roomTitle.isEmpty ? room.title : dto.roomTitle,
      nick: dto.userName.isEmpty ? room.nick : dto.userName,
      cover: dto.roomCover.isEmpty ? room.cover : dto.roomCover,
      avatar: dto.userHeadImg.isEmpty ? room.avatar : dto.userHeadImg,
      watching: dto.liveWatchedCount ?? room.watching,
      platform: id,
      liveStatus: _liveStatusOf(dto.liveState),
      httpHeaders: headers ?? room.httpHeaders,
      danmakuData: dto.roomId.isEmpty ? room.danmakuData : dto.roomId,
    );
  }

  void _rememberUserId(PluginRoomDto dto) {
    if (dto.roomId.isEmpty || dto.userId.isEmpty) {
      return;
    }
    _userIds[dto.roomId] = dto.userId;
  }

  /// 插件把播放头放在每条线路上，但播放层只认房间级头。取第一条有头的线路；
  /// 线路之间 UA 不一致的情况目前只有少数平台（例如 B 站要求 libmpv UA），
  /// 后续需要按线路切换时再扩展 [LivePlayUrlResolution]。
  Map<String, String>? _headersOf(List<PluginPlaybackDto> playback) {
    for (final PluginPlaybackDto group in playback) {
      for (final PluginPlaybackLineDto line in group.qualitys) {
        final Map<String, String> headers = <String, String>{
          if (line.userAgent != null && line.userAgent!.isNotEmpty) 'User-Agent': line.userAgent!,
          ...?line.headers,
        };
        if (headers.isNotEmpty) {
          return headers;
        }
      }
    }
    return null;
  }

  String _qualityLabel(PluginPlaybackDto group, PluginPlaybackLineDto line, int groupCount) {
    final String base = line.title.isNotEmpty ? line.title : (line.qn > 0 ? '清晰度 ${line.qn}' : '默认');
    if (groupCount <= 1 || group.cdn.isEmpty) {
      return base;
    }
    return '$base · ${group.cdn}';
  }

  /// 直播状态是平台私有的字符串，宿主只能按已确认的约定翻译：
  /// - `0` / `close` / `closed` / `offline` → 关播；
  /// - `2` → 斗鱼是轮播、虎牙是开播，按站点区分；
  /// - `1` / `on` / `live` / `online` → 开播；
  /// - 空值：列表里当开播（插件只返回在播房间），详情/刷新时保持 unknown，
  ///   避免把「查不到」误判成「关播」。
  LiveStatus _liveStatusOf(String? state, {bool assumeLiveWhenBlank = false}) {
    final String value = (state ?? '').trim().toLowerCase();
    if (value.isEmpty) {
      return assumeLiveWhenBlank ? LiveStatus.live : LiveStatus.unknown;
    }
    switch (value) {
      case '0':
      case '3': // 小心心等插件：1=直播中，3=未开播/已下播
      case 'close':
      case 'closed':
      case 'off':
      case 'offline':
        return LiveStatus.offline;
      case '2':
        return id.toLowerCase().contains('douyu') ? LiveStatus.carousel : LiveStatus.live;
      case 'replay':
        return LiveStatus.replay;
      default:
        return LiveStatus.live;
    }
  }
}

class _PlaybackCacheEntry {
  _PlaybackCacheEntry({required this.playback, required this.createdAt});

  final List<PluginPlaybackDto> playback;
  final DateTime createdAt;

  bool isFresh(Duration ttl) => DateTime.now().difference(createdAt) < ttl;
}

Map<String, Object?> _asMap(Object? json) {
  if (json is Map<String, Object?>) {
    return json;
  }
  if (json is Map) {
    return json.map<String, Object?>((Object? key, Object? value) => MapEntry<String, Object?>(key.toString(), value));
  }
  return const <String, Object?>{};
}

List<Object?> _asList(Object? json) => json is List ? json : const <Object?>[];

/// 分区列表失效通知。
///
/// 插件站点没有现成的「数据变了」信号：用户在分区房间页发现某个分区是空的，
/// 这个结论只有 [AngelPluginLiveSite] 知道，而分区页可能是后台存活的状态。
/// 用一个极轻量的监听器把「哪个平台的分区变了」传过去，分区页据此重新拉取，
/// 比等下一轮进页刷新更符合直觉。
abstract final class AngelAreaInvalidation {
  static final Set<void Function(String siteId)> _listeners = <void Function(String siteId)>{};

  static void addListener(void Function(String siteId) listener) => _listeners.add(listener);

  static void removeListener(void Function(String siteId) listener) => _listeners.remove(listener);

  static void notify(String siteId) {
    for (final void Function(String siteId) listener in _listeners.toList(growable: false)) {
      listener(siteId);
    }
  }
}
