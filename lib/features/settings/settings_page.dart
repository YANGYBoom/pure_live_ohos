import 'dart:async';
import 'dart:math' as math;

import 'package:remixicon/remixicon.dart';
import 'package:pure_live/domains/live/data/favorite_room_controller.dart';
import 'package:pure_live/domains/live/presentation/favorite/favorite_page.dart';
import 'package:pure_live/core/index.dart';
import 'package:pure_live/core/platform/external_url.dart';
import 'package:pure_live/core/release/update_check_ui.dart';
import 'package:pure_live/core/platform/glass_nav_bar.dart';
import 'package:pure_live/domains/iptv/presentation/iptv_page.dart';
import 'package:pure_live/features/about/about_page.dart';
import 'package:pure_live/domains/live/presentation/history/history_page.dart';
import 'package:pure_live/features/backup/backup_page.dart';
import 'package:pure_live/features/settings/pages/refresh_settings_page.dart';
import 'package:pure_live/features/settings/pages/theme_settings_page.dart';
import 'package:pure_live/domains/wallpaper/presentation/wallpaper_page.dart';
import 'package:pure_live/features/settings/pages/video_settings_page.dart';
import 'package:pure_live/features/settings/pages/local_config_preview_page.dart';
import 'package:pure_live/features/settings/pages/general_settings_page.dart';
import 'package:pure_live/features/settings/pages/platform_settings_page.dart';
import 'package:pure_live/features/settings/pages/navigation_settings_page.dart';
import 'package:pure_live/features/settings/pages/cache_data_settings_page.dart';
import 'package:pure_live/features/settings/pages/network_proxy_settings_page.dart';
import 'package:pure_live/features/settings/pages/player_kernel_settings_page.dart';
import 'package:pure_live/features/settings/pages/local_interaction_settings_page.dart';

/// 社区入口。电报链接与 QQ 群号由项目维护者提供，改动只需改这里。
const String kTelegramChannelUrl = 'https://t.me/+MheuD3AFyaA0MTk9';
const String kTelegramGroupUrl = 'https://t.me/+_w9VDuO78-s5MmQ1';
const String kQqGroupUrl = 'https://qm.qq.com/q/EXgMpPuJhe';
const String kQqGroupQrAsset = 'assets/images/community/qq_group.jpg';
const String kRewardQrAsset = 'assets/images/community/reward_qr.jpg';

/// Personal library and utility entry points; settings stay one route away.
class MyPage extends StatelessWidget {
  const MyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(i18n('nav_my')),
        actions: [
          IconButton(
            tooltip: i18n('settings_title'),
            onPressed: () => Get.to(() => const SettingsPage()),
            icon: const Icon(Remix.settings_4_line),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        physics: const PureLiveScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + GlassNavBar.contentInset),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(24)),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: colors.primary,
                  child: Icon(Remix.play_fill, color: colors.onPrimary, size: 30),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pure Live',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        i18n('my_library_subtitle'),
                        style: theme.textTheme.bodySmall?.copyWith(color: colors.onPrimaryContainer),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          context.buildGroupTitle(i18n('my_library')),
          context.buildModernCard([
            if (Get.isRegistered<FavoriteRoomController>())
              Obx(
                () => context.buildTile(
                  icon: Remix.heart_3_line,
                  title: i18n('favorites_title'),
                  subtitle: i18n(
                    'my_favorites_count',
                    args: {'count': FavoriteRoomController.to.favoriteRooms.v.length.toString()},
                  ),
                  onTap: () => Get.to(() => const FavoritePage()),
                ),
              ),
            if (!Get.isRegistered<FavoriteRoomController>())
              context.buildTile(
                icon: Remix.heart_3_line,
                title: i18n('favorites_title'),
                subtitle: i18n('my_library_subtitle'),
                onTap: () => Get.to(() => const FavoritePage()),
              ),
            context.buildTile(
              icon: Remix.history_line,
              title: i18n('history'),
              subtitle: i18n('watch_history_desc'),
              onTap: () => Get.to(() => const HistoryPage()),
            ),
            context.buildTile(
              icon: Remix.download_2_line,
              title: i18n('record_center'),
              subtitle: i18n('my_recordings_subtitle'),
              onTap: () => Get.toNamed(RoutePath.kRecordPage),
            ),
          ]),
          const SizedBox(height: 24),
          context.buildGroupTitle(i18n('my_tools')),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.link,
              title: i18n('open_link'),
              subtitle: i18n('my_open_link_subtitle'),
              onTap: () => Get.toNamed(RoutePath.kToolbox),
            ),
            context.buildTile(
              icon: Remix.tv_line,
              title: i18n('iptv_settings'),
              subtitle: i18n('manage_iptv_sources'),
              onTap: () => Get.to(() => const IptvPage()),
            ),
            context.buildTile(
              icon: Remix.cloud_line,
              title: i18n('backup_recover'),
              subtitle: i18n('backup_recover_desc'),
              onTap: () => Get.to(() => const BackupPage()),
            ),
          ]),
          const SizedBox(height: 24),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.settings_4_line,
              title: i18n('settings_title'),
              subtitle: i18n('my_settings_subtitle'),
              onTap: () => Get.to(() => const SettingsPage()),
            ),
            context.buildTile(
              icon: Remix.information_line,
              title: i18n('about'),
              subtitle: 'Pure Live · v${VersionUtil.version}',
              onTap: () => Get.to(() => const AboutPage()),
            ),
          ]),
        ],
      ),
    );
  }
}

