import 'popular_grid_view.dart';

import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/widgets/common_appbar_actions.dart';
import 'package:pure_live/domains/live/presentation/popular/popular_controller.dart';
import 'package:pure_live/domains/live/presentation/widgets/platform_tab.dart';

class PopularPage extends GetView<PopularController> {
  const PopularPage({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraint) {
        return Obx(() {
          final bool showAction = Get.width <= 680;
          final sites = controller.sites;

          if (sites.isEmpty) {
            return const Scaffold();
          }

          final colors = Theme.of(context).colorScheme;
          return Scaffold(
            appBar: AppBar(
              centerTitle: false,
              scrolledUnderElevation: 0,
              surfaceTintColor: Colors.transparent,
              leading: showAction && MenuButton.hasItems
                  ? const MenuButton()
                  : null,
              title: Text(i18n('live_now')),
              actions: showAction ? [const CommonAppBarActions()] : null,
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(52),
                child: ScrollableTabBar(
                  key: const ValueKey('popular-platform-tabs'),
                  controller: controller.tabController,
                  isScrollable: true,
                  physics: const PureLiveBoundedScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                  indicatorSize: TabBarIndicatorSize.label,
                  indicatorPadding: EdgeInsets.zero,
                  indicator: UnderlineTabIndicator(
                    borderSide: BorderSide(color: colors.primary, width: 3),
                    borderRadius: BorderRadius.circular(2),
                    insets: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  dividerColor: Colors.transparent,
                  labelColor: colors.primary,
                  unselectedLabelColor: colors.onSurfaceVariant,
                  labelStyle: const TextStyle(fontWeight: FontWeight.w700),
                  unselectedLabelStyle: const TextStyle(
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: sites.map((site) => PlatformTab(site: site)).toList(),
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
