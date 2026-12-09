# Resonant 设计系统 · Reborn Zune（macOS）

> 版本 1.0 · 仅 macOS · 仅深色主题（token 为语义化命名，未来可加浅色主题）
> 源文件：`design/system/tokens.json`（权威）、`design/system/tokens.css`（Web/画布实现）、`design/canvas/*.dc.html`（OpenDesign 画布）
> 画布生成器：`python3 design/tools/build_canvas.py`

---

## 0. 目录

1. 设计原则
2. Tokens
   2.1 颜色与对比度表
   2.2 字体与字阶（em 字距表）
   2.3 间距、栅格、窗口断点
   2.4 描边、圆角、层级、动效
3. 组件规范
4. 状态矩阵与无障碍（a11y）
5. SwiftUI 迁移清单
6. 画布索引

---

## 1. 设计原则

| # | 原则 | 含义 | 反例（当前实现中存在） |
|---|------|------|------|
| P1 | **字即界面（Type is the interface）** | 层级只靠字号、字重与留白建立；不用卡片阴影、圆角、毛玻璃制造层级。 | 拾取器使用系统圆角输入框；Settings 使用系统 Form 外观。 |
| P2 | **单一强调色** | 品红 `#FF0080` 是唯一 UI 强调色：主动作（播放）、当前项、进度、焦点外的选择指示。封面色只留在封面里，不取色。 | `PlayerChrome` 中的 `#ED2E8C`（`Color(red:0.93,green:0.18,blue:0.55)`）。 |
| P3 | **零圆角、零玻璃** | 所有 UI 元素 radius = 0。唯一例外是 macOS 窗口本身与红绿灯（系统 chrome）。 | — |
| P4 | **巨字但不挤压内容** | 展示字（display）可以出血、可以被窗口裁切，但**不得挤压可操作内容**：在 900×600 下列表区仍须至少显示 5 行。 | Album/Playlist 头部不随列表滚动，900×600 下只剩约 3 行。 |
| P5 | **Mac 原生交互优先** | 鼠标、触控板、键盘三者等价：每个可点元素有 hover / pressed / focus-visible；全景可滚轮/触控板/方向键；有标准快捷键。 | 全景只能拖拽；大多数行没有 focus-visible。 |
| P6 | **状态完整** | 每个视图都有 空 / 加载 / 错误 / 未找到 四种非理想状态的设计。 | 未找到时回退到第一张专辑；`catch {}` 吞错误。 |
| P7 | **可逆优先** | 破坏性操作提供撤销（Toast + ⌘Z，8 秒），而不是只靠确认对话框。 | 删除歌单无撤销，Toast 2 秒且无动作。 |

---

## 2. Tokens

命名规则：`<category>.<role>[.<variant>]`。Swift 端命名为 `Resonant.<Category>.<role>`，CSS 端为 `--rz-<category>-<role>`。

### 2.1 颜色

#### 语义色（dark）

| Token | 值 | CSS | 用途 |
|---|---|---|---|
| `color.paper` | `#0E0D0A` | `--rz-paper` | 窗口/页面背景（**窗口背景也必须是它**，替换 `Color(white:0.10)`） |
| `color.surfaceElevated` | `#161512` | `--rz-surface-elevated` | Sheet、Toast、Up Next 抽屉、Genre tile、骨架 |
| `color.surfaceHover` | `#1F1D19` | `--rz-surface-hover` | 行/卡片 hover 背景 |
| `color.ink` | `#F4F1EC` | `--rz-ink` | 主文字、主图标 |
| `color.ink2` | `#8A847B` | `--rz-ink2` | 次文字、meta、标签 |
| `color.ink3` | `#736D64` ⟵ 原 `#4A463F` | `--rz-ink3` | 三级文字（时长、序号、占位）。**提亮以满足 3:1** |
| `color.ink4` | `#2A2722` | `--rz-ink4` | 分隔线、描边、禁用底色（**不得用于文字**） |
| `color.accent` | `#FF0080` | `--rz-accent` | 唯一强调色 |
| `color.accentHover` | `#FF2E96` | `--rz-accent-hover` | Primary hover |
| `color.accentPressed` | `#D6006B` | `--rz-accent-pressed` | Primary pressed |
| `color.onAccent` | `#0E0D0A` | `--rz-on-accent` | 品红底上的文字/图标（**不用白字**） |
| `color.focusRing` | = ink | `--rz-focus-ring` | 键盘焦点环 2pt，外偏移 2pt |
| `color.danger` | = accent | `--rz-danger` | 破坏性动作沿用品红，靠文案（"Delete"）区分，不引入红色 |