class SettingsPage extends GetView<SettingsService> {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final screenWidth = mediaQuery.size.width;
    final scaledActionFontSize = mediaQuery.textScaler.scale(14);
    final useCompactConfigAction = screenWidth < 520 || scaledActionFontSize > 18;
    final configPreviewLabel = i18n('config_preview');
    void openConfigPreview() => Get.to(() => LocalConfigPreviewPage());

    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: screenWidth > 640 ? 0 : null,
        title: Text(i18n('settings_title'), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (useCompactConfigAction)
            IconButton(
              key: const ValueKey('settings-config-preview-action'),
              tooltip: configPreviewLabel,
              onPressed: openConfigPreview,
              icon: const Icon(Remix.file_text_line, size: 20),
            )
          else
            TextButton.icon(
              key: const ValueKey('settings-config-preview-action'),
              onPressed: openConfigPreview,
              icon: const Icon(Remix.file_text_line, size: 18),
              label: Text(configPreviewLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        physics: const PureLiveScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          context.buildGroupTitle(i18n("theme_settings")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.palette_line,
              title: i18n("theme_customization"),
              subtitle: i18n("theme_customization_desc"),
              onTap: () => Get.to(() => const ThemeSettingsPage()),
            ),
            context.buildTile(
              icon: Remix.image_line,
              title: i18n("ui_background_settings"),
              subtitle: i18n("background_entry_subtitle"),
              onTap: () => Get.to(() => const WallpaperPage()),
            ),
          ]),

          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("iptv_settings")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.tv_line,
              title: i18n("iptv_settings"),
              subtitle: i18n("manage_iptv_sources"),
              onTap: () => Get.to(() => const IptvPage()),
            ),
          ]),
          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("refresh_settings")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.refresh_line,
              title: i18n("refresh_settings"),
              subtitle: i18n("refresh_settings_subtitle"),
              onTap: () => Get.to(() => const RefreshSettingsPage()),
            ),
          ]),
          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("video_settings")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.film_line,
              title: i18n("video"),
              subtitle: i18n("video_desc"),
              onTap: () => Get.to(() => const VideoSettingsPage()),
            ),
          ]),

          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("player_kernel_settings")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.cpu_line,
              title: i18n("player_kernel"),
              subtitle: i18n("player_kernel_desc"),
              onTap: () => Get.to(() => const PlayerKernelSettingsPage()),
            ),
          ]),
          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("network_proxy_settings")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.global_line,
              title: i18n("custom_network_proxy"),
              subtitle: i18n("custom_network_proxy_desc"),
              onTap: () => Get.to(() => const NetworkProxySettingsPage()),
            ),
          ]),

          const SizedBox(height: 20),
          context.buildGroupTitle(i18n('local_interaction_settings')),
          context.buildModernCard([
            context.buildTile(
              icon: Icons.auto_awesome_rounded,
              title: i18n('local_interaction_title'),
              subtitle: i18n('local_interaction_settings_desc'),
              onTap: () => Get.to(() => const LocalInteractionSettingsPage()),
            ),
          ]),

          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("general_settings")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.settings_4_line,
              title: i18n("general"),
              subtitle: i18n("general_desc"),
              onTap: () => Get.to(() => const GeneralSettingsPage()),
            ),
            context.buildTile(
              icon: Remix.menu_line,
              title: i18n("navigation_display_settings"),
              subtitle: i18n("navigation_display_settings_desc"),
              onTap: () => Get.to(() => NavigationSettingsPage()),
            ),
            context.buildTile(
              icon: Remix.apps_2_line,
              title: i18n("platform_settings"),
              subtitle: i18n("platform_settings_desc"),
              onTap: () => Get.to(() => const PlatformSettingsPage()),
            ),
          ]),

          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("data_manage")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.database_2_line,
              title: i18n("cache_and_data"),
              subtitle: i18n("cache_and_data_desc"),
              onTap: () => Get.to(() => const CacheDataSettingsPage()),
            ),
            context.buildTile(
              icon: Remix.history_line,
              title: i18n("history"),
              subtitle: i18n("watch_history_desc"),
              onTap: () => Get.to(() => const HistoryPage()),
            ),
          ]),

          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("backup_manage")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.cloud_line,
              title: i18n("backup_recover"),
              subtitle: i18n("backup_recover_desc"),
              onTap: () => Get.to(() => const BackupPage()),
            ),
          ]),

          // 粉丝群 / 赞赏：原左上角菜单里的入口已收进本页，社区链接集中在这里。
          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("join_community")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.telegram_line,
              title: i18n("telegram_channel"),
              subtitle: i18n("telegram_channel_desc"),
              onTap: () => _openExternalLink(kTelegramChannelUrl),
            ),
            context.buildTile(
              icon: Remix.telegram_line,
              title: i18n("telegram_group"),
              subtitle: i18n("telegram_group_desc"),
              onTap: () => _openExternalLink(kTelegramGroupUrl),
            ),
            context.buildTile(
              icon: Remix.qq_line,
              title: i18n("qq_group"),
              subtitle: i18n("qq_group_desc"),
              onTap: () => _showQrDialog(
                context,
                title: i18n("qq_group"),
                hint: i18n("qq_group_scan_hint"),
                assetPath: kQqGroupQrAsset,
                actionLabel: i18n("open_link"),
                actionUrl: kQqGroupUrl,
              ),
            ),
          ]),

          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("support_donate")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.hand_heart_line,
              title: i18n("reward_code"),
              subtitle: i18n("reward_code_desc"),
              onTap: () => _showQrDialog(
                context,
                title: i18n("reward_code"),
                hint: i18n("reward_scan_hint"),
                assetPath: kRewardQrAsset,
              ),
            ),
          ]),

          const SizedBox(height: 20),
          context.buildGroupTitle(i18n("about")),
          context.buildModernCard([
            context.buildTile(
              icon: Remix.information_line,
              title: i18n("about"),
              subtitle: i18n("app_name"),
              onTap: () => Get.to(() => const AboutPage()),
            ),
            context.buildTile(
              icon: Remix.refresh_line,
              title: i18n("check_update"),
              subtitle: 'v${VersionUtil.version}',
              onTap: () => unawaited(checkForUpdateAndPrompt(context)),
            ),
          ]),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

