import 'popular_grid_view.dart';

import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/widgets/common_appbar_actions.dart';
import 'package:pure_live/domains/live/presentation/popular/popular_controller.dart';
import 'package:pure_live/domains/live/presentation/widgets/platform_dropdown_selector.dart';
import 'package:pure_live/features/source_check/source_check_auto_runner.dart';
import 'package:pure_live/features/source_check/source_check_background_banner.dart';

class PopularPage extends GetView<PopularController> {
  const PopularPage({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraint) {
        return Obx(() {
          final bool showAction = Get.width <= 680;
          final sites = controller.sites;
          // 读一次后台检测状态：开始/结束时整个页面重建，状态条高度随之变化。
          final bool sourceCheckBackgroundRunning = SourceCheckAutoRunner.instance.running.value;

          if (sites.isEmpty) {
            return const Scaffold();
          }

          final colors = Theme.of(context).colorScheme;
          final searchStyle = Theme.of(context).textTheme.bodyMedium;
          final searchHeight =
              (MediaQuery.textScalerOf(context).scale(searchStyle?.fontSize ?? 14) * (searchStyle?.height ?? 1.4))
                  .clamp(20.0, double.infinity) +
              28;
          // 后台静默检测进行时，在平台标签下方留出状态条的高度。
          final double bannerHeight = sourceCheckBackgroundRunning ? SourceCheckBackgroundBanner.height : 0;
          return Scaffold(
            appBar: AppBar(
              centerTitle: false,
              scrolledUnderElevation: 0,
              surfaceTintColor: Colors.transparent,
              automaticallyImplyLeading: false,
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.play_circle_fill_rounded, color: colors.primary, size: 28),
                  const SizedBox(width: 8),
                  const Text('Pure Live', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.6)),
                ],
              ),
              actions: showAction ? [const CommonAppBarActions()] : null,
              bottom: PreferredSize(
                preferredSize: Size.fromHeight(
                  searchHeight + 14 + PlatformDropdownSelector.heightFor(context) + bannerHeight,
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: Material(
                        color: colors.surfaceContainer,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Get.toNamed(RoutePath.kSearch),
                          child: SizedBox(
                            height: searchHeight,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              child: Row(
                                children: [
                                  Icon(Icons.search_rounded, color: colors.onSurfaceVariant, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      i18n('home_search_hint'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodyMedium
                                          ?.copyWith(color: colors.onSurfaceVariant),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    PlatformDropdownSelector(
                      key: const ValueKey('popular-platform-tabs'),
                      sites: sites,
                      controller: controller.tabController,
                    ),
                    const SourceCheckBackgroundBanner(),
                  ],
                ),
              ),
            ),
            body: TabBarView(
              controller: controller.tabController,
              physics: const PureLiveBoundedScrollPhysics(),
              children: sites.map((site) => PopularGridView(site.id)).toList(),
            ),
          );
        });
      },
    );
  }
}
