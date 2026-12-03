import 'package:flutter/material.dart';
import 'package:pure_live/core/utils/i18n.dart';
import 'package:pure_live/domains/live/data/platforms/sites.dart';
import 'package:pure_live/domains/live/presentation/widgets/platform_tab.dart';

/// A compact current-platform card with a themed picker sheet.
class PlatformDropdownSelector extends StatelessWidget {
  const PlatformDropdownSelector({
    super.key,
    required this.sites,
    required this.controller,
  });

  final List<Site> sites;
  final TabController controller;

  Future<void> _choosePlatform(BuildContext context) async {
    if (sites.length <= 1) return;
    final ColorScheme colors = Theme.of(context).colorScheme;
    final int? selectedIndex = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        final double maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.72;
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Material(
              color: colors.surfaceContainerLow,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            i18nOr('platform_picker_title', '选择直播平台'),
                            style: Theme.of(sheetContext).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton(
                          tooltip: MaterialLocalizations.of(sheetContext)
                              .closeButtonTooltip,
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
                      itemCount: sites.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          const SizedBox(height: 4),
                      itemBuilder: (BuildContext context, int index) {
                        final Site site = sites[index];
                        final bool selected = index == controller.index;
                        return ListTile(
                          key: ValueKey('platform_picker_${site.id}'),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          selected: selected,
                          selectedTileColor: colors.primaryContainer.withValues(
                            alpha: 0.72,
                          ),
                          leading: Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest.withValues(
                                alpha: 0.55,
                              ),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: PlatformLogo(site: site, size: 28),
                          ),
                          title: Text(
                            site.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: selected
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: colors.primary,
                                )
                              : const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.of(sheetContext).pop(index),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (selectedIndex != null &&
        selectedIndex >= 0 &&
        selectedIndex < controller.length) {
      controller.animateTo(selectedIndex, curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (sites.isEmpty || controller.length == 0) return const SizedBox.shrink();
    final ColorScheme colors = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        final int index = controller.index.clamp(0, sites.length - 1).toInt();
        final Site site = sites[index];
        final bool canChange = sites.length > 1;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Material(
            color: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: colors.outlineVariant.withValues(alpha: 0.28),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: canChange ? () => _choosePlatform(context) : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 68),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 10,
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer.withValues(
                            alpha: 0.62,
                          ),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: PlatformLogo(site: site, size: 30),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              site.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              canChange
                                  ? i18nOr(
                                      'platform_picker_hint',
                                      '直播平台 · 点击切换',
                                    )
                                  : i18nOr('platform_picker_single', '当前直播平台'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      if (canChange)
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest.withValues(
                              alpha: 0.52,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
