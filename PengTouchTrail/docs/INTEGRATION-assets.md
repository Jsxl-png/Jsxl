# 原生资源集成清单

正式名称：**鹏の触摸轨迹**；作者：**Pgg**。下列路径均相对于 `repo/`。仅集成资源，不在此处提供或更改原生源码、注入逻辑或构建脚本。

## 必需路径

| 用途 | 基础资源 | 2× / 3× | 名义尺寸 |
|---|---|---|---|
| 插件图标 | `assets/icons/icon.png` | `icon@2x.png` / `icon@3x.png` | 60 pt；60/120/180 px |
| 设置列表图标 | `assets/icons/settings-icon.png` | `settings-icon@2x.png` / `settings-icon@3x.png` | 29 pt；29/58/87 px |
| 聚焦触点 | `assets/styles/focus.png` | `focus@2x.png` / `focus@3x.png` | 33 pt；33/66/99 px |
| 水母触点 | `assets/styles/jellyfish.png` | `jellyfish@2x.png` / `jellyfish@3x.png` | 33 pt；33/66/99 px |
| 小虎触点 | `assets/styles/tiger.png` | `tiger@2x.png` / `tiger@3x.png` | 33 pt；33/66/99 px |
| 星光触点 | `assets/styles/starlight.png` | `starlight@2x.png` / `starlight@3x.png` | 33 pt；33/66/99 px |

所有 PNG 为 RGBA。四款样式以透明画布中心为触点锚点，图案周围保留安全留白；默认原色显示。多指分色建议用于轨迹与触点外环，不重着色水母、小虎等图案本体。

- 在资源 bundle 内保留 `@2x` / `@3x` 命名，由原生图像 API 选择 scale。
- 如果运行环境使用绝对文件路径，应按实际像素与屏幕 scale 设置图像尺寸，避免把 99px 当作 99pt。
- 静态图的定位锚点为 `(0.5, 0.5)`；上方显示可先采用中心点向上偏移 `0.9 × 展示尺寸`，这是网页效果设计值，不是已验证的原生约束。
- 图标包含透明圆角。若商城要求完全不透明正方形，可在商城底色上合成，勿拉伸。已提供 1024 图见下。

## 可选动图

- `assets/gif/orbit-star.gif`：原创「轨道星」，99×99，16 帧，每帧 80ms，总周期 1.28s，循环；0.8× 播放速度的有效周期为 1.6s。
- `assets/gif/orbit-star-spritesheet.png`：1584×99，16 帧自左至右，每帧 99×99；RGBA 全透明边缘，适合原生逐帧读取或纹理裁切。
- GIF 的透明度是索引透明，PNG 序列图保留半透明边缘，后者更适合高质量混合。
- 各样式 `-preview.png` 为 256×256 的样式选择展示图，不是 runtime 必需资源。

## 商城与预览

- `assets/store/marketplace-icon-1024.png`：1024×1024 原创商城方图。
- `preview/index.html`：可交互设置效果预览，依赖同目录 `style.css`、`app.js`、`gif-decoder.js` 及 `../assets/`。
- `preview/details.html`：中文商城详情网页，适配手机/iPad，包含明确的目标适配与未验说明。
- `docs/store-zh-CN.md`：中文商城文案。
- `docs/LICENSE-assets.md`：原创来源及使用许可。
- `assets/manifest.json`：全部素材规格、SHA-256 及集成映射。

## 产品默认值

`enabled=true`；`recordOnly=true`；`style=focus`；`gifSize=33pt`；`gifSpeed=0.8x`；`position=center`；`captions=false`；`multiColor=false`；`duration=0.35s`；`width=3.5pt`；`opacity=35%`；主题色 `#7954D4`。

网页的模拟录屏初始开启，以便打开即能试画；这不表示系统正在录屏。黑名单仅操作三个示例 App，不枚举设备应用。保存只存浏览器样式，上传 GIF 不持久化。

## 兼容性边界

目标系统为 iOS 15.0–17.3.1，设备 iPhone/iPad，架构 arm64/arm64e。素材本身不证明注入、手势捕获、录屏过滤或原生播放已经通过验证。最终适配、资源 bundle 路径、签名与加载方式由原生集成方在真实越狱环境验收。