#### 封面之上（onArt）与遮罩（scrim）

NowPlaying 全部硬编码 `Color.white.opacity(x)` / `Color.black.opacity(x)` 统一收敛到以下梯度：

| Token | 值 | 用途 |
|---|---|---|
| `onArt.100` | `rgba(255,255,255,1)` | 标题、主图标 |
| `onArt.72` | 0.72 | 艺人名、次要图标 |
| `onArt.55` | 0.55 | meta、时间码 |
| `onArt.40` | 0.40 | 禁用、提示 |
| `onArt.24` | 0.24 | 描边、轨道底色 |
| `onArt.12` | 0.12 | 分隔线、面板描边 |
| `onArt.05` | 0.05 | hover 洗色 |
| `scrim.modal` | `rgba(14,13,10,0.56)` | 模态 Sheet 背后 |
| `scrim.artTop` | 0.72 → 0（0–22%） | NowPlaying 顶部，保证返回键/红绿灯可读 |
| `scrim.artBottom` | 0 → 0.86（40–100%） | NowPlaying 底部控制台 |
| `scrim.panel` | `rgba(22,21,18,0.96)` | Up Next rail / drawer（近乎不透明，**不是毛玻璃**，不加 blur） |

**删除**：`#ED2E8C`、`magentaSoft #FFD3E6`（无使用场景）、封面取色强调。

#### 对比度表（WCAG 2.x）

| 前景 \ 背景 | paper `#0E0D0A` | surfaceElevated `#161512` | 结论 |
|---|---|---|---|
| ink `#F4F1EC` | **17.25** | **16.21** | AAA |
| ink2 `#8A847B` | **5.24** | **4.93** | AA 正文 |
| ink3 新 `#736D64` | **3.79** | **3.57** | AA 大字 / UI 组件（≥3:1）；仅限 ≥12pt 或非必要信息 |
| ink3 旧 `#4A463F` | 2.07 ✗ | — | 不合格，弃用 |
| ink4 `#2A2722` | 1.31 | — | 仅装饰（分隔线），禁止承载信息 |
| accent `#FF0080` | **5.15** | **4.84** | AA 正文（品红文字可用） |
| paper on accent | **5.15** | — | Primary 按钮文字 ✓ |
| ink on accent | 3.35 | — | 仅大字；**按钮文字改用 onAccent（paper）** |

规则：信息性文字最低 ink2；ink3 只用于时长/序号/占位符等"可推断"信息；ink4 永不承载文字。

### 2.2 字体与字阶

#### 字族

| 角色 | 字族 | 回退 | 说明 |
|---|---|---|---|
| Display / Title | **Barlow Condensed** 200–600 | SF Pro Condensed → 系统 CJK | 小写巨字标题、页面标题、曲目/卡片标题 |
| Label / Button / Meta / Numeric | **JetBrains Mono** 400–600 | SF Mono | 全大写微标签、按钮、时长、计数 |
| Body | **SF Pro Text**（系统） | PingFang SC / Hiragino Sans | 说明文字、对话框正文、错误说明 |

字体须随 app 打包并通过 `CTFontManagerRegisterFontsForURL` 注册（现有 `ResonantFonts.ensureRegistered()` 可复用）。

#### 字阶（≈28 个尺寸 → 15 级）

