import 'audience_info.dart';
import 'line_selector.dart';
import 'resolution_selector.dart';

import 'package:pure_live/core/index.dart';
import 'package:pure_live/domains/live/presentation/playback/controllers/live_play_controller.dart';
import 'package:pure_live/domains/live/data/platforms/sites.dart';

@visibleForTesting
bool shouldStackPlaybackControls({
  required double width,
  required double textScale,
}) {
  return width < 480 || textScale >= 1.5;
}

@visibleForTesting
double playbackControlTextHeight(BuildContext context) {
  final bodyText = TextPainter(
    text: TextSpan(text: 'Ag', style: Theme.of(context).textTheme.bodySmall),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final height = bodyText.height + 8;
  bodyText.dispose();
  return height;
}

@visibleForTesting
double playbackControlsRowHeight({
  required double contentHeight,
  required bool stacked,
  required bool showAudience,
}) {
  if (!stacked || !showAudience) return 56;
  final audienceHeight = contentHeight < 32 ? 32.0 : contentHeight;
  final selectorHeight = contentHeight < kMinInteractiveDimension
      ? kMinInteractiveDimension
      : contentHeight;
  // Add four logical pixels between the two rows and four pixels of vertical
  // container padding.
  return audienceHeight + selectorHeight + 8;
}

double playbackControlsReserveForWidth(
  BuildContext context,
  double width, {
  required bool showAudience,
}) {
  final textScaler = MediaQuery.textScalerOf(context);
  final contentHeight = playbackControlTextHeight(context);
  final textScale = textScaler.scale(14) / 14;
  final stacked =
      showAudience &&
      shouldStackPlaybackControls(width: width, textScale: textScale);
  return playbackControlsRowHeight(
    contentHeight: contentHeight,
    stacked: stacked,
    showAudience: showAudience,
  );
}

/// Lays out the audience count separately on phone-width player controls so
/// quality and line labels keep enough width for their text and dropdown icon.
class PlaybackControlsLayout extends StatelessWidget {
  const PlaybackControlsLayout({
    super.key,
    required this.audience,
    required this.quality,
    required this.line,
    required this.showAudience,
    required this.stacked,
    required this.audienceHeight,
    required this.selectorHeight,
  });

  final Widget audience;
  final Widget quality;
  final Widget line;
  final bool showAudience;
  final bool stacked;
  final double audienceHeight;
  final double selectorHeight;

  @override
  Widget build(BuildContext context) {
    if (stacked) {
      return Column(
        children: [
          if (showAudience)
            SizedBox(
              height: audienceHeight,
              width: double.infinity,
              child: Align(alignment: Alignment.centerLeft, child: audience),
            ),
          if (showAudience) const SizedBox(height: 4),
          SizedBox(
            height: selectorHeight,
            child: Row(
              children: [
                Expanded(
                  child: Align(alignment: Alignment.center, child: quality),
                ),
                Expanded(
                  child: Align(alignment: Alignment.center, child: line),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        if (showAudience)
          Expanded(
            flex: 3,
            child: Align(alignment: Alignment.centerLeft, child: audience),
          ),
        Expanded(
          flex: 2,
          child: Align(alignment: Alignment.centerRight, child: quality),
        ),
        Expanded(
          flex: 2,
          child: Align(alignment: Alignment.centerRight, child: line),
        ),
      ],
    );
  }
}

class ResolutionsRow extends StatelessWidget {
  const ResolutionsRow({super.key, required this.controller});

  final LivePlayController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Obx(() {
        final state = controller.state.value;
        if (!state.room.success) return const SizedBox(height: 56);

        final textScaler = MediaQuery.textScalerOf(context);
        final contentHeight = playbackControlTextHeight(context);

        final showAudience = controller.site != Sites.iptvSite;
        final textScale = textScaler.scale(14) / 14;
        final stacked =
            showAudience &&
            shouldStackPlaybackControls(
              width: constraints.maxWidth,
              textScale: textScale,
            );
        final audienceHeight = contentHeight < 32 ? 32.0 : contentHeight;
        final selectorHeight = contentHeight < kMinInteractiveDimension
            ? kMinInteractiveDimension
            : contentHeight;
        final rowHeight = playbackControlsRowHeight(
          contentHeight: contentHeight,
          stacked: stacked,
          showAudience: showAudience,
        );

        return Container(
          color: Theme.of(context).colorScheme.surface,
          height: rowHeight,
          padding: EdgeInsets.symmetric(
            horizontal: 4,
            vertical: stacked ? 2 : 4,
          ),
          child: PlaybackControlsLayout(
            showAudience: showAudience,
            stacked: stacked,
            audienceHeight: audienceHeight,
            selectorHeight: selectorHeight,
            audience: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: AudienceInfo(controller: controller),
            ),
            quality: ResolutionSelector(controller: controller),
            line: LineSelector(controller: controller),
          ),
        );
      }),
    );
  }
}
