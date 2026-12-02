import 'dart:convert';

import 'package:dio/dio.dart';

/// Angel Live 在线插件源里的一条记录。
///
/// 官方目录接口（`/api/plugins`）只给元数据，真正能装的是「安装源」JSON 里的
/// `zipURL` / `zipURLs`；两种 JSON 字段基本一致，所以统一按宽松方式解析。
class AngelRemotePlugin {
  const AngelRemotePlugin({
    required this.pluginId,
    required this.version,
    required this.platformName,
    this.description = '',
    this.zipURL = '',
    this.sha256 = '',
    this.iconURL = '',
    this.authRequired = false,
    this.capabilities = const <String>[],
  });

  final String pluginId;
  final String version;
  final String platformName;
  final String description;
  final String zipURL;
  final String sha256;
  final String iconURL;
  final bool authRequired;

  /// 能力位里状态为 available 的项：playback / danmaku / search / categories …
  final List<String> capabilities;

  bool get canInstall => zipURL.isNotEmpty;

  String get displayName => platformName.trim().isEmpty ? pluginId : platformName.trim();

  static AngelRemotePlugin? tryParse(Object? value, {Uri? sourceBase}) {
    if (value is! Map) {
      return null;
    }
    final Map<String, dynamic> json = value.map<String, dynamic>(
      (Object? key, Object? item) => MapEntry<String, dynamic>('$key', item),
    );
    final String pluginId = '${json['pluginId'] ?? ''}'.trim();
    final String version = '${json['version'] ?? ''}'.trim();
    if (pluginId.isEmpty || version.isEmpty) {
      return null;
    }
    final List<String> zipURLs = <String>[
      if (json['zipURL'] is String) '${json['zipURL']}'.trim(),
      if (json['zipURLs'] is List)
        for (final Object? item in json['zipURLs'] as List)
          if (item is String) item.trim(),
    ].where((String item) => item.isNotEmpty).toList();
    final Map<String, dynamic> auth = json['auth'] is Map
        ? (json['auth'] as Map).map<String, dynamic>((Object? k, Object? v) => MapEntry<String, dynamic>('$k', v))
        : <String, dynamic>{};
    final List<String> capabilities = <String>[];
    final Object? caps = json['capabilities'];
    if (caps is Map) {
      caps.forEach((Object? key, Object? value) {
        if (value is Map && '${value['status']}'.trim().toLowerCase() == 'available') {
          capabilities.add('$key');
        }
      });
    }
    final String icon = '${json['iconURL'] ?? ''}'.trim();
    final String sha = '${json['sha256'] ?? ''}'.trim().toLowerCase();
    String zipURL = zipURLs.isEmpty ? '' : zipURLs.first;
    // 目录接口不带 zip 地址；plugins.carsonn.works 的正式包有稳定的直链规则
    // （/zips/<id>/<version>.zip?sha256=…），只有这个站点做自动补齐。
    final String host = sourceBase?.host.toLowerCase() ?? '';
    final bool isCarsonn = host == 'carsonn.works' || host.endsWith('.carsonn.works');
    if (zipURL.isEmpty && sha.isNotEmpty && isCarsonn && sourceBase != null) {
      zipURL = '${sourceBase.origin}/zips/$pluginId/$version.zip?sha256=$sha';
    }
    return AngelRemotePlugin(
      pluginId: pluginId,
      version: version,
      platformName: '${json['platformName'] ?? json['displayName'] ?? ''}',
      description: '${json['platformDescription'] ?? ''}',
      zipURL: zipURL,
      sha256: sha,
      iconURL: icon,
      authRequired: auth['required'] == true,
      capabilities: capabilities,
    );
  }
}

/// 一个 Angel Live 安装源（`https://…/s/<key>.json`）。
class AngelRemoteSource {
  const AngelRemoteSource({required this.name, required this.url, required this.plugins});

  static const String _officialSourceOrigin = 'https://plugins.carsonn.works';

  final String name;
  final String url;
  final List<AngelRemotePlugin> plugins;

  List<AngelRemotePlugin> get installable =>
      plugins.where((AngelRemotePlugin plugin) => plugin.canInstall).toList();

  /// 支持三种输入：
  /// - 安装源 JSON：`https://…/s/xxxx.json`
  /// - 目录接口：`https://…/api/plugins` 或站点根地址（会自动补 `/api/plugins`）
  /// - 深链：`angellive://install-source?source=<urlencoded URL>`
  static Future<AngelRemoteSource> load(String input, {Dio? dio}) async {
    final Uri uri = _resolveInput(input);
    final Dio client = dio ?? Dio();
    final Response<dynamic> response = await client.get<dynamic>(
      uri.toString(),
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: true,
        validateStatus: (int? status) => status != null && status >= 200 && status < 300,
      ),
    );
    final Object? decoded = response.data is String ? jsonDecode(response.data as String) : response.data;
    if (decoded is! Map) {
      throw const FormatException('插件源不是 JSON 对象');
    }
    final List<Object?> rawPlugins = decoded['plugins'] is List ? decoded['plugins'] as List : const <Object?>[];
    if (rawPlugins.isEmpty) {
      throw const FormatException('插件源里没有任何插件');
    }
    final List<AngelRemotePlugin> plugins = <AngelRemotePlugin>[
      for (final Object? raw in rawPlugins)
        if (AngelRemotePlugin.tryParse(raw, sourceBase: uri) != null)
          AngelRemotePlugin.tryParse(raw, sourceBase: uri)!,
    ]..sort((AngelRemotePlugin a, AngelRemotePlugin b) => a.pluginId.compareTo(b.pluginId));
    final String name = '${decoded['sourceName'] ?? ''}'.trim();
    return AngelRemoteSource(
      name: name.isEmpty ? uri.host : name,
      url: uri.toString(),
      plugins: plugins,
    );
  }

  static Uri _resolveInput(String input) {
    final String trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('请填写插件源地址');
    }
    if (trimmed.startsWith('angellive://')) {
      final Uri deepLink = Uri.parse(trimmed);
      final String? source = deepLink.queryParameters['source'];
      if (source == null || source.trim().isEmpty) {
        throw const FormatException('安装链接里没有 source 参数');
      }
      final String value = Uri.decodeComponent(source.trim());
      if (value.startsWith('http://') || value.startsWith('https://')) {
        return Uri.parse(value);
      }
      if (RegExp(r'^[A-Za-z0-9_-]{4,64}$').hasMatch(value)) {
        // 官方短链只有 key，站点固定；完整深链仍然优先，不受这里影响。
        return Uri.parse('$_officialSourceOrigin/s/$value.json');
      }
      throw const FormatException('短链安装源需要先展开成完整 URL');
    }
    final Uri? parsed = Uri.tryParse(trimmed);
    if (parsed == null) {
      throw const FormatException('无法解析插件源地址');
    }
    if (parsed.scheme == 'http' || parsed.scheme == 'https') {
      final String path = parsed.path.toLowerCase();
      if (path.endsWith('.json')) {
        return parsed;
      }
      if (path.contains('/api/plugins')) {
        return parsed;
      }
      // 站点根地址：官方目录接口。注意它通常不带 zipURL，只适合看有哪些插件。
      return Uri(scheme: parsed.scheme, host: parsed.host, port: parsed.hasPort ? parsed.port : null, path: '/api/plugins');
    }
    throw const FormatException('只支持 http/https 链接或 angellive:// 安装链接');
  }
}
