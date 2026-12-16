import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:pure_live/core/config/danmaku_settings_controller.dart';
import 'package:pure_live/core/config/font_settings_controller.dart';
import 'package:pure_live/core/config/room_card_settings_controller.dart';
import 'package:pure_live/core/config/settings_service.dart';
import 'package:pure_live/core/models/live_room.dart';
import 'package:pure_live/core/storage/hive_pref_util.dart';
import 'package:pure_live/domains/live/data/platforms/sites.dart';
import 'package:pure_live/domains/live/presentation/widgets/room_card.dart';
import 'package:pure_live/get/get.dart';

void _ensureControllers() {
  Get.delete<SettingsService>(force: true);
  Get.delete<RoomCardSettingsController>(force: true);
  Get.delete<FontSettingsController>(force: true);
  Get.put(SettingsService(), permanent: true);
  // AppTextStyles 的字号来自 FontSettingsController，其 onInit 又会读弹幕设置。
  if (!Get.isRegistered<DanmakuSettingsController>()) {
    Get.put(DanmakuSettingsController(), permanent: true);
  }
  Get.put(RoomCardSettingsController(), permanent: true);
  Get.put(FontSettingsController(), permanent: true);
}

Future<void> _pump(WidgetTester tester, {required bool forceCoverPlatformBadge}) async {
  _ensureControllers();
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
            child: SizedBox(
              width: 360,
              height: 320,
              child: RoomCard(
                room: LiveRoom(platform: 'huya', roomId: '1', title: '测试直播', nick: '主播'),
                forceCoverPlatformBadge: forceCoverPlatformBadge,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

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
  });

  tearDownAll(() async {
    await Hive.close();
  });

  testWidgets('关注页强制显示封面平台角标，即使卡片设置关闭了角标', (tester) async {
    await _pump(tester, forceCoverPlatformBadge: true);

    // standard 预设默认不在封面画平台角标；关注页的强制开关要盖过它。
    expect(SettingsService.to.roomCard.resolve().showPlatformBadge, isFalse);
    expect(find.byKey(const ValueKey('room-card-cover-platform-badge')), findsOneWidget);
    // 用生产代码同一个函数算期望值：测试环境的 asset bundle 不含翻译文件，
    // 硬编码「虎牙」会拿到 i18nOr 的 id fallback，故此处不写死中文文案。
    expect(find.text(platformDisplayName('huya')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('非关注页仍按卡片设置隐藏封面平台角标', (tester) async {
    await _pump(tester, forceCoverPlatformBadge: false);

    expect(find.byKey(const ValueKey('room-card-cover-platform-badge')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