| Token | 字号/行高 | 字重 | 字距（em） | 字族 | 典型用法 | 替换的旧值 |
|---|---|---|---|---|---|---|
| `display-1` | 128 / 0.86 | 200 | **-0.035em** | Barlow C. | Home 全景页名（wide） | 150, 160, 168, 180 |
| `display-2` | 96 / 0.88 | 200 | **-0.03em** | Barlow C. | 专辑/歌单/艺人详情标题（wide） | 110, 120 |
| `display-3` | 72 / 0.9 | 300 | **-0.025em** | Barlow C. | 详情标题（compact）、NowPlaying 曲名 | 64, 72, 80 |
| `display-4` | 48 / 0.95 | 300 | **-0.02em** | Barlow C. | Pivot 导航、区块标题、搜索输入 | 44, 48, 52, 56 |
| `display-5` | 32 / 1.0 | 300 | **-0.015em** | Barlow C. | Sheet 标题、Genre tile、空状态标题 | 28, 32, 36 |
| `title-1` | 24 / 1.1 | 400 | **-0.005em** | Barlow C. | 卡片标题、MiniPlayer 曲名 | 21, 23, 24, 26 |
| `title-2` | 20 / 1.15 | 400 | **0** | Barlow C. | 曲目行标题 | 18, 19, 20 |
| `title-3` | 17 / 1.2 | 500 | **+0.005em** | Barlow C. | Up Next 行标题、紧凑行 | 15, 16, 17 |
| `label-l` | 12 / 1.2 | 500 | **+0.14em** | JetBrains Mono | 按钮 L、区块 eyebrow | 12, 13 |
| `label-m` | 11 / 1.2 | 500 | **+0.16em** | JetBrains Mono | 按钮 S/M、Tag | 10, 11 |
| `label-s` | 10 / 1.2 | 500 | **+0.18em** | JetBrains Mono | 最小标签（**下限 10pt**，取消 9pt） | 8, 9 |
| `numeric` | 12 / 1.2 | 400 | 0，`tnum` | JetBrains Mono | 时长、时间码、计数 | 系统 mono 11/12 |
| `body` | 13 / 20 | 400 | 0 | SF Pro | 正文、说明 | 12, 13, 14 |
| `body-l` | 15 / 22 | 400 | 0 | SF Pro | Sheet 正文、空状态说明 | 15, 16 |

> 字距一律用 em：SwiftUI 中 `tracking = size × em`（例：label-m 11 × 0.16 = 1.76pt）。现有 `resonantTag(size:tracking:)` 的绝对 pt 字距（1.6/2.2/…）全部改为按 em 计算。

#### 响应式降级（按窗口宽度断点，而非连续缩放）

| 断点 | 页面巨字 | 详情标题 | 区块标题 |
|---|---|---|---|
| wide ≥1280 | display-1 128 | display-2 96 | display-4 48 |
| regular 1000–1279 | display-2 96 | display-3 72 | display-4 48 |
| compact ≤999 | display-3 72 | display-4 48 | display-5 32 |
| short（H < 720） | 再降一级 | 再降一级 | 不变 |

#### CJK 规则

- 中日韩文本**不做大小写变换**（`textCase(.uppercase)` 只作用于拉丁文本）；标签中 CJK 字距归零。
- CJK 标题字重下限 300（Barlow 200 回退到 PingFang Ultralight 时过细）。
- 截断：单行尾部省略（`…`），曲名/艺人名最大 1 行，卡片标题最多 2 行；hover 显示完整 tooltip（`.help()`）。

### 2.3 间距、栅格、窗口断点

#### 间距（4pt 基数）

`space.1`=4 · `2`=8 · `3`=12 · `4`=16 · `5`=20 · `6`=24 · `8`=32 · `10`=40 · `12`=48 · `14`=56 · `16`=64 · `20`=80 · `24`=96

#### 窗口与布局

| Token | 值 | 说明 |
|---|---|---|
| 窗口最小 | 900 × 600 | |
| 窗口默认 | 1440 × 900 | |
| `layout.breakpoint.compact` | ≤ 999 | |
| `layout.breakpoint.regular` | 1000 – 1279 | |
| `layout.breakpoint.wide` | ≥ 1280 | |
| `layout.breakpoint.short` | H < 720 | |
| `layout.gutter` | 32 / 40 / 56 | compact / regular / wide 页面左右边距 |
| `layout.titlebar` | 28 | 隐藏标题栏的拖拽区高度 |
| `layout.trafficClearX` | 96 | 红绿灯安全区：此区域内（x<96, y<28）不得放可点元素 |
| `layout.pivotBar` | 64 | |
| `layout.miniPlayer` | 72 | |
| `layout.upNextRail` | 320 | 仅当窗口宽 ≥ **1200** 时常驻（原 1000，过窄导致与 meta 重叠） |
| `layout.drawer` | 360 | < 1200 时从右侧滑出，带模态遮罩 |
| `layout.card` | 180 – 240 | 自适应网格 `GridItem(.adaptive(minimum:180,maximum:240))` |
| `layout.row` | 56 / 44 | 标准 / 紧凑行高 |
| `layout.hit` | 28 / 36 | 最小可点区（mac 指针）/ 推荐 |

**拖拽区**：顶部 28pt 全宽为窗口拖拽区（`WindowDragGesture` / `.windowBackgroundDragBehavior(.enabled)`）；巨字标题可以延伸进该区域，但其中不得有可点元素。

