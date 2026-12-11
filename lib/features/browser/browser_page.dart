import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/platform/glass_nav_bar.dart';
import 'package:pure_live/features/browser/browser_controller.dart';
import 'package:pure_live/features/browser/browser_site_controller.dart';
import 'package:pure_live/features/browser/bookmarks_page.dart';
import 'package:pure_live/features/browser/icon_library_page.dart';
import 'package:pure_live/features/browser/web_bookmark_controller.dart';

class _InAppBrowserEngine implements BrowserEngine {
  _InAppBrowserEngine(this.webView);

  final InAppWebViewController webView;

  @override
  Future<void> load(Uri uri) => webView.loadUrl(urlRequest: URLRequest(url: WebUri(uri.toString())));

  @override
  Future<void> reload() => webView.reload();

  @override
  Future<bool> canGoBack() => webView.canGoBack();

  @override
  Future<void> goBack() => webView.goBack();

  @override
  Future<bool> canGoForward() => webView.canGoForward();

  @override
  Future<void> goForward() => webView.goForward();

  @override
  Future<String?> getTitle() => webView.getTitle();

  @override
  Future<String?> getUrl() async => (await webView.getUrl())?.toString();

  @override
  Future<void> stopLoading() => webView.stopLoading();

  @override
  Future<void> clearHistory() => webView.clearHistory();

  @override
  void dispose() => webView.dispose();
}

/// 统一用 Android Chrome 的手机 UA，站点才会返回手机版页面。
const _mobileUserAgent =
    'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Mobile Safari/537.36';

