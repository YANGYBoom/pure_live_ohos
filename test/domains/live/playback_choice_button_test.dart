import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/domains/live/presentation/playback/widgets/resolution_selector/playback_choice_button.dart';

void main() {
  testWidgets('quality and line actions keep readable themed touch targets at narrow widths', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.reset);

    for (final brightness in Brightness.values) {
      var tapped = false;
      final theme = ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal, brightness: brightness),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(320, 720), textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 156,
                  child: PlaybackChoiceButton(
                    key: const ValueKey('playback-choice'),
                    icon: Icons.high_quality_rounded,
                    label: '蓝光 1080p',
                    tooltip: '选择画质',
                    onPressed: () => tapped = true,
                    showProgress: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final choice = find.byKey(const ValueKey('playback-choice'));
      // The chip paints one filled surface; the row around it stays the
      // tappable region, so the 44dp minimum holds even at 2x text.
      expect(tester.getSize(choice).height, greaterThanOrEqualTo(kMinInteractiveDimension));
      expect(find.byTooltip('选择画质'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);

      final semantics = tester.getSemantics(choice);
      expect(semantics.label, '选择画质');
      expect(semantics.value, '蓝光 1080p');
      expect(semantics.flagsCollection.isButton, isTrue);

      await tester.tap(choice);
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('disabled choice stays visible but stops responding', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 156,
              child: PlaybackChoiceButton(
                key: const ValueKey('playback-choice-disabled'),
                icon: Icons.route_rounded,
                label: '线路1',
                tooltip: '选择线路',
                onPressed: null,
              ),
            ),
          ),
        ),
      ),
    );

    final choice = find.byKey(const ValueKey('playback-choice-disabled'));
    expect(choice, findsOneWidget);
    expect(tester.getSize(choice).height, greaterThanOrEqualTo(kMinInteractiveDimension));
    expect(tester.getSemantics(choice).flagsCollection.isEnabled.toBoolOrNull(), isFalse);
    expect(tester.takeException(), isNull);
  });
}