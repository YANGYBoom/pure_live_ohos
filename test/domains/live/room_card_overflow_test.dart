import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/core/config/room_card_settings_controller.dart';
import 'package:pure_live/domains/live/presentation/widgets/room_card_layout.dart';

void main() {
  testWidgets('grid reserves enough height for a two-line ListTile caption', (tester) async {
    for (final dense in [true, false]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        const width = 160.0;
        final key = ValueKey('tile-$dense-$scale');
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(size: const Size(400, 800), textScaler: TextScaler.linear(scale)),
            child: MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: width,
                    child: ListTile(
                      key: key,
                      dense: dense,
                      contentPadding: EdgeInsets.symmetric(horizontal: dense ? 2 : 6, vertical: dense ? 6 : 8),
                      title: Text(
                        '标题第一行很长很长很长标题第二行',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: dense ? 13 : 15, height: 1.3),
                      ),
                      subtitle: Text('主播昵称', maxLines: 1, style: TextStyle(fontSize: dense ? 12 : 13)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final actual = tester.getSize(find.byKey(key)).height;
        final reserved =
            RoomCardLayoutMetrics.gridMainAxisExtent(
              itemWidth: width,
              appearance: RoomCardAppearance.standard,
              dense: dense,
              textScaler: TextScaler.linear(scale),
            ) -
            width * 9 / 16;
        expect(
          reserved,
          greaterThanOrEqualTo(actual),
          reason: 'dense=$dense scale=$scale reserved=$reserved actual=$actual',
        );
      }
    }
    expect(tester.takeException(), isNull);
  });
}