### 2.4 描边、圆角、层级、动效

| Token | 值 |
|---|---|
| `stroke.hairline` | 1pt ink4 |
| `stroke.strong` | 1pt ink2（Secondary 按钮 hover） |
| `stroke.focus` | 2pt focusRing，外偏移 2pt |
| `stroke.accentBar` | 2pt accent（选中指示 / Toast 左缘） |
| `radius.*` | **0**（全部） |
| `elevation.0` | 无 |
| `elevation.1` | `0 1px 0 rgba(0,0,0,.4)` — 仅 MiniPlayer 顶边 |
| `elevation.2` | `0 24px 64px rgba(0,0,0,.55)` — Sheet / Toast / Drawer |
| `elevation.art` | `0 18px 40px rgba(0,0,0,.45)` — 大封面 |

| 动效 Token | 值 | 用途 |
|---|---|---|
| `motion.ease.standard` | cubic-bezier(0.22,0.61,0.36,1) | 绝大多数 |
| `motion.ease.emphasized` | cubic-bezier(0.16,1,0.3,1) | 全景切换、NowPlaying 进入 |
| `motion.ease.exit` | cubic-bezier(0.4,0,1,1) | 退出 |
| `motion.duration` | 80 / 140 / 220 / 360 / 600 ms | pressed / hover / 小转场 / 页面 / 全景 |
| reduced motion | 全部转场 → 0–80ms 交叉淡入；MiniPlayer 轮播停用 | 遵循 `accessibilityReduceMotion` |

---

## 3. 组件规范

所有组件：radius 0，最小点击区 28pt，必须实现 Default / Hover / Pressed / Focus-Visible / Disabled 五态（见 §4）。

### 3.1 Button

| 变体 | Default | Hover | Pressed | Disabled |
|---|---|---|---|---|
| **Primary** | accent 底 + onAccent 字 | accentHover | accentPressed + 下沉 1pt | ink4 底 + ink3 字 |
| **Secondary** | 透明 + 1pt ink4 描边 + ink 字 | 描边 ink2 + surfaceHover 底 | surfaceElevated 底 | 描边 ink4，字 ink3 |
| **Ghost** | 无底 + ink2 字 | ink 字 | accent 字 | ink3 字 |

| 尺寸 | 高度 | 水平内边距 | 字阶 |
|---|---|---|---|
| S | 28 | 12 | label-m |
| M | 36 | 20 | label-m |
| L | 44 | 28 | label-l |

- 图标与文字间距 8–10；图标 12pt。
- 每个视图**最多一个 Primary**（播放类主动作）。
- **决策：`+ NEW PLAYLIST` 使用 Secondary M**，快捷键 ⌘N。原 ink 实心底版本在 Playlists 页上抢走了"播放"的视觉主导。
- 废弃：`primaryButton(label:action:)` / `secondaryButton(label:action:)` 自由函数（`AlbumScreen.swift:286/307`）→ 改为 `ButtonStyle`：`.buttonStyle(.resonant(.primary, size: .m))`。

### 3.2 IconButton 与 Play Disc

- IconButton：28/36 方形点击区，图标 16，ink2 → hover ink + onArt.05/surfaceHover 洗色 → pressed accent。必须带 `.help("Shuffle (⌘S)")` tooltip。
- Play Disc：圆形是**唯一**允许的圆形 UI（播放符号的语义形状），accent 底 + onAccent 图标；尺寸 40 / 56 / 72。hover 时出现在卡片上的 disc 必须**可点**（当前为装饰）。

### 3.3 PivotNav

- display-4（compact 34）小写；当前项 ink，其余 ink3 → hover ink2；当前项下方无下划线，靠字色与全景位置。
- 支持：点击、⌘1–⌘5、触控板横向滑动、滚轮（Shift+滚轮）、← / → 方向键（焦点在 pivot 栏时）。
- 位置：pivot 栏左边距需避让红绿灯（x ≥ 96 或位于 titlebar 下方）。

### 3.4 FilterChip（筛选条）

- label-m 大写；默认 ink2 + 1pt ink4 描边；选中 ink 字 + 2pt accent 底边；hover 描边 ink2。
- 键盘：Tab 进入后 ← / → 移动，Space 选择。

### 3.5 Track Row（6 → 5 个统一变体）

一个 `ResonantTrackRow(variant:)`，共用同一网格与状态：

