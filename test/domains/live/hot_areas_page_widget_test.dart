import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:pure_live/core/config/danmaku_settings_controller.dart';
import 'package:pure_live/core/config/font_settings_controller.dart';
import 'package:pure_live/core/config/settings_service.dart';
import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/storage/hive_pref_util.dart';
import 'package:pure_live/domains/live/data/favorite_room_controller.dart';
import 'package:pure_live/domains/live/presentation/hot_areas/hot_areas_controller.dart';
import 'package:pure_live/domains/live/presentation/hot_areas/hot_areas_page.dart';

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    EasyLocalization(
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      path: 'assets/translations',
      fallbackLocale: const Locale('zh', 'CN'),
      // AppTextStyles 从 GetMaterialApp 装的 GetRoot 取全局 context；
      // 裸 MaterialApp 会抛 "GetRoot is not part of the three"。
      child: const GetMaterialApp(home: Scaffold(body: HotAreasPage())),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Box<dynamic> box;
  late FavoriteRoomController favorites;

  setUpAll(() async {
    // easy_localization 存语言偏好用 shared_preferences；测试里给个空实现即可。
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : true,
    );
    await EasyLocalization.ensureInitialized();
    Get.testMode = true;
  });

  setUp(() async {
    box = await Hive.openBox<dynamic>('app_settings', bytes: Uint8List(0));
    await HivePrefUtil.init();

    // GetMaterialApp 卸载时会清掉依赖，每个用例都要重新登记。
    if (!Get.isRegistered<SettingsService>()) Get.put(SettingsService(), permanent: true);
    if (!Get.isRegistered<DanmakuSettingsController>()) {
      Get.put(DanmakuSettingsController(), permanent: true);
    }
    if (!Get.isRegistered<FontSettingsController>()) Get.put(FontSettingsController(), permanent: true);

    favorites = FavoriteRoomController();
    Get.put<FavoriteRoomController>(favorites);
    favorites.hotAreasList.assignAll(<String>['douyu', 'bilibili', 'huya']);
    Get.put<HotAreasController>(HotAreasController());
  });

  tearDown(() async {
    Get.reset();
    await box.clear();
    await box.close();
  });

  testWidgets('平台显示开关会更新 hotAreasList', (WidgetTester tester) async {
    await _pump(tester);

    expect(tester.widgetList<Switch>(find.byType(Switch)).length, greaterThanOrEqualTo(3));
    final Switch before = tester.widget<Switch>(find.byType(Switch).first);
    expect(before.value, isTrue);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(favorites.hotAreasList.length, 2);
    expect(favorites.hotAreasList, isNot(contains('douyu')));
  });

  testWidgets('一键置顶把目标平台移到列表最前面', (WidgetTester tester) async {
    await _pump(tester);

    final Finder topButton = find.byKey(const ValueKey('platform-top-huya'));
    expect(topButton, findsOneWidget);
    await tester.tap(topButton);
    await tester.pumpAndSettle();

    expect(favorites.hotAreasList.first, 'huya');
    expect(favorites.hotAreasList, <String>['huya', 'douyu', 'bilibili']);
    // 置顶后第一个平台不再显示置顶按钮。
    expect(find.byKey(const ValueKey('platform-top-huya')), findsNothing);
  });
}
