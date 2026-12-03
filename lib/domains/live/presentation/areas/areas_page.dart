import 'areas_grid_view.dart';

import 'package:remixicon/remixicon.dart';
import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/platform/glass_nav_bar.dart';
import 'package:pure_live/core/widgets/common_appbar_actions.dart';
import 'package:pure_live/domains/live/presentation/areas/areas_controller.dart';
import 'package:pure_live/domains/live/data/platforms/sites.dart';
import 'package:pure_live/domains/live/presentation/widgets/platform_dropdown_selector.dart';

class AreasPage extends GetView<AreasController> {
  const AreasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraint) {
        return Obx(() {
          final availableSitesList = Sites().availableSites();
          if (availableSitesList.isEmpty) return const Scaffold();

          bool showAction = Get.width <= 680;

          return Scaffold(
            appBar: AppBar(
              centerTitle: false,
              leading: showAction && MenuButton.hasItems
                  ? const MenuButton()
                  : null,
              actions: showAction ? [CommonAppBarActions()] : null,
              title: Text(i18n('areas_title')),
            ),
            body: Column(
              children: <Widget>[
                PlatformDropdownSelector(
                  sites: availableSitesList,
                  controller: controller.tabController,
                ),
                Expanded(
                  child: TabBarView(
                    controller: controller.tabController,
                    // Platform changes are handled by the dropdown. Keep the
                    // outer page stationary so category grids keep their own
                    // horizontal gesture handling.
                    physics: const NeverScrollableScrollPhysics(),
                    children: availableSitesList
                        .map((e) => AreaGridView(e.id))
                        .toList(),
                  ),
                ),
              ],
            ),
            floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
            floatingActionButton: Padding(
              // 鸿蒙走原生悬浮底栏：这颗「关注分区」按钮必须抬到胶囊之上，
              // 否则会和玻璃叠在一起，压住导航文字。
              padding: EdgeInsets.only(
                bottom: Get.width > 680
                    ? 24
                    : (GlassNavBar.isSupported ? GlassNavBar.contentInset : 0),
                right: 0,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface
                      .withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.15),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Get.toNamed(RoutePath.kFavoriteAreas),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: kMinInteractiveDimension,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Remix.heart_add_2_line,
                              size: 16,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              i18n("favorite_areas"),
                              style: AppTextStyles.t12Bold.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        });
      },
    );
  }
}