| 变体 | 列 | 行高 | 替换 |
|---|---|---|---|
| `.album` | 序号 · 标题 · 时长 · ⋯ | 56 | `TrackRow`（AlbumScreen.swift:183） |
| `.playlist` | 拖拽柄 · 封面 40 · 标题/艺人 · 专辑 · 时长 · ⋯ | 56 | `MacPlaylistEntryRow`、`LegacyPlaylistTrackRow` |
| `.artist` | 序号 · 封面 40 · 标题 · 专辑 · 时长 · ⋯ | 56 | `MacArtistTrackRow` |
| `.search` | 封面 48 · 标题/艺人·专辑 · 时长 · ⋯ | 56 | `SearchSongRow` |
| `.upNext` | 拖拽柄 · 封面 40 · 标题/艺人 · 时长 · × | 44 | `UpNextTrackRow` |

统一交互语义（**全部行一致**，以 Search 的现行语义为准）：
- 单击 = 选中；双击 / Return = 播放；Space = 播放/暂停当前；⌘-点击 / Shift-点击 = 多选；右键 = 上下文菜单。
- ⋯ 按钮在 hover **或** 选中 **或** 键盘焦点时显示（不只 hover）。
- 状态：hover → surfaceHover 底（**不缩进**，取消 hover 位移）；selected → surfaceElevated 底 + 2pt accent 左缘；playing → 标题 accent + 序号位替换为 EQ 动画；disabled（文件丢失）→ 整行 ink3 + "MISSING" 标签。
- 标题 title-2（upNext 为 title-3），副行 label-s ink2，时长 numeric ink3。

### 3.6 MediaCard

- 封面方形（180–240 自适应），下方 title-1（2 行）+ label-s ink2 副行。
- hover：封面上浮 elevation.art、出现**可点击**的 Play Disc 40（右下，距边 12）；pressed：封面缩放 0.98。
- 歌单封面 Mosaic：**只使用该歌单自身曲目的封面**；不足 4 张时用 1/2/3 张布局；0 首时显示 `mosaic-empty`（ink4 描边 + "+" 图标），**不得用无关专辑补位**。

### 3.7 GenreTile

- surfaceElevated 底 + 3pt 左侧色条（色值取该流派**播放最多的封面**主色，颜色只留在封面相关的装饰里），display-5 小写标题，label-s 计数 "128 TRACKS · 10 ALBUMS"，右上角旋转封面裁切。
- 点击进入**流派结果页**，而不只是把文字填入搜索框。

### 3.8 UnderlineInput

- 无边框，1pt ink4 底线；focus → 2pt accent 底线 + accent 光标；error → 底线 accent + 下方 label-s accent 错误信息。
- 尺寸：Sheet 内 display-3；搜索框 display-3 + 左侧搜索图标 + 右侧 `ESC` 清除提示。
- 占位符 ink3（新值，满足 3:1）。

### 3.9 Modal Sheet（Name / Delete / Picker）

- **必须使用真正的模态**：SwiftUI `.sheet` 挂在窗口上（或 `NSWindow.beginSheet`），后方的 ⌘1–5、Space 等菜单命令被阻断，VoiceOver 焦点被约束。现有的自绘 overlay 不阻断菜单命令。
- 宽 560–640，padding 32，surfaceElevated，elevation.2，背后 scrim.modal。
- 结构：label-s eyebrow → display-5 标题 → body-l 正文 → 右下按钮组（Cancel = Ghost/Secondary，确认 = Primary）。
- 键盘：Return = 默认动作（Create / Delete 都必须声明 `.keyboardShortcut(.defaultAction)`），Esc = 取消。
- Delete：标题写明对象 `delete "road at night"?`，正文说明后果与"可撤销 8 秒"。
- Picker（添加到歌单）：零圆角筛选输入（UnderlineInput）、零圆角复选框、"ALREADY IN" 标签、底部 `+ NEW PLAYLIST`（Ghost）。

### 3.10 Toast

- 左下（MiniPlayer 上方 16pt），surfaceElevated + 2pt accent 左缘，高 48，label-m 文字 + 可选动作按钮（Ghost "UNDO ⌘Z"）。
- 时长：纯信息 4s；含撤销 8s；错误常驻直到关闭；hover 时暂停计时。
- 宣布给 VoiceOver（`AccessibilityNotification.Announcement`）。

### 3.11 MiniPlayer

