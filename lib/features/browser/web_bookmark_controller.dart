import 'package:pure_live/core/index.dart';
import 'package:pure_live/features/browser/web_bookmark.dart';

class WebBookmarkController extends GetxController {
  final Rx<List<WebBookmark>> bookmarks = hiveObject(
    'webBookmarks',
    <WebBookmark>[],
    fromJson: (json) => (json['list'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => WebBookmark.fromJson(Map<String, dynamic>.from(item)))
        .where((item) => item.url.isNotEmpty)
        .toList(),
    toJson: (items) => {'list': items.map((item) => item.toJson()).toList()},
  );

  bool isBookmarked(String url) {
    final key = normalizeBookmarkUrl(url);
    return bookmarks.v.any((item) => normalizeBookmarkUrl(item.url) == key);
  }

  void toggle({required String title, required String url, String? favicon}) {
    final key = normalizeBookmarkUrl(url);
    final items = List<WebBookmark>.from(bookmarks.v);
    final index = items.indexWhere((item) => normalizeBookmarkUrl(item.url) == key);
    if (index >= 0) {
      items.removeAt(index);
    } else {
      items.insert(
        0,
        WebBookmark(
          id: key,
          title: title.trim().isEmpty ? url : title.trim(),
          url: key,
          favicon: favicon,
          createdAt: DateTime.now(),
        ),
      );
    }
    bookmarks.v = items;
  }

  void updateBookmark(WebBookmark bookmark) {
    final items = List<WebBookmark>.from(bookmarks.v);
    final index = items.indexWhere((item) => item.id == bookmark.id);
    if (index < 0) return;
    items[index] = bookmark.copyWith(url: normalizeBookmarkUrl(bookmark.url));
    bookmarks.v = items;
  }

  void remove(WebBookmark bookmark) {
    bookmarks.v = bookmarks.v.where((item) => item.id != bookmark.id).toList();
  }

  List<WebBookmark> filter({String query = '', String? group}) {
    final term = query.trim().toLowerCase();
    return bookmarks.v.where((item) {
      final matchesGroup = group == null || item.group == group;
      final matchesTerm =
          term.isEmpty || item.title.toLowerCase().contains(term) || item.url.toLowerCase().contains(term);
      return matchesGroup && matchesTerm;
    }).toList();
  }

  List<String> get groups =>
      bookmarks.v.map((item) => item.group).where((group) => group.isNotEmpty).toSet().toList()..sort();
}

extension on WebBookmark {
  WebBookmark copyWith({String? url}) =>
      WebBookmark(id: id, title: title, url: url ?? this.url, favicon: favicon, group: group, createdAt: createdAt);
}
