class WebBookmark {
  const WebBookmark({
    required this.id,
    required this.title,
    required this.url,
    this.favicon,
    this.group = '',
    required this.createdAt,
  });

  final String id;
  final String title;
  final String url;
  final String? favicon;
  final String group;
  final DateTime createdAt;

  factory WebBookmark.fromJson(Map<String, dynamic> json) => WebBookmark(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    url: json['url'] as String? ?? '',
    favicon: json['favicon'] as String?,
    group: json['group'] as String? ?? '',
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'url': url,
    'favicon': favicon,
    'group': group,
    'createdAt': createdAt.toIso8601String(),
  };
}

String normalizeBookmarkUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) return url.trim();
  final normalized = uri.replace(fragment: '').replace(path: uri.path == '/' ? '' : uri.path);
  return normalized.toString();
}