- 高 72，paper 底 + elevation.1；顶边 3pt 可拖动进度条（hover 变 6pt，显示时间提示）。
- 网格：封面 48 · 曲名（title-1）/ 艺人（label-s）· 控制组（prev / Play Disc 40 / next）· 音量 · Up Next 按钮。
- **取消"曲名 ↔ 下一首"自动轮播**；"下一首"预告改为固定位于右侧的 label-s ink3 文本 `NEXT · Paper Moons`，宽度不足时隐藏。reduce motion 下无任何轮播。
- 点击封面/曲名 → NowPlaying（⌘L 亦可）。

### 3.12 NowPlaying Console

- 背景：封面墙（旋转 -6°）+ 压暗层 0.62 + scrim.artTop + scrim.artBottom；所有前景色使用 onArt 梯度。
- 返回：36pt 方形 IconButton，位于 x=96（避开红绿灯），旁附 `NOW PLAYING` + `ESC` 提示。**取消 168pt 返回圆环**。
- 曲名 display-3（wide 可 display-2），艺人 title-1 onArt.72，来源 eyebrow label-s。
- Scrubber：轨道 4pt（onArt.24），hover 6pt + 圆形把手 12 + 时间提示；点击区高 24pt；时间码 numeric onArt.55。
- 控制：Shuffle / Prev / Play Disc 56 / Next / Repeat；右侧 Like（**需接入真实数据，否则移除**）/ 音量 / Up Next。
- Up Next：宽 ≥1200 为常驻 rail（320，scrim.panel）；<1200 为 drawer（360，模态遮罩，Esc 关闭）；两者**同一头部、同一行组件、同一动作**，只换容器。

### 3.13 状态组件

| 状态 | 构成 |
|---|---|
| Empty | display-5 小写标题 + body-l ink2 说明（1 句）+ 一个 Secondary 动作；可选 mosaic-empty 图形 |
| Not Found | `not found` display-4 + 原因 + "BACK ⌘[" Secondary；**禁止回退显示第一张专辑/艺人** |
| Loading | 骨架：surfaceElevated 块（封面/标题行/副行），1.2s 透明度呼吸 0.5↔1（reduce motion 下静止） |
| Local Error | Toast（错误常驻）+ 行内 ink2 说明 + "RETRY" Ghost |

---

## 4. 状态矩阵与无障碍

### 4.1 交互状态矩阵

| 组件 | Hover | Pressed | Focus-Visible | Selected | Disabled | Playing |
|---|---|---|---|---|---|---|
| Button Primary | accentHover | accentPressed + 1pt 下沉 | 2pt ink 外环 | — | ink4/ink3 | — |
| Button Secondary | 描边 ink2 + hover 底 | surfaceElevated | 2pt ink 外环 | — | ink3 字 | — |
| Button Ghost | ink 字 | accent 字 | 2pt ink 外环 | — | ink3 | — |
| IconButton | ink + 洗色 | accent | 2pt ink 外环 | accent（toggle on） | ink3 | — |
| Pivot | ink2 | ink | 2pt ink 下划外环 | ink | — | — |
| Chip | 描边 ink2 | — | 2pt ink 外环 | 2pt accent 底边 | ink3 | — |
| Track Row | surfaceHover | surfaceElevated | 2pt ink 内环 | surfaceElevated + accent 左缘 | ink3 + MISSING | 标题 accent + EQ |
| MediaCard | 上浮 + Play Disc | 0.98 | 2pt ink 外环（围封面） | — | — | 角标 EQ |
| GenreTile | surfaceHover | 0.99 | 2pt ink 外环 | — | — | — |
| UnderlineInput | 底线 ink2 | — | 2pt accent 底线 | — | ink3 | — |
| Scrubber | 6pt + 把手 + 时间提示 | 拖动中 | 2pt ink 外环 + ←/→ 5s | — | onArt.24 | — |

**焦点规则**：
1. Focus-visible 只在键盘导航时出现（`@FocusState` + `.focusEffectDisabled()` 后自绘环；不在鼠标点击后出现）。
2. 焦点环与选中态**不得同时以同一视觉表示**：选中用 accent 左缘/底色，焦点用 ink 外环，二者可叠加但可区分。
3. 默认画板不展示焦点环；焦点仅出现在 02-Components 的 focus-visible 规格行与 01-Foundations 的焦点章节。

### 4.2 键盘与快捷键

“现有”= `Apps/macOS/MacSystemCommands.swift` 已实现；“新增”= 本规范要求补齐。

