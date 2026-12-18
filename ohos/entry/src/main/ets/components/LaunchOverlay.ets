/**
 * 启动覆盖层：背景光晕 + app 图标 + 「流光 / GLIMMER」字标。
 *
 * 职责有两个，缺一不可：
 * 1. 盖住 Flutter 引擎出首帧之前的白底。XComponent 在 TEXTURE 合成下先画一块
 *    白，系统启动窗口收起后、Flutter 首帧之前会闪白，这一层接住这段时间；
 * 2. 承担启动动画本身。入场只有「图标缩放淡入 + 字标上浮淡入」一段，之后保
 *    持静止，等 Dart 侧首帧回调发 dismiss 再整层淡出。
 *
 * 底色的处理方式值得说明。新图标是深空蓝紫渐变，四角颜色差得很多
 * （蓝 #264EDE、紫 #6F247E、靛 #2B2FAA、粉 #CA3A72），任何单一纯色铺底都会
 * 和图标边缘对不上，露出一圈方的接缝。所以这里不平铺纯色，而是：
 *   - 先把图标本身放大、重度模糊铺满整屏 —— 背景色永远等于图标配色，以后
 *     换图标也不用改这个文件；
 *   - 再叠几个虹彩光晕补足被压暗后失去的层次；
 *   - 图标本体缩小居中，边缘靠模糊层自然过渡，看不出方形边界。
 *
 * 不再有转圈、进度条或「欢迎使用」文案：Flutter 侧那张启动页已经移除。
 */

/** 兜底底色，仅在模糊层没能及时首帧时露出来一瞬，取图标暗部均值。 */
const FALLBACK_BACKGROUND: string = '#0B0820';
/** 字标主色：纯白，落在深底上对比度最高。 */
const WORDMARK_COLOR: string = '#FFFFFFFF';
/** 西文副标：取图标虹彩里的青蓝过渡带。 */
const WORDMARK_SUB_COLOR: string = '#9FD8FF';
/** 图标圆角，和系统图标的观感对齐。 */
const LOGO_RADIUS: number = 26;

@Component
export struct LaunchOverlay {
  /**
   * 由 Index 页在淡出时驱动，0 表示完全透明。
   *
   * 不能叫 `opacity`：ArkUI 的 CustomComponent 基类已经占用了这个通用属性名，
   * 用同名 @Prop 会直接报 10505001「不可赋值给基类同名属性」。
   */
  @Prop layerOpacity: number = 1;

  @State private logoScale: number = 0.86;
  @State private logoOpacity: number = 0;
  @State private wordOffset: number = 16;
  @State private wordOpacity: number = 0;

  aboutToAppear(): void {
    // 入场：图标先到位，字标随后上浮，节奏差 160ms，避免两者一起"砸"出来。
    animateTo({ duration: 560, curve: Curve.FastOutSlowIn }, (): void => {
      this.logoScale = 1;
      this.logoOpacity = 1;
    });
    animateTo({ duration: 480, delay: 160, curve: Curve.FastOutSlowIn }, (): void => {
      this.wordOffset = 0;
      this.wordOpacity = 1;
    });
  }

  build() {
    Stack() {
      // 第一层：图标放大 + 重度模糊铺满整屏。给到 200% 是为了让模糊后的
      // 过渡带完全落在屏幕外，四角不会露出渐变突变。
      Image($r('app.media.icon'))
        .width('200%')
        .height('200%')
        .blur(90)
        .draggable(false)
        .interpolation(ImageInterpolation.High)

      // 第二层：压暗。纯靠模糊层会偏亮，白字会发飘。
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
        .opacity(0.34)

      // 第三层：虹彩光晕，补回压暗后失去的色彩层次。
      Column()
        .width('72%')
        .height('72%')
        .borderRadius('50%')
        .backgroundColor('#3A63FF')
        .opacity(0.20)
        .blur(120)
        .offset({ x: '-32%', y: '-30%' })

      Column()
        .width('64%')
        .height('64%')
        .borderRadius('50%')
        .backgroundColor('#FF4D9E')
        .opacity(0.16)
        .blur(120)
        .offset({ x: '34%', y: '30%' })

      // 第四层：内容。
      Column() {
        Image($r('app.media.icon'))
          .width(110)
          .height(110)
          .borderRadius(LOGO_RADIUS)
          .draggable(false)
          .interpolation(ImageInterpolation.High)
          .scale({ x: this.logoScale, y: this.logoScale })
          .opacity(this.logoOpacity)
          .shadow({ radius: 42, color: '#000000AA', offsetY: 14 })

        Text('流光')
          .fontSize(30)
          .fontWeight(FontWeight.Medium)
          .fontColor(WORDMARK_COLOR)
          .letterSpacing(7)
          .margin({ top: 24 })
          .translate({ y: this.wordOffset })
          .opacity(this.wordOpacity)

        Text('GLIMMER')
          .fontSize(11)
          .fontColor(WORDMARK_SUB_COLOR)
          .letterSpacing(5)
          .margin({ top: 9 })
          .translate({ y: this.wordOffset })
          .opacity(this.wordOpacity)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .backgroundColor(FALLBACK_BACKGROUND)
    .opacity(this.layerOpacity)
    // 启动期间吃掉所有触摸，避免点到底下还没出首帧的 Flutter 画面。
    .hitTestBehavior(HitTestMode.Block)
  }
}