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
 * 原生悬浮底栏：浅色模式使用 HDS 沉浸材质，深色模式使用 ArkUI 自绘深色胶囊。
 *
 * HDS 沉浸材质会根据系统外观绘制背景，无法可靠跟随 Flutter 内部切换的 App 主题；
 * 深色分支因此完全绕过 HDS 材质层，确保胶囊背景始终使用应用的深色表面。
 * 浅色模式按官方要求探测材质能力，不支持 IMMERSIVE 时降级到 SMOOTH。
 *
 * 两种样式共用栏目、图标、主题主色和底栏尺寸。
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

  @Builder
  private darkThemeBar() {
    Row() {
      ForEach(this.items, (item: GlassNavItem, index: number) => {
        Column({ space: 4 }) {
          SymbolGlyph(this.symbolFor(item.key, index === this.selectedIndex))
            .fontColor([index === this.selectedIndex ? this.activeColor() : this.inactiveColor()])
            .fontSize(22)
          Text(item.label)
            .fontColor(index === this.selectedIndex ? this.activeColor() : this.inactiveColor())
            .fontSize(12)
        }
        .layoutWeight(1)
        .height(BAR_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .onClick((): void => {
          this.onSelect(index);
        })
      }, (item: GlassNavItem) => item.key)
    }
    .width(this.barWidth())
    .height(BAR_HEIGHT)
    .padding({ left: 8, right: 8 })
    .backgroundColor('#FF1B222A')
    .borderRadius(BAR_HEIGHT / 2)
    .border({ width: 1, color: '#FF303943' })
    .margin({ bottom: BAR_BOTTOM_MARGIN })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.isDarkTheme) {
        this.darkThemeBar()
      } else {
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
        .barWidth(this.barWidth())
        .scrollable(false)
        .barOverlap(true)
        .barBackgroundColor('#E6F8FAFC')
        .barBackgroundBlurStyle(BlurStyle.COMPONENT_THICK)
        .barBackgroundStyle(this.maskStyle())
        .barFloatingStyle(this.floatingStyle())
        .onTabBarClick((index: number) => {
          this.onSelect(index);
        })
        .width('100%')
        .height(TABS_HEIGHT)
      }
    }
    .width('100%')
    .height(TABS_HEIGHT)
  }
}