| 动作 | 快捷键 | 状态 |
|---|---|---|
| 切换 Pivot | ⌘1–⌘5 | 现有 |
| 全景翻页 | pivot 栏焦点时 ← / →；触控板横扫；Shift+滚轮 | 新增 |
| 返回 | ⌘[ | 现有 |
| 前进 | ⌘] | 新增 |
| 关闭 NowPlaying / Sheet / Drawer | Esc | 部分现有（Sheet、Drawer、搜索）；NowPlaying 新增 |
| 搜索 | ⌘F | 现有 |
| 新建歌单 | ⌘N | 新增 |
| 播放/暂停 | Space（非文本输入焦点时） | 现有 |
| 上一首 / 下一首 | ⌘← / ⌘→ | 现有 |
| 快退 / 快进 15s | ⇧⌘← / ⇧⌘→；Scrubber 焦点时 ← / → 5s | 现有 / 新增 |
| 音量 | ⌘↑ / ⌘↓ | 现有 |
| NowPlaying | ⌘L | 现有 |
| Up Next | ⌥⌘U | 新增 |
| 撤销 | ⌘Z（删除歌单、移出 Up Next、移出歌单） | 新增 |
| 列表 | ↑/↓ 移动，Return 播放，⌘A 全选，Delete 移除（歌单/Up Next 内） | 新增（Search 已有方向键/Return） |

### 4.3 无障碍清单

- 对比度：见 §2.1；信息性文字 ≥ 4.5:1（ink2 起），UI 组件/大字 ≥ 3:1（ink3 起）。
- 所有 IconButton 有 `accessibilityLabel` 与 `.help()`。
- 行：`accessibilityElement(children: .combine)`，label = "标题, 艺人, 时长"，traits 含 `.isSelected` / "正在播放"。
- 全景页：每个 pivot 页为 `accessibilityElement(children: .contain)` 并带 heading trait。
- Reduce Motion：取消全景惯性动画、MiniPlayer 轮播、骨架呼吸、EQ 动画（改为静态三竖条）。
- Increase Contrast：ink2 → `#A39D94`，ink3 → `#8A847B`，描边 ink4 → ink3。
- 动态字号（macOS 无系统级 Dynamic Type）：提供设置中的"文字大小"三档，映射整个字阶 ×0.9 / ×1 / ×1.15。

---

## 5. SwiftUI 迁移清单

> 本 PR 只新增设计文件，不改 Swift。以下为后续实现工单的建议拆分（每条可对应一个 GitHub issue）。

### 5.1 Tokens

- [ ] `ResonantColors.swift`：新增语义名 `surfaceElevated`（= paper2）、`surfaceHover`（= paper3）、`accent`/`accentHover`/`accentPressed`/`onAccent`/`focusRing`；`ink3` dark 值 `0x4A463F → 0x736D64`；删除 `magentaSoft`；`magenta` 保留为 `accent` 的 deprecated 别名。
- [ ] 新增 `Resonant.OnArt`（100/72/55/40/24/12/05）与 `Resonant.Scrim`（modal/artTop/artBottom/panel）；替换 `NowPlayingScreen.swift` 内所有 `Color.white.opacity(_)` / `Color.black.opacity(_)`。
- [ ] 删除 `PlayerChrome.swift:154` 的 `Color(red:0.93,green:0.18,blue:0.55)`（#ED2E8C），改用 `accent`。
- [ ] 窗口背景：`Color(white:0.10)`（`TileWallView.swift:100`、`CanvasTileWallView.swift:147`）及窗口 `backgroundColor` → `paper`。
- [ ] `ResonantFonts.swift`：新增 `enum ResonantTextStyle { display1…display5, title1…title3, labelL, labelM, labelS, numeric, body, bodyL }` 与 `.resonantText(_ style:)` modifier（含 em→pt 字距换算、行高、textCase 规则、CJK 例外）；`display(_ size:)` / `mono(_ size:)` 自由尺寸 API 标为 deprecated。
- [ ] `resonantTag(size:tracking:)` → `.resonantText(.labelM)`；全仓搜索 `size: 9` 标签提升到 10。
- [ ] `ResonantLayout.swift`：新增 `ResonantBreakpoint`（compact/regular/wide/short）与 gutter、trafficClearX、titlebar、upNextRailMinWidth = 1200。
- [ ] `HomeScreen.swift:466` 的 `150 * scale` 连续缩放 → 按断点选择 display-1/2/3。

### 5.2 组件

