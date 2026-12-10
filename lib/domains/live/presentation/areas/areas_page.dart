import 'areas_grid_view.dart';

import 'package:remixicon/remixicon.dart';
import 'package:pure_live/core/index.dart';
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
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  tooltip: i18n('favorite_areas'),
                  onPressed: () => Get.toNamed(RoutePath.kFavoriteAreas),
                  icon: const Icon(Remix.heart_add_2_line),
                ),
                if (showAction) const CommonAppBarActions(),
              ],
              title: Text(i18n('areas_title')),
            ),
            body: Column(
              children: <Widget>[
                PlatformDropdownSelector(sites: availableSitesList, controller: controller.tabController),
                Expanded(
                  child: TabBarView(
                    controller: controller.tabController,
                    // Platform changes are handled by the dropdown. Keep the
                    // outer page stationary so category grids keep their own
                    // horizontal gesture handling.
                    physics: const NeverScrollableScrollPhysics(),
                    children: availableSitesList.map((e) => AreaGridView(e.id)).toList(),
                  ),
                ),
              ],
            ),
          );
        });
      },
    );
  }
}