/// 用系统浏览器 / 对应 App 打开外链；失败时提示，不做静默失败。
///
/// 走 [ExternalUrl]：鸿蒙上 url_launcher 没有实现，直接调会静默失败。
Future<void> _openExternalLink(String url) async {
  final bool ok = await ExternalUrl.open(url);
  if (!ok) ToastUtil.show(i18n('open_link_failed'));
}

/// 二维码弹窗：群二维码 / 赞赏码共用，图片按弹窗可用空间等比缩放。
Future<void> _showQrDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String assetPath,
  String? actionLabel,
  String? actionUrl,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) {
      final theme = Theme.of(dialogContext);
      final Size screen = MediaQuery.of(dialogContext).size;
      return AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titlePadding: const EdgeInsets.only(top: 20, left: 24, right: 24, bottom: 8),
        contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        title: Text(title, style: AppTextStyles.t16.copyWith(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ColoredBox(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: math.min(screen.width * 0.66, 280.0),
                      maxHeight: screen.height * 0.52,
                    ),
                    child: Image.asset(assetPath, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: AppTextStyles.t12.copyWith(color: theme.hintColor, height: 1.4),
            ),
          ],
        ),
        actions: [
          if (actionUrl != null)
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _openExternalLink(actionUrl);
              },
              child: Text(actionLabel ?? i18n('open_link')),
            ),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(i18n('confirm'))),
        ],
      );
    },
  );
}