- [ ] `ResonantButtonStyle(variant:size:)` 实现五态；替换 `primaryButton` / `secondaryButton`（`AlbumScreen.swift:286/307`）；`+ NEW PLAYLIST` 改 Secondary。
- [ ] `ResonantIconButton` 统一 hover/pressed/focus + `.help()`。
- [ ] `ResonantTrackRow(variant:)` 合并 `TrackRow`、`MacPlaylistEntryRow`、`LegacyPlaylistTrackRow`、`MacArtistTrackRow`、`SearchSongRow`、`UpNextTrackRow`（tvOS 的 `TvTrackRow` 随 PR #69 删除）；统一"单击选中 / 双击播放"。
- [ ] `ResonantMediaCard`：可点击 Play Disc；Mosaic 不再用无关专辑补位。
- [ ] `ResonantGenreTile`：流派结果路由。
- [ ] `FilterChipRow`：键盘导航 + focus-visible。
- [ ] `UnderlineInput`：抽出共用组件（Sheet、搜索、Picker 筛选）。
- [ ] `MacPlaylistSheets.swift`：自绘 overlay → `.sheet`；Create/Delete 声明 `.keyboardShortcut(.defaultAction)`；Picker 去掉系统圆角 TextField。
- [ ] `ResonantToast`：时长 4s/8s/常驻、Undo 动作、hover 暂停、VoiceOver 播报；`ResonantApp.swift:255` 的 2s 固定延迟移除。
- [ ] `ResonantApp.swift:293/306/319` 的 `catch {}` → 错误 Toast。
- [ ] `MiniPlayer.swift`：移除 meta 轮播（`rotatorTask`）；进度条 3pt→hover 6pt。
- [ ] `NowPlayingScreen.swift`：返回圆环（:264，168pt）→ 36pt IconButton @x96；scrubber 2pt（:384/:388）→ 4/6pt + 把手 + 24pt 点击区；rail 阈值 1000（:158/:174/:209/:230）→ 1200；rail 与 drawer 共用组件；`liked`（:14）接入数据或移除。

### 5.3 视图与交互

- [ ] Album / Playlist / Artist 详情：头部随列表一起滚动（或滚动后折叠为 56pt 紧凑头）。
- [ ] Home 全景：滚轮/触控板横向手势 + ←/→ + 分页指示器可点（`HomeScreen.swift:293` 只有 `DragGesture`）。
- [ ] 路由未找到：`ResonantApp.swift:128/385-387/446` 删除 `?? library.albums.first` 回退，进入 Not Found 视图。
- [ ] Playlists 空状态、加载骨架、错误态。
- [ ] 全局 focus-visible 与快捷键表（§4.2）。
- [ ] Settings（`LibrarySourcesSettingsView.swift`）套用 Resonant 字阶与颜色。
- [ ] 窗口拖拽区：顶部 28pt 透明拖拽区；红绿灯安全区内无可点元素。
- [ ] `ArtistScreen.swift:149` "TOP TRACKS" → "TRACKS"（数据并非按播放次数排序）。

---

## 6. 画布索引（`design/canvas/`）

| 文件 | 尺寸 | 内容 |
|---|---|---|
| `01-Foundations.dc.html` | 2200 × 5240 | 颜色、对比度表、onArt、字阶样张、CJK、间距、断点、标题栏/拖拽区、描边/层级、动效曲线、焦点 |
| `02-Components.dc.html` | 2200 × 6120 | 按钮矩阵 + new-playlist 决策、IconButton/Play Disc、Pivot/Chip/Back、5 种 Track Row 与状态矩阵（焦点单独一行）、MediaCard、GenreTile、UnderlineInput、3 个 Sheet、Toast、空/未找到/错误/加载 |
| `03-Home-Browse.dc.html` | 3120 × 4840 | Home 全景、Albums、Album 详情、Playlists、Artists（索引条）、Search 结果、Album 900×600、Search 空（流派）、Playlists 空、Not Found、Loading、本地错误 Toast |
| `04-Player-NowPlaying.dc.html` | 3120 × 3200 | MiniPlayer 状态与解剖、Up Next 规则、NowPlaying wide+rail（scrubber hover）、rail 关闭、compact、compact drawer |
| `canvas.json` | — | 画板坐标、页面、启动视图 |
| `ds/resonant/tokens.css` · `components.css` | — | 画布共享样式（tokens.css 由 `design/system/tokens.css` 复制） |
| `_runtime/*.js` | — | OpenDesign DC 运行时（复制自参考项目，未修改） |

示例数据（专辑、艺人、曲目）全部为虚构。
