import 'package:flutter/material.dart';
import 'package:pure_live/core/index.dart';
import 'package:pure_live/features/browser/web_bookmark.dart';
import 'package:pure_live/features/browser/web_bookmark_controller.dart';

class BookmarksPage extends StatefulWidget {
  const BookmarksPage({super.key, required this.controller});
  final WebBookmarkController controller;

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  final _search = TextEditingController();
  String? _group;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(i18n('browser_bookmarks'))),
    body: AnimatedBuilder(
      animation: widget.controller.bookmarks,
      builder: (context, _) {
        final items = widget.controller.filter(query: _search.text, group: _group);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: i18n('search'),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (widget.controller.groups.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(i18n('all')),
                        selected: _group == null,
                        onSelected: (_) => setState(() => _group = null),
                      ),
                    ),
                    for (final group in widget.controller.groups)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text(group),
                          selected: _group == group,
                          onSelected: (_) => setState(() => _group = group),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: items.isEmpty
                  ? Center(child: Text(i18n('browser_bookmarks_empty')))
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return Dismissible(
                          key: ValueKey(item.id),
                          background: Container(color: Theme.of(context).colorScheme.error),
                          onDismissed: (_) => widget.controller.remove(item),
                          child: ListTile(
                            leading: const Icon(Icons.language),
                            title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              item.group.isEmpty ? item.url : '${item.group} · ${item.url}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => Navigator.pop(context, item.url),
                            trailing: IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: i18n('edit'),
                              onPressed: () => _editGroup(item),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    ),
  );

  Future<void> _editGroup(WebBookmark item) async {
    final group = await showDialog<String>(
      context: context,
      builder: (context) => _GroupDialog(initial: item.group),
    );
    if (group != null)
      widget.controller.updateBookmark(
        WebBookmark(
          id: item.id,
          title: item.title,
          url: item.url,
          favicon: item.favicon,
          group: group,
          createdAt: item.createdAt,
        ),
      );
  }
}

/// 分组编辑弹窗。控制器由弹窗自己释放，避免退场动画期间引用已 dispose 的控制器。
class _GroupDialog extends StatefulWidget {
  const _GroupDialog({required this.initial});

  final String initial;

  @override
  State<_GroupDialog> createState() => _GroupDialogState();
}

class _GroupDialogState extends State<_GroupDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(i18n('browser_bookmark_group')),
    content: TextField(
      controller: _text,
      autofocus: true,
      decoration: InputDecoration(hintText: i18n('browser_bookmark_group_hint')),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(i18n('cancel'))),
      FilledButton(onPressed: () => Navigator.pop(context, _text.text.trim()), child: Text(i18n('save'))),
    ],
  );
}
