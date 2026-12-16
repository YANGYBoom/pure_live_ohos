import 'package:flutter_test/flutter_test.dart';
import 'package:pure_live/plugins/angel/site/plugin_brand_icon.dart';

void main() {
  group('angelPluginBrandIcon', () {
    test('recognises plugin ids with or without the angel_ prefix', () {
      expect(angelPluginBrandIcon('xiaoxinxin'), 'assets/images/angel_xiaoxinxin.png');
      expect(angelPluginBrandIcon('angel_stripchat'), 'assets/images/angel_stripchat.png');
      expect(angelPluginBrandIcon('Angel_LiveAll'), 'assets/images/angel_liveall.png');
    });

    test('returns null for unknown or missing ids', () {
      expect(angelPluginBrandIcon('unknown_plugin'), isNull);
      expect(angelPluginBrandIcon(null), isNull);
      expect(angelPluginBrandIcon(''), isNull);
    });

    test('every brand icon points at a bundled image asset', () {
      for (final String asset in kAngelPluginBrandIcons.values) {
        expect(asset, startsWith('assets/images/'));
        expect(asset, endsWith('.png'));
      }
    });
  });

  group('angelPluginBrandIconForText', () {
    test('matches recommended source labels and urls', () {
      expect(
        angelPluginBrandIconForText('小平台合集 · liveall https://raw.githubusercontent.com/x/liveall-source-308.json'),
        'assets/images/angel_liveall.png',
      );
      expect(
        angelPluginBrandIconForText('小平台合集 · xiaoxinxin https://raw.githubusercontent.com/x/xiaoxinxin-source.json'),
        'assets/images/angel_xiaoxinxin.png',
      );
      expect(angelPluginBrandIconForText('Stripchat（shi113）'), 'assets/images/angel_stripchat.png');
    });

    test('returns null when nothing matches', () {
      expect(angelPluginBrandIconForText('B站 · 虎牙 · 斗鱼 · 抖音（lger5933）'), isNull);
    });
  });
}
