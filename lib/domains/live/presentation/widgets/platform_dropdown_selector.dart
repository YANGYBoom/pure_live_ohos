import 'package:flutter/material.dart';
import 'package:pure_live/core/widgets/scrollable_tab_bar.dart';
import 'package:pure_live/core/utils/i18n.dart';
import 'package:pure_live/domains/live/data/platforms/sites.dart';
import 'package:pure_live/domains/live/presentation/widgets/platform_tab.dart';

/// Visible platform filters with a full picker for long platform lists.
///
/// The strip owns its 16 px content gutter. Most call sites drop it straight
/// into a column or an AppBar bottom, with no wrapper of their own, so the
/// gutter has to live here. A caller that also insets it horizontally will
/// double the gutter and push the first chip to 32 px - see the alignment test
/// in `areas_page_alignment_test.dart`.
class PlatformDropdownSelector extends StatelessWidget {
  const PlatformDropdownSelector({super.key, required this.sites, required this.controller});

  final List<Site> sites;
  final TabController controller;

  /// Horizontal inset applied by the tab strip itself.
  ///
  /// A page that already insets its content must not inset this widget again.
  static const double contentInset = 16;

  static double heightFor(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(14) * 1.4 + 24).clamp(52.0, double.infinity);

  Future<void> _choosePlatform(BuildContext context) async {
    if (sites.length <= 1) return;
    final colors = Theme.of(context).colorScheme;
    final index = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      i18nOr('platform_picker_title', '选择直播平台'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: sites.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) => ListTile(
                  key: ValueKey('platform_picker_${sites[index].id}'),
                  selected: index == controller.index,
                  selectedTileColor: colors.primaryContainer,
                  leading: PlatformLogo(site: sites[index], size: 28),
                  title: Text(sites[index].name),
                  trailing: index == controller.index ? Icon(Icons.check_circle_rounded, color: colors.primary) : null,
                  onTap: () => Navigator.of(sheetContext).pop(index),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (context.mounted && index != null && index >= 0 && index < controller.length) {
      controller.animateTo(index, curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (sites.isEmpty || controller.length == 0) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final height = heightFor(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(
              child: ScrollableTabBar(
                controller: controller,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                padding: const EdgeInsets.symmetric(horizontal: contentInset),
                labelPadding: EdgeInsets.zero,
                indicator: const BoxDecoration(),
                indicatorPadding: EdgeInsets.zero,
                dividerHeight: 0,
                dividerColor: Colors.transparent,
                // The tab's default InkWell overlay is rectangular. The chip
                // below owns the selected background, so forwarding the
                // overlay would briefly render a second square selection while
                // a pointer is pressed or a tab animation is settling.
                overlayColor: ScrollableTabBar.noSelectionOverlay,
                splashFactory: ScrollableTabBar.noSelectionSplash,
                tabs: List.generate(sites.length, (index) {
                  final selected = index == controller.index;
                  return Tab(
                    height: height,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: selected ? colors.primaryContainer : colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PlatformLogo(site: sites[index], size: 18),
                            const SizedBox(width: 7),
                            Text(
                              sites[index].name,
                              style: const TextStyle(fontSize: 14, height: 1.4).copyWith(
                                color: selected ? colors.onPrimaryContainer : colors.onSurfaceVariant,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            if (sites.length > 1)
              IconButton(
                tooltip: i18nOr('platform_picker_title', '选择直播平台'),
                onPressed: () => _choosePlatform(context),
                icon: const Icon(Icons.tune_rounded, size: 20),
              ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}
