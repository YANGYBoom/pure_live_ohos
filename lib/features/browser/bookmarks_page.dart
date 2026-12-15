import 'dart:async';

import 'package:pure_live/core/index.dart';
import 'package:pure_live/features/browser/browser_import_sheet.dart';
import 'package:pure_live/features/browser/browser_site_controller.dart';
import 'package:pure_live/features/browser/web_bookmark.dart';
import 'package:pure_live/features/browser/web_bookmark_controller.dart';

class BookmarksPage extends StatefulWidget {
  const BookmarksPage({super.key, required this.controller, this.autoImport = false});
  final WebBookmarkController controller;
  final bool autoImport;

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  final _search = TextEditingController();
  String? _group;

  /// 展开的文件夹路径；默认全部收起，只列文件夹和数量。
  final Set<String> _expandedGroups = {};

  @override
  void initState() {
    super.initState();
    if (widget.autoImport) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_importBookmarks());
      });
    }
  }

  Future<void> _importBookmarks() async {
    final count = await showBrowserImportSheet(
      context: context,
      title: i18n('browser_import_bookmarks'),
      hint: i18n('browser_import_bookmarks_hint'),
      confirmLabel: i18n('import_action'),
      emptyMessage: i18n('browser_import_bookmarks_empty'),
      extensions: const ['html', 'htm', 'json', 'txt'],
      onImport: widget.controller.importText,
    );
    if (count != null && count > 0 && mounted) {
      ToastUtil.show(i18n('browser_import_bookmarks_done', args: {'count': '$count'}));
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(i18n('browser_bookmarks')),
      actions: [
        IconButton(
          tooltip: i18n('browser_import_bookmarks'),
          onPressed: () => unawaited(_importBookmarks()),
          icon: const Icon(Icons.file_download_outlined),
        ),
      ],
    ),
    body: AnimatedBuilder(
      animation: widget.controller.bookmarks,
      builder: (context, _) {
        final groups = widget.controller.groups;
        // 文件夹被重命名或删除后，当前筛选自动回到「全部」。
        final activeGroup = _group != null && groups.contains(_group) ? _group : null;
        final searching = _search.text.trim().isNotEmpty;
        final items = widget.controller.filter(query: _search.text, group: activeGroup);
        final grouped = activeGroup == null && !searching;
        final rows = _buildRows(items, grouped: grouped);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: i18n('search'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (groups.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(i18n('all')),
                        selected: activeGroup == null,
                        onSelected: (_) => setState(() => _group = null),
                      ),
                    ),
                    for (final group in groups)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text(group, maxLines: 1, overflow: TextOverflow.ellipsis),
                          selected: activeGroup == group,
                          onSelected: (_) => setState(() => _group = group),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Text(
                        i18n('browser_bookmarks_empty'),
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.builder(
                      // 内容不足一屏时也保持回弹反馈，避免出现无边界下拉的手感。
                      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        return switch (row) {
                          _FolderRow folder => _folderHeader(context, folder),
                          _BookmarkRow bookmark => _bookmarkTile(context, bookmark.item, grouped: grouped),
                        };
                      },
                    ),
            ),
          ],
        );
      },
    ),
  );

  List<_Row> _buildRows(List<WebBookmark> items, {required bool grouped}) {
    if (!grouped) return items.map(_BookmarkRow.new).toList();
    final buckets = <String, List<WebBookmark>>{};
    for (final item in items) {
      buckets.putIfAbsent(item.group, () => []).add(item);
    }
    final paths = buckets.keys.toList()
      ..sort((a, b) {
        if (a.isEmpty) return 1;
        if (b.isEmpty) return -1;
        return a.compareTo(b);
      });
    return [
      for (final path in paths) ...[
        _FolderRow(path: path, count: buckets[path]!.length),
        if (_expandedGroups.contains(path))
          for (final item in buckets[path]!) _BookmarkRow(item),
      ],
    ];
  }

  Widget _folderHeader(BuildContext context, _FolderRow row) {
    final theme = Theme.of(context);
    final expanded = _expandedGroups.contains(row.path);
    // 不用 InkWell：展开收起时不要留下按压高亮/水波纹背景。
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        if (expanded) {
          _expandedGroups.remove(row.path);
        } else {
          _expandedGroups.add(row.path);
        }
      }),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Row(
          children: [
            Icon(
              expanded ? Icons.folder_open_rounded : Icons.folder_outlined,
              size: 18,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                row.path.isEmpty ? i18n('browser_bookmarks_ungrouped') : row.path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            Text('${row.count}', style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(width: 4),
            Icon(
              expanded ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_right_rounded,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            if (row.path.isEmpty)
              const SizedBox(width: 12)
            else
              PopupMenuButton<String>(
                tooltip: i18n('browser_more'),
                icon: const Icon(Icons.more_vert_rounded, size: 20),
                onSelected: (value) {
                  if (value == 'rename') unawaited(_renameFolder(row.path));
                  if (value == 'delete') unawaited(_deleteFolder(row.path));
                },
                itemBuilder: (context) => [
                  PopupMenuItem(value: 'rename', child: Text(i18n('browser_bookmark_folder_rename'))),
                  PopupMenuItem(value: 'delete', child: Text(i18n('browser_bookmark_folder_delete'))),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _bookmarkTile(BuildContext context, WebBookmark item, {required bool grouped}) {
    final theme = Theme.of(context);
    return Dismissible(
      key: ValueKey('bookmark-${item.id}-${item.group}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: theme.colorScheme.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_outline, color: theme.colorScheme.onError),
      ),
      onDismissed: (_) => widget.controller.remove(item),
      child: ListTile(
        leading: Icon(Icons.language_rounded, color: theme.colorScheme.onSurfaceVariant),
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          grouped || item.group.isEmpty ? item.url : '${item.group} · ${item.url}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => Navigator.pop(context, item.url),
        trailing: IconButton(
          icon: const Icon(Icons.edit_outlined),
          tooltip: i18n('edit'),
          onPressed: () => unawaited(_editBookmark(item)),
        ),
      ),
    );
  }

  Future<void> _editBookmark(WebBookmark item) async {
    final updated = await showModalBottomSheet<WebBookmark>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (_) => _BookmarkEditDialog(bookmark: item),
    );
    if (updated != null) widget.controller.updateBookmark(updated);
  }

  Future<void> _renameFolder(String path) async {
    final next = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      builder: (_) => _FolderRenameDialog(initial: path),
    );
    if (next == null) return;
    final normalized = _normalizeGroupPath(next);
    if (normalized.isEmpty || normalized == path) return;
    widget.controller.renameGroup(path, normalized);
  }

  Future<void> _deleteFolder(String path) async {
    final confirmed =
        await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
          builder: (sheetContext) => SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          i18n('browser_bookmark_folder_delete'),
                          style: Theme.of(sheetContext).textTheme.titleMedium,
                        ),
                      ),
                      IconButton.filledTonal(
                        onPressed: () => Navigator.pop(sheetContext, false),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(i18n('browser_bookmark_folder_delete_confirm')),
                  ),
                  FilledButton(onPressed: () => Navigator.pop(sheetContext, true), child: Text(i18n('confirm'))),
                ],
              ),
            ),
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    widget.controller.removeGroup(path);
    ToastUtil.show(i18n('browser_bookmark_folder_deleted'));
  }

  String _normalizeGroupPath(String path) =>
      path.split('/').map((part) => part.trim()).where((part) => part.isNotEmpty).join('/');
}