class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key, this.initialAddress, this.embedded = false});

  final String? initialAddress;
  final bool embedded;

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  late final BrowserController _browser;
  late final TextEditingController _addressController;
  final FocusNode _addressFocus = FocusNode();
  bool _allowPop = false;
  bool _popScheduled = false;
  bool _showingWebView = false;
  late final WebBookmarkController _bookmarks;
  late final BrowserSiteController _sites;
  final ScrollController _startPageScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _browser = BrowserController(initialAddress: widget.initialAddress);
    _showingWebView = _browser.currentUri != null && !_browser.awaitingFirstPaint;
    _bookmarks = Get.isRegistered<WebBookmarkController>()
        ? Get.find<WebBookmarkController>()
        : Get.put(WebBookmarkController());
    _sites = Get.isRegistered<BrowserSiteController>()
        ? Get.find<BrowserSiteController>()
        : Get.put(BrowserSiteController());
    _addressController = TextEditingController(text: _browser.address);
    _browser.addListener(_syncAddress);
    if (Get.arguments is Map && (Get.arguments as Map)['showBookmarks'] == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openBookmarks());
      });
    }
  }

  void _syncAddress() {
    // 新页面还没开始加载时继续盖住 WebView，否则会先露出上一轮访问的站点。
    final shouldShowWebView = _browser.currentUri != null && !_browser.awaitingFirstPaint;
    if (mounted && shouldShowWebView != _showingWebView) {
      setState(() => _showingWebView = shouldShowWebView);
      // 浏览网页时收起底部原生导航栏，避免压住站点自己的底部弹层/按钮。
      if (GlassNavBar.isSupported) unawaited(GlassNavBar.setVisible(!shouldShowWebView));
    }
    if (_addressFocus.hasFocus) return;
    final value = _browser.address;
    if (_addressController.text != value) {
      _addressController.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
  }

  @override
  void dispose() {
    _browser.removeListener(_syncAddress);
    _browser.dispose();
    if (_showingWebView && GlassNavBar.isSupported) unawaited(GlassNavBar.setVisible(true));
    _addressController.dispose();
    _addressFocus.dispose();
    _startPageScroll.dispose();
    super.dispose();
  }

  Future<void> _submitAddress() async {
    _addressFocus.unfocus();
    await _browser.submitAddress(_addressController.text);
  }

  Future<void> _openBookmarks() async {
    final selected = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => BookmarksPage(controller: _bookmarks)));
    if (selected != null && mounted) await _browser.submitAddress(selected);
  }

  Future<void> _toggleBookmark() async {
    final url = await _browser.engineUrl();
    if (url == null || !mounted) return;
    _bookmarks.toggle(title: _browser.title ?? url, url: url);
    setState(() {});
  }

  Future<void> _closePage() async {
    _addressFocus.unfocus();
    await _browser.showStartPage();
  }

  Future<void> _handleBack() async {
    final disposition = await _browser.requestBack();
    if (disposition == BrowserBackDisposition.closePage) {
      if (widget.embedded) {
        await _browser.showStartPage();
      } else {
        _schedulePop();
      }
    }
  }

  void _schedulePop() {
    if (!mounted || _popScheduled) return;
    _popScheduled = true;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !widget.embedded && _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleBack());
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: _showingWebView ? 0 : null,
          leading: _showingWebView
              ? IconButton(
                  key: const ValueKey('browser-close'),
                  tooltip: i18n('browser_close_page'),
                  onPressed: () => unawaited(_closePage()),
                  icon: const Icon(Icons.close_rounded),
                )
              : null,
          title: _showingWebView ? _buildWebTitle(context) : Text(i18n('browser_title')),
          actions: _showingWebView
              ? _buildWebActions(context)
              : [
                  IconButton(
                    tooltip: i18n('browser_manage_sites'),
                    onPressed: _manageSites,
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
        ),
        // WebView 常驻，起始页盖在上面：重复创建平台视图在这台设备上会重新变白。
        // 新一轮浏览的历史清理由 BrowserController 在加载结束时处理。
        body: Stack(
          children: [
            Positioned.fill(child: _buildWebView(context)),
            if (!_showingWebView)
              Positioned.fill(
                child: ColoredBox(color: Theme.of(context).colorScheme.surface, child: _buildStartPage(context)),
              ),
          ],
        ),
      ),
    );
  }

  /// 网页标题只做展示，不响应点击（改地址统一回起始页搜索框输入）。
  Widget _buildWebTitle(BuildContext context) {
    final theme = Theme.of(context);
    final title = (_browser.title ?? '').trim();
    final address = _browser.address;
    final primary = title.isEmpty ? (address.isEmpty ? i18n('browser_title') : address) : title;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Text(
        primary,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  List<Widget> _buildWebActions(BuildContext context) {
    final bookmarked = _bookmarks.isBookmarked(_browser.address);
    final theme = Theme.of(context);
    return [
      IconButton(
        key: const ValueKey('browser-web-back'),
        tooltip: i18n('browser_back'),
        onPressed: () => unawaited(_handleBack()),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      IconButton(
        key: const ValueKey('browser-bookmark'),
        tooltip: i18n('browser_bookmark_toggle'),
        onPressed: () => unawaited(_toggleBookmark()),
        icon: Icon(
          bookmarked ? Icons.star_rounded : Icons.star_outline_rounded,
          color: bookmarked ? theme.colorScheme.primary : null,
        ),
      ),
      PopupMenuButton<String>(
        tooltip: i18n('browser_more'),
        onSelected: (value) {
          switch (value) {
            case 'reload':
              unawaited(_browser.isLoading ? _browser.stop() : _browser.reload());
            case 'forward':
              unawaited(_browser.goForward());
            case 'bookmarks':
              unawaited(_openBookmarks());
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'reload',
            child: ListTile(
              leading: Icon(_browser.isLoading ? Icons.close_rounded : Icons.refresh_rounded),
              title: Text(i18n(_browser.isLoading ? 'browser_stop' : 'browser_refresh')),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          PopupMenuItem(
            value: 'forward',
            enabled: _browser.canGoForward,
            child: ListTile(
              leading: const Icon(Icons.arrow_forward_rounded),
              title: Text(i18n('browser_forward')),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          PopupMenuItem(
            value: 'bookmarks',
            child: ListTile(
              leading: const Icon(Icons.bookmarks_outlined),
              title: Text(i18n('browser_bookmarks')),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    ];
  }

  Widget _buildWebView(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: InAppWebView(
            onWebViewCreated: (webView) => unawaited(_browser.attachEngine(_InAppBrowserEngine(webView))),
            onLoadStart: (_, url) => _browser.onLoadStart(url?.toString()),
            onLoadStop: (_, url) => unawaited(_browser.onLoadStop(url?.toString())),
            onProgressChanged: (_, progress) => _browser.onProgressChanged(progress),
            onUpdateVisitedHistory: (_, url, _) => _browser.onUrlChanged(url?.toString()),
            onTitleChanged: (_, title) => _browser.setTitle(title),
            onReceivedError: (_, request, _) {
              if (request.isForMainFrame == true) _browser.onLoadFailed();
            },
            onReceivedHttpError: (_, request, response) {
              if (request.isForMainFrame == true && (response.statusCode ?? 0) >= 400) {
                _browser.onLoadFailed();
              }
            },
            shouldOverrideUrlLoading: (_, action) async {
              return await _browser.allowsNavigation(action.request.url?.toString())
                  ? NavigationActionPolicy.ALLOW
                  : NavigationActionPolicy.CANCEL;
            },
            initialSettings: InAppWebViewSettings(
              // OpenHarmony 默认 UA 不在常见站点（谷歌等）的移动端识别名单里，
              // 不指定的话会拿到桌面排版，手机上缩放错位。
              userAgent: _mobileUserAgent,
              javaScriptEnabled: true,
              useShouldOverrideUrlLoading: true,
              domStorageEnabled: true,
              databaseEnabled: true,
              thirdPartyCookiesEnabled: true,
              cacheEnabled: true,
              useWideViewPort: true,
              loadWithOverviewMode: true,
              supportZoom: true,
              builtInZoomControls: true,
              displayZoomControls: false,
              layoutMode: LayoutMode.NONE,
            ),
          ),
        ),
        ListenableBuilder(
          listenable: _browser,
          builder: (context, _) {
            if (!_browser.isLoading || _browser.progress >= 100) return const SizedBox.shrink();
            return Align(
              alignment: Alignment.topCenter,
              child: LinearProgressIndicator(
                value: _browser.progress > 0 ? _browser.progress / 100 : null,
                minHeight: 2,
              ),
            );
          },
        ),
        ListenableBuilder(
          listenable: _browser,
          builder: (context, _) {
            final error = _browser.errorMessage;
            if (error == null) return const SizedBox.shrink();
            return Positioned.fill(
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surface,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.wifi_off_rounded, size: 44, color: Theme.of(context).colorScheme.error),
                        const SizedBox(height: 12),
                        Text(i18n(error), textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => unawaited(_browser.reload()),
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(i18n('browser_refresh')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildStartPage(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      // 起始页和首页各列表同时挂在同一个 PageStorage 桶里，不单独标记的话
      // 会把别的页面滚动位置恢复到这里的短列表上，表现为内容被顶到底部且不回弹。
      key: const PageStorageKey<String>('browser-start-page'),
      controller: _startPageScroll,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        _sectionHeader(context, i18n('browser_sites_title')),
        const SizedBox(height: 8),
        _buildAddressField(context),
        const SizedBox(height: 12),
        Obx(() {
          // 先在这里读取可观察量，LayoutBuilder 的回调晚于 Obx 的依赖收集，
          // 在里面读 Rx 会触发 "improper use of a GetX" 报错。
          final sites = _sites.ordered;
          final preferredColumns = _sites.columns.value;
          final iconSize = _sites.iconSize.value;
          return LayoutBuilder(
            builder: (context, constraints) {
              final columns = _effectiveColumns(constraints.maxWidth, preferredColumns);
              return GridView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: sites.length + 1,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: iconSize + 44,
                ),
                itemBuilder: (context, index) {
                  if (index == sites.length) {
                    return _siteTile(
                      context,
                      Icons.add_rounded,
                      i18n('browser_add_site'),
                      () => _showSiteDialog(),
                      iconSize,
                    );
                  }
                  final site = sites[index];
                  return _siteTile(
                    context,
                    site.pinned ? Icons.push_pin : Icons.language,
                    site.name,
                    () => unawaited(_browser.submitAddress(site.url)),
                    iconSize,
                    site.url,
                    site.iconUrl,
                    () => _showSiteDialog(site),
                  );
                },
              );
            },
          );
        }),
        const SizedBox(height: 12),
        _buildBookmarkSection(context, theme),
      ],
    );
  }

  Widget _sectionHeader(BuildContext context, String title, {Widget? action}) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          ),
          ?action,
        ],
      ),
    );
  }

  Widget _buildAddressField(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          Icon(Icons.search_rounded, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const ValueKey('browser-address-field'),
              controller: _addressController,
              focusNode: _addressFocus,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              enableSuggestions: false,
              maxLines: 1,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: i18n('browser_address_hint'),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              onSubmitted: (_) => unawaited(_submitAddress()),
            ),
          ),
          IconButton(
            key: const ValueKey('browser-address-submit'),
            tooltip: i18n('browser_go'),
            visualDensity: VisualDensity.compact,
            onPressed: () => unawaited(_submitAddress()),
            icon: const Icon(Icons.arrow_forward_rounded, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _buildBookmarkSection(BuildContext context, ThemeData theme) {
    return ListenableBuilder(
      listenable: _bookmarks.bookmarks,
      builder: (context, _) {
        final entries = _bookmarks.bookmarks.v;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionHeader(
              context,
              i18n('browser_bookmarks'),
              action: IconButton(
                tooltip: i18n('browser_bookmarks'),
                visualDensity: VisualDensity.compact,
                onPressed: entries.isEmpty ? null : _openBookmarks,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: 4),
            if (entries.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.bookmark_border_rounded, size: 20, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        i18n('browser_bookmarks_empty'),
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in entries.take(12))
                    ActionChip(
                      avatar: const Icon(Icons.language, size: 18),
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      onPressed: () => unawaited(_browser.submitAddress(entry.url)),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  int _effectiveColumns(double width, int preferred) {
    final maxByWidth = (width / 64).floor().clamp(2, 6);
    return preferred.clamp(2, 6) < maxByWidth ? preferred.clamp(2, 6) : maxByWidth;
  }

  Widget _siteTile(
    BuildContext context,
    IconData icon,
    String title,
    VoidCallback onTap,
    double iconSize, [
    String? siteUrl,
    String iconUrl = '',
    VoidCallback? onLongPress,
  ]) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: iconSize / 2,
            backgroundColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
            child: siteUrl == null
                ? Icon(icon, size: iconSize * 0.45)
                : ClipOval(
                    child: Image.network(
                      iconUrl.isNotEmpty ? iconUrl : 'https://${Uri.tryParse(siteUrl)?.host ?? ''}/favicon.ico',
                      width: iconSize,
                      height: iconSize,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Center(
                        child: Text(
                          title.isEmpty ? '?' : title.characters.first.toUpperCase(),
                          style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  Future<void> _showSiteDialog([BrowserSite? site]) async {
    final result = await showDialog<BrowserSite>(
      context: context,
      builder: (_) => _SiteEditorDialog(site: site),
    );
    if (result != null) {
      _sites.saveSite(name: result.name, url: result.url, iconUrl: result.iconUrl, oldUrl: site?.url);
    }
  }

  Future<void> _manageSites() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.72),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(i18n('browser_manage_sites')),
                trailing: Wrap(
                  children: [
                    IconButton(
                      tooltip: i18n('browser_icon_library'),
                      icon: const Icon(Icons.grid_view_rounded),
                      onPressed: _openIconLibrary,
                    ),
                    IconButton(icon: const Icon(Icons.tune), onPressed: _showLayoutDialog),
                    IconButton(icon: const Icon(Icons.add), onPressed: _showSiteDialog),
                  ],
                ),
              ),
              Expanded(
                child: AnimatedBuilder(
                  animation: _sites.sites,
                  builder: (context, _) {
                    final sites = _sites.ordered;
                    return ReorderableListView.builder(
                      padding: const EdgeInsets.only(bottom: 12),
                      buildDefaultDragHandles: false,
                      itemCount: sites.length,
                      onReorderItem: _sites.moveSite,
                      itemBuilder: (context, index) {
                        final site = sites[index];
                        return ListTile(
                          key: ValueKey(site.url),
                          leading: _siteLeadingIcon(context, site),
                          title: Text(site.name),
                          subtitle: Text(site.url),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: i18n(site.pinned ? 'browser_unpin' : 'browser_pin_to_top'),
                                icon: Icon(site.pinned ? Icons.push_pin : Icons.push_pin_outlined),
                                onPressed: () => _sites.togglePinned(site),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: i18n('edit'),
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => _showSiteDialog(site),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: i18n('delete'),
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _sites.remove(site),
                              ),
                              ReorderableDragStartListener(
                                index: index,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  child: Icon(
                                    Icons.drag_handle_rounded,
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openIconLibrary() =>
      unawaited(Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const IconLibraryPage())));

  Widget _siteLeadingIcon(BuildContext context, BrowserSite site) {
    final theme = Theme.of(context);
    final fallback = Icon(Icons.language, color: theme.colorScheme.onSurfaceVariant);
    final host = Uri.tryParse(site.url)?.host ?? '';
    final iconUrl = site.iconUrl.isNotEmpty ? site.iconUrl : (host.isEmpty ? '' : 'https://$host/favicon.ico');
    if (iconUrl.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(iconUrl, width: 32, height: 32, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback),
    );
  }

  Future<void> _showLayoutDialog() async {
    var columns = _sites.columns.value;
    var iconSize = _sites.iconSize.value;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(i18n('browser_layout_settings')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(i18n('browser_columns')),
                  const Spacer(),
                  DropdownButton<int>(
                    value: columns,
                    items: [
                      2,
                      3,
                      4,
                      5,
                      6,
                    ].map((value) => DropdownMenuItem(value: value, child: Text('$value'))).toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() => columns = value);
                    },
                  ),
                ],
              ),
              Row(
                children: [
                  Text(i18n('browser_icon_size')),
                  Expanded(
                    child: Slider(
                      value: iconSize,
                      min: 40,
                      max: 88,
                      divisions: 12,
                      onChanged: (value) => setDialogState(() => iconSize = value),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(i18n('cancel'))),
            FilledButton(
              onPressed: () {
                _sites.setGrid(columns: columns, iconSize: iconSize);
                Navigator.pop(context);
              },
              child: Text(i18n('save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// 站点编辑弹窗。控制器由本组件自己持有并在 dispose 中释放，
/// 避免弹窗退场动画期间还引用已释放的 TextEditingController。
class _SiteEditorDialog extends StatefulWidget {
  const _SiteEditorDialog({this.site});

  final BrowserSite? site;

  @override
  State<_SiteEditorDialog> createState() => _SiteEditorDialogState();
}

class _SiteEditorDialogState extends State<_SiteEditorDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.site?.name ?? '');
  late final TextEditingController _address = TextEditingController(text: widget.site?.url ?? '');
  late final TextEditingController _icon = TextEditingController(text: widget.site?.iconUrl ?? '');

  bool get _valid => _name.text.trim().isNotEmpty && BrowserControllerAddress.parse(_address.text) != null;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _icon.dispose();
    super.dispose();
  }

  void _submit() {
    final url = BrowserControllerAddress.parse(_address.text);
    if (url == null || _name.text.trim().isEmpty) return;
    Navigator.pop(context, BrowserSite(name: _name.text.trim(), url: url, iconUrl: _icon.text.trim()));
  }

  Future<void> _pickIconFromLibrary() async {
    final url = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const IconLibraryPage(selecting: true)));
    if (url == null || !mounted) return;
    setState(() => _icon.text = url);
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
  }) {
    final theme = Theme.of(context);
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none);
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      autocorrect: false,
      enableSuggestions: false,
      onChanged: onChanged,
      style: theme.textTheme.bodyMedium,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.4)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        isDense: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              i18n(widget.site == null ? 'browser_add_site' : 'browser_edit_site'),
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            _field(controller: _name, label: i18n('browser_site_name'), onChanged: (_) => setState(() {})),
            const SizedBox(height: 12),
            _field(
              controller: _address,
              label: i18n('browser_url_label'),
              hint: 'https://',
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            _field(
              controller: _icon,
              label: i18n('browser_custom_icon_url'),
              hint: 'https://',
              keyboardType: TextInputType.url,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => unawaited(_pickIconFromLibrary()),
                icon: const Icon(Icons.grid_view_rounded, size: 18),
                label: Text(i18n('browser_choose_from_library')),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.pop(context), child: Text(i18n('cancel'))),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _valid ? _submit : null,
                  style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
                  child: Text(i18n('save')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
