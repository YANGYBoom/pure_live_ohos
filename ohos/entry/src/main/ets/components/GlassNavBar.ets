import { SymbolGlyphModifier } from '@kit.ArkUI';
import {
  hdsMaterial,
  HdsTabs,
  HdsTabsBackgroundStyle,
  HdsTabsController,
  HdsTabsFloatingStyle
} from '@kit.UIDesignKit';
import { GlassNavItem } from '../common/GlassNavBridge';

/**
 * 沉浸光感悬浮底栏（官方 HDS 版本）。
 *
 * `HdsTabs` 提供官方悬浮页签几何与交互；浅色主题使用官方沉浸材质，
 * 深色主题改用 App 显式深色表面，保证底栏跟随 App 外观而非设备外观。
 * 浅色模式档位拉到最高：`MaterialType.IMMERSIVE` + `MaterialLevel.EXQUISITE`。
 * 按官方要求先 `getSystemMaterialTypes()` 探测设备能力，不支持 IMMERSIVE 时降级到
 * SMOOTH，否则会出现卡顿与发热。
 *
 * 几何全部用官方 HDS 悬浮页签栏默认值，不自己写尺寸：barHeight 56vp、
 * 4 页签时最大宽 328vp、barSideMargin 16vp。
 */

/** 悬浮页签栏高度（官方默认，设置悬浮样式时为 56vp）。 */
const BAR_HEIGHT: number = 56;
/** 页签栏与屏幕左右边缘的距离（官方宽 <600vp 档的默认值）。 */
const BAR_SIDE_MARGIN: number = 16;
/** 页签栏与屏幕底边的距离。 */
const BAR_BOTTOM_MARGIN: number = 16;

/** Material highlight tint follows the app theme. */

/**
 * HdsTabs 容器高度。
 *
 * 这个组件在本项目里只承担「底栏」，内容区是空的（画面由下层 Flutter 提供）。
 * 容器高度 = 页签栏 56 + 底边距 16 + 一点余量，把空内容区压到最小，
 * 避免它在 Flutter 画面上吃掉一块触摸区。
 */
const TABS_HEIGHT: number = BAR_HEIGHT + BAR_BOTTOM_MARGIN + 4;

/** Compact width for short labels; long labels get extra room below. */
const BAR_WIDTH: number = 232;
const BAR_WIDTH_WITH_LONG_LABELS: number = 252;

@Component
export struct GlassNavBar {
  @Prop items: GlassNavItem[] = [];
  @Prop selectedIndex: number = 0;
  @Prop isDarkTheme: boolean = false;
  @Prop primaryColor: string = '#FF3478A8';
  onSelect: (index: number) => void = (index: number): void => {
  };

  private controller: HdsTabsController = new HdsTabsController();
  /** 默认最高档：沉浸风格 + 最强强度。 */
  @State materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.EXQUISITE;

  aboutToAppear(): void {
    // 官方明文要求：先查设备支持的材质类型再选档位，不支持 IMMERSIVE 必须降级。
    const types: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
    if (types.indexOf(hdsMaterial.MaterialType.IMMERSIVE) < 0) {
      this.materialLevel = hdsMaterial.MaterialLevel.SMOOTH;
    }
  }

  /** $r 是编译期资源，只能写字面量分支，不能拼变量。 */
  private symbolFor(key: string, selected: boolean): Resource {
    if (key === 'popular') {
      return selected ? $r('sys.symbol.flame_fill') : $r('sys.symbol.flame');
    }
    if (key === 'areas') {
      return selected ? $r('sys.symbol.square_fill_grid_2x2') : $r('sys.symbol.square_grid_2x2');
    }
    if (key === 'favorites') {
      return selected ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart');
    }
    if (key === 'record') {
      return selected ? $r('sys.symbol.download_fill') : $r('sys.symbol.download');
    }
    if (key === 'settings') {
      return selected ? $r('sys.symbol.gearshape_fill') : $r('sys.symbol.gearshape');
    }
    return $r('sys.symbol.dot_grid_2x2');
  }

