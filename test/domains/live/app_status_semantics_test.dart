import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:pure_live/core/config/danmaku_settings_controller.dart';
import 'package:pure_live/core/config/font_settings_controller.dart';
import 'package:pure_live/core/config/settings_service.dart';
import 'package:pure_live/core/config/theme_settings_controller.dart';
import 'package:pure_live/core/storage/hive_pref_util.dart';
import 'package:pure_live/core/widgets/app_status_view.dart';
import 'package:pure_live/get/get.dart';

void _ensureControllers() {
  Get.delete<SettingsService>(force: true);
  Get.delete<FontSettingsController>(force: true);
  Get.delete<ThemeSettingsController>(force: true);
  Get.put(SettingsService(), permanent: true);
  if (!Get.isRegistered<DanmakuSettingsController>()) {
    Get.put(DanmakuSettingsController(), permanent: true);
  }
  Get.put(FontSettingsController(), permanent: true);
  final themeSettings = Get.put(ThemeSettingsController(), permanent: true);
  // Default style may be a no-op SizedBox; pick one that always renders.
  themeSettings.loadingStyle.value = 'spinningCircle';
}

Future<void> _pumpLoading(WidgetTester tester, {required Brightness brightness, String? title}) async {
  _ensureControllers();
  await tester.pumpWidget(
    EasyLocalization(
      supportedLocales: const [Locale('zh'), Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('zh'),
      startLocale: const Locale('zh'),
      child: GetMaterialApp(
        locale: const Locale('zh'),
        theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue, brightness: brightness)),
        home: Scaffold(body: AppStatusView(type: AppStatusType.loading, title: title)),
      ),
    ),
  );
  await tester.pump();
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

  for (final brightness in Brightness.values) {
    testWidgets('loading status exposes a screen-reader label in ${brightness.name} theme', (tester) async {
      await _pumpLoading(tester, brightness: brightness);

      expect(find.bySemanticsLabel(RegExp(r'.+')), findsWidgets);
      expect(find.bySemanticsLabel('status_retry_button'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('loading status uses the caller label when provided', (tester) async {
    await _pumpLoading(tester, brightness: Brightness.light, title: '正在搜索直播间');

    expect(find.bySemanticsLabel('正在搜索直播间'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