sealed class _Row {
  const _Row();
}

class _FolderRow extends _Row {
  const _FolderRow({required this.path, required this.count});
  final String path;
  final int count;
}

class _BookmarkRow extends _Row {
  const _BookmarkRow(this.item);
  final WebBookmark item;
}

/// 编辑网页收藏：区分网页（名称、网址、所属文件夹）与文件夹（重命名/删除）。
class _BookmarkEditDialog extends StatefulWidget {
  const _BookmarkEditDialog({required this.bookmark});

  final WebBookmark bookmark;

  @override
  State<_BookmarkEditDialog> createState() => _BookmarkEditDialogState();
}

class _BookmarkEditDialogState extends State<_BookmarkEditDialog> {
  late final TextEditingController _title = TextEditingController(text: widget.bookmark.title);
  late final TextEditingController _url = TextEditingController(text: widget.bookmark.url);
  late final TextEditingController _group = TextEditingController(text: widget.bookmark.group);

  bool get _valid => _title.text.trim().isNotEmpty && BrowserControllerAddress.parse(_url.text) != null;

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _group.dispose();
    super.dispose();
  }

  void _submit() {
    final url = BrowserControllerAddress.parse(_url.text);
    if (url == null || _title.text.trim().isEmpty) return;
    final group = _group.text.split('/').map((part) => part.trim()).where((part) => part.isNotEmpty).join('/');
    Navigator.pop(context, widget.bookmark.copyWith(title: _title.text.trim(), url: url, group: group));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none);
    InputDecoration decoration(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.4)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      isDense: true,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      i18n('browser_bookmark_edit'),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _title,
                autocorrect: false,
                enableSuggestions: false,
                decoration: decoration(i18n('browser_bookmark_name')),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _url,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                decoration: decoration(i18n('browser_url_label'), hint: 'https://'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _group,
                autocorrect: false,
                enableSuggestions: false,
                decoration: decoration(i18n('browser_bookmark_folder'), hint: i18n('browser_bookmark_folder_hint')),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _valid ? _submit : null,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: Text(i18n('save')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 文件夹重命名弹窗。
class _FolderRenameDialog extends StatefulWidget {
  const _FolderRenameDialog({required this.initial});

  final String initial;

  @override
  State<_FolderRenameDialog> createState() => _FolderRenameDialogState();
}

class _FolderRenameDialogState extends State<_FolderRenameDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(i18n('browser_bookmark_folder_rename'), style: Theme.of(context).textTheme.titleMedium),
                ),
                IconButton.filledTonal(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
              ],
            ),
            TextField(
              controller: _text,
              decoration: InputDecoration(hintText: i18n('browser_bookmark_folder_rename_hint')),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(context, _text.text.trim()), child: Text(i18n('save'))),
          ],
        ),
      ),
    ),
  );
}
