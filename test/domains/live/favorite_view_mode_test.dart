import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:pure_live/core/config/app_settings_controller.dart';
import 'package:pure_live/core/config/danmaku_settings_controller.dart';
import 'package:pure_live/core/config/font_settings_controller.dart';
import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/storage/hive_pref_util.dart';
import 'package:pure_live/domains/live/data/favorite_room_controller.dart';
import 'package:pure_live/domains/live/data/platforms/sites.dart';
import 'package:pure_live/domains/live/presentation/favorite/favorite_room_list_row.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : true,
    );
    await EasyLocalization.ensureInitialized();
    await Hive.openBox<dynamic>('app_settings', bytes: Uint8List(0));
    await HivePrefUtil.init();
    Get.testMode = true;
    Get.delete<SettingsService>(force: true);
    Get.put(SettingsService(), permanent: true);
    Get.put(AppSettingsController(), permanent: true);
    Get.put(DanmakuSettingsController(), permanent: true);
    Get.put(FontSettingsController(), permanent: true);
    // 列表行的星标入口读关注集合，必须像 initial_services 那样先注册控制器。
    Get.put(FavoriteRoomController(), permanent: true);
  });

  tearDownAll(() async {
    await Hive.close();
  });

  test('关注页视图模式默认列表且可切换并纳入配置序列化', () {
    final settings = SettingsService.to.app;
    expect(settings.favoriteRoomViewMode.v, 'list');
    settings.toggleFavoriteRoomViewMode();
    expect(settings.favoriteRoomViewMode.v, 'grid');
    expect(settings.toJson()['favoriteRoomViewMode'], 'grid');
    final parsed = AppSettingsController.parseConfig({'favoriteRoomViewMode': 'grid'});
    expect(parsed['favoriteRoomViewMode'], 'grid');
    // 非法值回退到列表，避免配置导入后界面进入未知状态。
    expect(AppSettingsController.parseConfig({'favoriteRoomViewMode': 'x'})['favoriteRoomViewMode'], 'list');
    settings.favoriteRoomViewMode.v = 'list';
  });

  testWidgets('关注列表行封面左上角显示平台角标', (tester) async {
    final room = LiveRoom(platform: 'huya', roomId: '1', title: '测试直播', nick: '主播');
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('zh'), Locale('en')],
        path: 'assets/translations',
        fallbackLocale: const Locale('zh'),
        startLocale: const Locale('zh'),
        child: GetMaterialApp(
          locale: const Locale('zh'),
          home: Scaffold(
            body: Center(
              child: SizedBox(width: 360, height: 120, child: FavoriteRoomListRow(room: room)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('favorite-row-platform-badge')), findsOneWidget);
    expect(find.text(platformDisplayName('huya')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