  /** Keeps the compact capsule for short Chinese labels without clipping longer labels. */
  private barWidth(): number {
    if (this.items.length >= 5) return 300;
    return this.items.some((item: GlassNavItem) => item.label.length > 2)
      ? BAR_WIDTH_WITH_LONG_LABELS
      : BAR_WIDTH;
  }

  /** 主题主色统一驱动图标、文字与沉浸材质高光。 */
  private activeColor(): string {
    return this.primaryColor;
  }

  private inactiveColor(): string {
    return this.isDarkTheme ? '#FFB7C1CC' : '#FF536273';
  }

  private glowColor(): string {
    if (this.primaryColor.length === 9 && this.primaryColor.startsWith('#')) {
      return '#33' + this.primaryColor.substring(3);
    }
    return this.isDarkTheme ? '#336FAEFF' : '#334A90E2';
  }

  private tabStyle(item: GlassNavItem): BottomTabBarStyle {
    const symbol: TabBarSymbol = {
      normal: new SymbolGlyphModifier(this.symbolFor(item.key, false))
        .fontColor([this.inactiveColor()])
        .fontSize(22),
      selected: new SymbolGlyphModifier(this.symbolFor(item.key, true))
        .fontColor([this.activeColor()])
        .fontSize(22)
    };
    const style: BottomTabBarStyle = new BottomTabBarStyle(symbol, item.label);
    const label: LabelStyle = {
      selectedColor: this.activeColor(),
      unselectedColor: this.inactiveColor()
    };
    style.labelStyle(label);
    return style;
  }

  /** 蒙层结构保留但置透明：内容要能干净地穿过胶囊。 */
  private maskStyle(): HdsTabsBackgroundStyle {
    return { maskColor: '#00000000' };
  }

  /** 深色主题使用显式深色底，避免系统外观覆盖 App 自己的主题。 */
  private floatingStyle(): HdsTabsFloatingStyle {
    const style: HdsTabsFloatingStyle = {
      barSideMargin: BAR_SIDE_MARGIN,
      barBottomMargin: BAR_BOTTOM_MARGIN,
      adaptToHandedness: true,
      gradientMask: {
        maskColor: this.isDarkTheme ? '#99000000' : '#CCF1F3F5',
        maskHeight: 92,
      },
      lightColor: this.glowColor(),
    };
    if (!this.isDarkTheme) {
      style.systemMaterialEffect = {
        materialType: hdsMaterial.MaterialType.IMMERSIVE,
        materialLevel: this.materialLevel
      };
    }
    return style;
  }

  build() {
    HdsTabs({ index: this.selectedIndex, controller: this.controller }) {
      ForEach(this.items, (item: GlassNavItem) => {
        // 内容层永远是空的：画面由下层 Flutter 提供，这里只要页签栏。
        // None 让这块空区域不参与命中测试，触摸继续落到 Flutter 上。
        TabContent() {
          Stack()
            .width('100%')
            .height('100%')
            .hitTestBehavior(HitTestMode.None)
        }
        .tabBar(this.tabStyle(item))
      }, (item: GlassNavItem) => item.key)
    }
    .barPosition(BarPosition.End)
    .vertical(false)
    // 收紧胶囊：官方默认把四个栏目按 328vp 均分，留白太大。
    .barWidth(this.barWidth())
    // 空内容区不需要横滑，关掉后也不会跟 Flutter 的列表手势抢事件。
    .scrollable(false)
    // 官方前置条件：不开就没有背后模糊与叠加，材质完全不出现。
    .barOverlap(true)
    .barBackgroundColor(this.isDarkTheme ? '#F01A222B' : '#E6F8FAFC')
    .barBackgroundBlurStyle(this.isDarkTheme ? BlurStyle.NONE : BlurStyle.COMPONENT_THICK)
    .barBackgroundStyle(this.maskStyle())
    .barFloatingStyle(this.floatingStyle())
    .onTabBarClick((index: number) => {
      this.onSelect(index);
    })
    .width('100%')
    .height(TABS_HEIGHT)
  }
}
