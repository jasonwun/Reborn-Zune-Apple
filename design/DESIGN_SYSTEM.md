# Resonant 设计系统 · Reborn Zune（macOS）

> 版本 1.5（Depth & Byline）· 仅 macOS · 仅深色主题（token 为语义化命名，未来可加浅色主题）
> 源文件：`design/system/tokens.json`（权威）、`design/system/tokens.css`（Web/画布实现）、`design/canvas/*.dc.html`（OpenDesign 画布）
> 画布生成器：`python3 design/tools/build_canvas.py`

---

## 0. 目录

1. 设计原则
2. Tokens
   2.1 颜色与对比度表
   2.2 字体与字阶（14 级，em 字距表）
   2.3 间距、栅格、窗口断点
   2.4 描边、圆角、层级、动效
3. 组件规范
4. 状态矩阵与无障碍（a11y）
5. 实现状态与待办
6. 画布索引

---

## 1. 设计原则

| # | 原则 | 含义 |
|---|------|------|
| P1 | **字即界面（Type is the interface）** | 层级只靠字号、字重与留白建立；不用卡片阴影、圆角、毛玻璃制造层级。 |
| P2 | **单一强调色** | 品红 `#FF0080` 是唯一 UI 强调色：主动作（播放）、当前项、进度、焦点外的选择指示。封面色不做强调色；在 Home、专辑、艺人及歌单详情中取一个暗色染背景（§3.14–3.15）。 |
| P3 | **零圆角、零玻璃** | 所有 UI 元素 radius = 0。例外只有三类：Play Disc 与 scrubber 把手（圆形，属于形状而非圆角）；macOS 窗口与红绿灯；以及 macOS 为 `.sheet` 容器绘制的系统圆角（平台例外，接受它，Sheet 内部一律 radius 0，不用私有 API 去掉）。 |
| P4 | **巨字但不挤压内容** | 展示字（display）可以出血、可以被窗口裁切，但**不得挤压可操作内容**：在 900×600 下列表区仍须至少显示 5 行。 |
| P5 | **Mac 原生交互优先** | 鼠标、触控板、键盘三者等价：每个可点元素有 hover / pressed / focus-visible；全景可滚轮/触控板/方向键；有标准快捷键。 |
| P6 | **状态完整** | 每个视图都有 空 / 加载 / 错误 / 未找到 四种非理想状态的设计。 |
| P7 | **可逆优先** | 破坏性操作提供撤销（Toast + ⌘Z，8 秒），而不是只靠确认对话框。 |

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
| `scrim.artTop` | 左上角椭圆径向渐变：中心 `(0,0)`，rx `480pt`，ry `200pt`；`#0E0D0A` alpha 0.72 → 0（归一化半径 0–100%） | NowPlaying 左上角，只衬在红绿灯、返回键与 `NOW PLAYING / ESC` 后；半径外透明 |
| `scrim.artBottom` | 0 → 0.86（40–100%） | NowPlaying 底部控制台 |
| `scrim.panel` | `rgba(22,21,18,0.96)` | Up Next rail / drawer（近乎不透明，**不是毛玻璃**，不加 blur） |

**删除**：`#ED2E8C`、`magentaSoft #FFD3E6`（无使用场景）、封面取色强调（取色只用于 Home / 专辑详情的暗背景）。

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

字体随 app 打包（`Sources/RebornZuneCore/Resources/Fonts/`），由 `ResonantFonts.ensureRegistered()` 通过 `CTFontManagerRegisterFontsForURL` 注册。画布使用同一批字体文件（`design/canvas/ds/resonant/fonts/` + `fonts.css`），不依赖网络字体。

#### 字阶（14 级）

数值以 `tokens.json` 为准；`ResonantTextStyle`（`Sources/RebornZuneCore/Design/ResonantFonts.swift`）与之一一对应。

| Token | 字号 / 行高 | 字重 | 字距（em） | 大小写 | 字族 | 典型用法 |
|---|---|---|---|---|---|---|
| `display-1` | 128 / 0.86 | 200 | **-0.035em** | 小写 | Barlow C. | 大标题备用级 |
| `display-2` | 96 / 0.88 | 200 | **-0.03em** | 小写 | Barlow C. | 流派标题（wide）。列表页不再重复页名 |
| `display-3` | 72 / 0.9 | 300 | **-0.025em** | 小写 | Barlow C. | 歌单 / 艺人详情标题、流派标题（compact） |
| `display-4` | 48 / 0.95 | 300 | **-0.02em** | 小写 | Barlow C. | 空状态 / 未找到标题、Sheet 标题 |
| `display-5` | 32 / 1.0 | 300 | **-0.015em** | 原样 | Barlow C. | Artist 行名、GenreTile、NowPlaying 曲名 |
| `title-1` | 24 / 1.1 | 400 | **-0.005em** | 原样 | Barlow C. | 曲目行标题（专辑 / 歌单）、大卡片标题 |
| `title-2` | 20 / 1.15 | 400 | **0** | 原样 | Barlow C. | 卡片标题、搜索行标题、MiniPlayer 曲名 |
| `title-3` | 17 / 1.2 | 500 | **+0.005em** | 原样 | Barlow C. | Up Next 行、紧凑列表 |
| `label-l` | 12 / 1.33 | 500 | **+0.14em** | 大写 | JetBrains Mono | 按钮 M/L、Sheet 动作 |
| `label-m` | 11 / 1.45 | 500 | **+0.16em** | 大写 | JetBrains Mono | Chip、meta 行、eyebrow、按钮 S |
| `label-s` | 10 / 1.6 | 500 | **+0.18em** | 大写 | JetBrains Mono | 微标签、计数、快捷键提示（**下限 10pt**） |
| `numeric` | 12 / 1.33 | 400 | **+0.02em**，`tnum` | 原样 | JetBrains Mono | 时长、时间码、曲序号 |
| `body` | 13 / 1.54 | 400 | 0 | 原样 | SF Pro | 说明文字、设置、Toast 正文 |
| `body-l` | 15 / 1.47 | 400 | 0 | 原样 | SF Pro | 空状态说明、Sheet 正文 |

> 字距一律用 em：SwiftUI 中 `tracking = size × em`（例：label-m 11 × 0.16 = 1.76pt）。

#### 响应式降级（按窗口宽度断点，而非连续缩放）

Home 与专辑详情的标题另用 §3.14 的四档，不走这张表。

| 断点 | 页面巨字 | 详情标题 | 区块标题 |
|---|---|---|---|
| wide ≥1280 | display-1 128 | display-2 96 | display-4 48 |
| regular 1000–1279 | display-2 96 | display-3 72 | display-4 48 |
| compact ≤999 | display-3 72 | display-4 48 | display-5 32 |
| short（H < 720） | 再降一级 | 再降一级 | 不变 |

#### CJK 规则

- 中日韩文本**不做大小写变换**（`textCase(.uppercase)` 只作用于拉丁文本）；标签中 CJK 字距归零。
- 大标题里的中日韩文字按同档拉丁字号 × 0.86（取 4 的倍数）、行高 1.08：方块字占满字框，同字号会显得更大。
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
| `layout.titlebar` | 28 | 透明标题栏的拖拽区高度（不绘制） |
| `layout.trafficClearX` | 96 | 红绿灯安全区：此区域内（x<96, y<28）不得放可点元素 |
| `layout.pivotBar` | 104 / 80 | wide、regular / compact，含顶部留白 48 / 36 |
| `layout.miniPlayer` | 72 | |
| `layout.upNextRail` | 320 | 仅当窗口宽 ≥ **1200** 时常驻（原 1000，过窄导致与 meta 重叠） |
| `layout.drawer` | 360 | < 1200 时从右侧滑出，带模态遮罩 |
| `layout.card` | 180 – 240 | 自适应网格 `GridItem(.adaptive(minimum:180,maximum:240))` |
| `layout.row` | 56 / 44 | 标准 / 紧凑行高 |
| `layout.hit` | 28 / 36 | 最小可点区（mac 指针）/ 推荐 |

**透明标题栏**：窗口没有独立的标题栏色带。页面内容（paper 或 NowPlaying 专辑墙）一直铺到窗口顶边，系统只绘制左上角的红绿灯；不画底色、模糊、分隔线、窗口标题。实现为 `.windowStyle(.hiddenTitleBar)` + `titlebarAppearsTransparent` + `.fullSizeContentView`。透明的是标题栏，不是窗口：窗口保持不透明，桌面不会透出来。见画板 03 的 3.0a / 3.0b。

**拖拽区**：顶部 28pt 全宽为窗口拖拽区（`WindowDragGesture` / `.windowBackgroundDragBehavior(.enabled)`）；巨字标题可以延伸进该区域，但其中不得有可点元素。

### 2.4 描边、圆角、层级、动效

| Token | 值 |
|---|---|
| `stroke.hairline` | 1pt ink4 |
| `stroke.strong` | 1pt ink2（Secondary 按钮 hover） |
| `stroke.focus` | 2pt focusRing，外偏移 2pt |
| `stroke.accentBar` | 2pt accent（选中指示 / Toast 左缘） |
| `radius.*` | **0**（全部；例外见 P3） |
| `elevation.0` | 无 |
| `elevation.1` | `0 1px 0 rgba(0,0,0,.4)` — 仅 MiniPlayer 顶边 |
| `elevation.2` | `0 24px 64px rgba(0,0,0,.55)` — Sheet / Toast / Drawer |
| `elevation.art` | `0 18px 40px rgba(0,0,0,.45)` — 大封面 |

| 动效 Token | 值 | 用途 |
|---|---|---|
| `motion.ease.standard` | cubic-bezier(0.22,0.61,0.36,1) | 绝大多数 |
| `motion.ease.emphasized` | cubic-bezier(0.16,1,0.3,1) | Non-spatial emphasis |
| `motion.ease.exit` | cubic-bezier(0.4,0,1,1) | 退出 |
| `motion.duration` | 80 / 140 / 220 / 360 / 600 / 900 ms | pressed / hover / 小转场 / 页面 / Return / Home 换专辑 |
| motion.homeSpring | 临界阻尼，ω = 9.4 s⁻¹ | Home 换专辑与回弹，§3.14 |
| reduced motion | 全部转场 → 0–80ms 交叉淡入 | 遵循 `accessibilityReduceMotion` |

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
| hero | 44（compact 36） | 20（16） | Barlow Condensed 500，18（17），原大小写，无图标 |

- hero 只用在 Home、专辑详情、流派页的主动作行。
- 图标与文字间距 8–10；图标 12pt。
- 每个视图**最多一个 Primary**（播放类主动作）。
- **决策：`+ NEW PLAYLIST` 使用 Secondary M**，快捷键 ⌘N。原 ink 实心底版本在 Playlists 页上抢走了"播放"的视觉主导。
- 废弃：`primaryButton(label:action:)` / `secondaryButton(label:action:)` 自由函数（`AlbumScreen.swift:286/307`）→ 改为 `ButtonStyle`：`.buttonStyle(.resonant(.primary, size: .m))`。

### 3.2 IconButton 与 Play Disc

- IconButton：28/36 方形点击区，图标 16，ink2 → hover ink + onArt.05/surfaceHover 洗色 → pressed accent。必须带 `.help("Shuffle (⌘S)")` tooltip。
- Play Disc：圆形是**唯一**允许的圆形 UI（播放符号的语义形状），accent 底 + onAccent 图标；尺寸 36（迷你播放器）/ 40 / 56 / 72。hover 时出现在卡片上的 disc 必须**可点**（当前为装饰）。

### 3.3 PivotNav

- Pivot 就是页面标题，页内不再重复页名。40 / 48、字重 300、字距 -0.01em（compact 32 / 40），小写，间距 40（28）。当前项 ink，其余 onArt.55 → hover onArt.72，无下划线。
- 支持：点击、⌘1–⌘5、触控板横向滑动、滚轮（Shift+滚轮）、← / → 方向键（焦点在 pivot 栏时）。
- 位置：每页相同。顶部 48（36），首字母墨迹对齐页面左边距 56（32），在红绿灯下方，不需要横向避让。右侧只放设置。
- 返回：专辑、艺人、歌单、流派四种详情页的内容首行都放 `‹ back`（箭头图标 20 + Barlow 20 / 28、400，小写，onArt.72 → hover ink；箭头墨迹对齐页面左边距，距 pivot 栏 16 / compact 12，行高 28）。各页位置相同，不随内容滚动；tooltip 写明去处和快捷键，如 `Back to albums (⌘[)`。列表页不放。
- **跨页固定导航（只看宽度，不看高度）**：宽 < 1000 时 Pivot 顶边距 36、导航框高 80，`‹ back` 链接框 y 92–120（返回行底 120）；宽 ≥ 1000 时 Pivot 顶边距 48、导航框高 104，`‹ back` 链接框 y 120–148（返回行底 148）。所有详情页共用这组默认值，专辑页禁止在最小窗口或矮窗口用特例压缩 Pivot 或返回行。

**返回规则**

- `‹ back`、⌘[、Esc 三者结果相同：回到来源页，不是固定回到列表。例：艺人 → 专辑 → 返回，回到那位艺人。
- Esc 的顺序：先关 Sheet / 菜单 / Drawer，再返回上一页。搜索页有搜索词时，Esc 先清空搜索词。
- 返回后保留离开时的状态：Home 停在同一张专辑；列表保留滚动位置与排序，排序标签必须与内容一致；搜索保留搜索词与结果位置。
- 搜索的 SHOW ALL 算一级：返回先回到全部结果，再返回才离开搜索。换搜索词时回到全部结果。
- 任何状态都要有可见出口。曲库为空、加载中、读取失败时，状态页必须带 pivot 栏；NowPlaying 在这些状态下也保留自己的返回键。

### 3.4 FilterChip（筛选条）

- label-m 大写；默认 ink2 + 1pt ink4 描边；选中 ink 字 + 2pt accent 底边（不填底色）；hover 描边 ink2。
- 列表页表头（Albums / Playlists / Artists / 流派）：一行 label-s ink2 大写，`·` 分隔，如 `COLLECTION · 248 ALBUMS · A → Z`、`YOUR LISTS · 6 TOTAL`、`COLLECTION · 142 ARTISTS`、`GENRE · 64 TRACKS · 6 ALBUMS`；排序筛选条在同一行右侧。
- 键盘：Tab 进入后 ← / → 移动，Space 选择。

### 3.5 Track Row（6 → 5 个统一变体）

一个 `ResonantTrackRow(variant:)`，共用同一网格与状态：

| 变体 | 列 | 行高 | 替换 |
|---|---|---|---|
| `.album` | 序号 · 标题 · 时长 · options | 56 | `TrackRow`（AlbumScreen.swift:183） |
| `.playlist` | 序号 · 封面 40 · 标题/艺人 · 专辑 · 时长 · options | 56 | `MacPlaylistEntryRow`、`LegacyPlaylistTrackRow` |
| `.artist` | 序号 · 封面 40 · 标题 · 专辑 · 时长 · options | 56 | `MacArtistTrackRow` |
| `.search` | 封面 48 · 标题/艺人·专辑 · 时长 · options | 56 | `SearchSongRow` |
| `.upNext` | 拖拽柄 · 封面 40 · 标题/艺人 · 时长 · × | 44 | `UpNextTrackRow` |

统一交互语义（**全部行一致**，以 Search 的现行语义为准）：
- 单击行 = 选中，单击歌名 = 播放；双击 / Return = 播放；Space = 播放/暂停当前；⌘-点击 / Shift-点击 = 多选；右键 = 上下文菜单。
- options 按钮在 hover **或** 选中 **或** 键盘焦点时显示（不只 hover）。
- 状态：hover → surfaceHover 底（**不缩进**，取消 hover 位移）；selected → surfaceElevated 底 + 2pt accent 左缘；playing → 标题 accent + 序号位替换为 EQ 动画；disabled（文件丢失）→ 整行 ink3 + "MISSING" 标签。
- 标题 title-2（upNext 为 title-3），副行 label-s ink2，时长 numeric ink3。

### 3.6 MediaCard

- 封面方形（180–240 自适应），下方 title-1（2 行）+ label-s ink2 副行。
- hover：封面上浮 elevation.art、出现**可点击**的 Play Disc 40（右下，距边 12）；pressed：封面缩放 0.98。
- 歌单封面 Mosaic：**只使用该歌单自身曲目的封面**；不足 4 张时用 1/2/3 张布局；0 首时显示 `mosaic-empty`（ink4 描边 + "+" 图标），**不得用无关专辑补位**。

### 3.7 GenreTile

- surfaceElevated 底 + 3pt 左侧色条（色值取该流派**播放最多的封面**主色，颜色只留在封面相关的装饰里），display-5 小写标题，label-s 计数 "128 TRACKS · 10 ALBUMS"，右上角旋转封面裁切。
- 点击进入**流派结果页**（已上线，见画板 03 · 3.13 / 3.14）：`‹ back`（§3.3）+ `GENRE · N TRACKS · N ALBUMS`，流派名作页面标题，`▶ PLAY GENRE` Primary，下接 ALBUMS 网格与 TRACKS 搜索行。

### 3.8 UnderlineInput

- 无边框，1pt ink4 底线；focus → 2pt accent 底线 + accent 光标；error → 底线 accent + 下方 label-s accent 错误信息。
- 尺寸：Sheet 内 display-3；搜索框 display-3 + 左侧搜索图标 + 右侧 `ESC` 清除提示。
- 占位符 ink3（新值，满足 3:1）。

### 3.9 Modal Sheet（Name / Delete / Track Picker / Playlist Picker）

- 真正的模态：SwiftUI `.sheet` 挂在窗口上，后方的 ⌘1–5、Space 等菜单命令被阻断，VoiceOver 焦点被约束。
- Name / Delete 宽 560；Track Picker 640 × 560。padding 32，`presentationBackground(surfaceElevated)`，elevation.2，背后 scrim.modal。
- 圆角：macOS 绘制的 sheet 容器圆角是平台例外（见 P3）；sheet 内部所有元素 radius 0。
- 按钮一律 S 号。
- 结构：label-s eyebrow → display-4 标题 → body-l 正文 → 右下按钮组（Cancel = Ghost，确认 = Primary）。
- 键盘：Return = 默认动作（Create / Delete 都必须声明 `.keyboardShortcut(.defaultAction)`），Esc = 取消。
- Delete：标题写明对象 `delete "road at night"?`，正文说明后果与"可撤销 8 秒"；确认按钮写明动词 `DELETE PLAYLIST`。
- Track Picker（向当前歌单添加曲目，已上线）：eyebrow `ADD TRACKS` + 右侧 `N SELECTED`、UnderlineInput 筛选、零圆角复选框行（标题 + 艺人）、`CANCEL` + `ADD SELECTED TRACKS`。
- Playlist Picker（把选中曲目加到某个歌单，**目标设计，尚未实现**；现状为上下文菜单 `AddToPlaylistMenu`）：UnderlineInput 筛选、零圆角复选框、"ALREADY IN" 标签、底部 `+ NEW PLAYLIST`（Ghost）。

### 3.10 Toast

- 底部居中，MiniPlayer 上方 20pt（距窗口底 92pt）；surfaceElevated + 2pt accent 左缘，最小高 48，body 文字 + 可选动作按钮（Ghost `UNDO ⌘Z`；错误为 Ghost `DISMISS`）。
- 时长：纯信息 4s；含撤销 8s；错误常驻直到关闭；hover 时暂停计时。
- 每条 Toast 都播报给 VoiceOver（`AccessibilityNotification.Announcement`）。

### 3.11 MiniPlayer

- 高 72，paper 底。封面 48 与页面边距（56 / 40 / 32）对齐，曲名 title-2、艺人 Barlow 17 / 20 各一行，超长尾部省略，悬停显示全名。点击封面或曲名打开 NowPlaying（⌘L）。右侧保留音量与 Up Next。取消顶边通栏进度和右侧重复时间。
- **中轴固定在窗口中心**。上排 y = 0–28，已播时间、短轨、总时长从左到右常显。短轨宽 324（窗口 ≥1100）或 196（<1100），两端间距各 12。时间用 JetBrains Mono 13、等宽数字，两端预留相同宽度（至少 34，按总时长扩至能容纳 h:mm:ss），靠轨道对齐。下排中心 y = 46，随机、上一首、播放 / 暂停圆钮 36、下一首、循环。两排命中区不重叠。左右内容距中区至少 24。See §3.16 for the shared byline at all widths.
- **定位**。整条轨道命中高 28，静止 3，已播 accent、余轨 ink3。悬停、键盘焦点或拖动时加粗至 5，显示 10 的圆形把手和时间提示，不挤动下排。悬停只预览。点击直接跳转，拖动时已播时间和填充跟手，松手提交，越界钳至首尾，取消恢复原值，保持原播放状态。零进度显示 0:00，轨道保留。无曲目时显示空状态并禁用播放组，时长未知时禁用定位。
- **键盘**。Tab 聚焦可调节滑块，显示 2pt 焦点环，← / → 每次 ±5 秒，事件不传给全景页。⇧⌘← / → 仍为全局 ±15 秒。VoiceOver 可读已播和总时长并增减。

### 3.12 NowPlaying Console

- 背景：封面墙（不旋转，1×1 与 2×2 混排的暗场瓷贴，由 zuneLighting 光池照亮）+ 左上角局部 scrim.artTop + scrim.artBottom；所有前景色使用 onArt 梯度。封面墙本身已是 zuneLighting 照亮的暗场表面，因此移除全墙 scrim.artDim：统一压暗会压垮光池，削弱峰值亮度与层次。
- 返回：36pt 方形 IconButton，位于 x=96（避开红绿灯），旁附 `NOW PLAYING` + `ESC` 提示。**取消 168pt 返回圆环**。
- 曲名 display-3（wide 可 display-2），小写显示；艺人 title-1 onArt.72，来源 eyebrow label-s（`FROM 专辑 · 年份`）。
- Scrubber：轨道 4pt（onArt.24），hover 6pt + 圆形把手 12 + 时间提示；点击区高 24pt；时间码 numeric onArt.55。
- 控制：三组排布——左 Shuffle / Repeat；中 Prev / Play Disc 56 / Next（居中于播放条宽度）；右 Up Next / 音量（Like 无持久数据，已移除）。
- Up Next：宽 ≥1200 为常驻 rail（320，scrim.panel）；<1200 为 drawer（360，模态遮罩，Esc 关闭）；两者**同一头部、同一行组件、同一动作**，只换容器。

### 3.13 状态组件

| 状态 | 构成 |
|---|---|
| Empty | display-4 小写标题 + body-l ink2 说明（1 句）+ 一个 Secondary 动作；可选 mosaic-empty 图形 |
| Not Found | display-4 标题 + 原因 + "BACK ⌘[" Secondary；**禁止回退显示第一张专辑/艺人** |
| Loading | 骨架：surfaceElevated 块（封面/标题行/副行），1.2s 透明度呼吸 0.5↔1（reduce motion 下静止） |
| Local Error | 写入失败（歌单）：错误 Toast，常驻，`DISMISS` 关闭。读取失败（资料库 / 流派结果）：页内 display-4 + 说明 + `RETRY` Secondary |

### 3.14 Home 与专辑详情的大标题

一屏一张专辑，右侧露出下一张，首尾循环。可交互版：`canvas/Home-Prototype.html`；静态画板：03 的 3.1a–3.1h。

| 元素 | 1440 × 900 | 900 × 600 | 位置 |
|---|---|---|---|
| 标题（拉丁） | 168 · 132 · 104 · 80 | 104 · 84 · 64 · 48 | 首行墨迹顶端 y 见「窗口尺寸」；行高 0.905，字距 -0.035em；字重 200，≤104（≤64）用 300 |
| 标题（中日韩） | 144 · 112 · 88 · 68 | 88 · 72 · 56 · 40 | 同上；行高 1.08，字距 0，字重 300 |
| 版本副行 | 24 / 32，400，onArt.72 | 20 / 24 | 标题下 12（8） |
| 封面 | 288 | 184 | 左下，底边距播放条 56（44） |
| 艺人 | 36，300（CJK 30） | 28（CJK 24） | 封面右侧 32（24），墨迹顶端对齐封面顶边 |
| 曲目 | 20 / 28，400，80% ink（CJK 18） | 18 / 26（CJK 16） | 最多 6（3）行；超出时显示 5（2）行 + `N more` |
| 按钮 | hero 44 | hero 36 | 底边对齐封面底边 |

- **窗口尺寸**：宽 < 1000 或高 < 800 时，用 900 × 600 一列的尺寸；页面边距和 Pivot 只看宽度（§2.3）。首行墨迹顶端 y：宽 < 1000 为 104；宽 ≥ 1000 且高 < 800 为 124；其余 156。标题可用高度从这个 y 算起，放不下就降一档字号，最小档的行数也受它限制。
- **对齐**：标题、艺人、封面、Pivot 的左缘都按字形墨迹对齐页面边距，需补偿首字母的左侧空隙。标题第二行起用 onArt.55。
- **长名字**：从最大档往下试，前三档最多 2 行，最小档 3 行；英文在空格处断，中文按词断，不留单字成行。标题右缘距窗口右缘至少留 119 + 173（compact 54 + 104），不碰下一张专辑。括号内的版本信息移到副行。最小档仍放不下才省略，省略号前不留半个词，hover 显示全名。
- **背景**：专辑自己的封面，宽 = 窗口宽 + 448，去色，再乘上一个封面取色（oklch L 0.56，C ≤ 0.12），上面压暗。取色不进入任何控件。
- **四层共用连续页坐标**。一页宽 W 为相邻封面左缘距离（1440 窗口为 1267，900 窗口为 796）。背景漂移 200 并溶解，标题近落点速度约为封面的 0.45（长标题按需提速避免碰撞），封面 1:1，艺人、曲目、按钮逐行错开 38。拖动、松手、方向键及点下一张都走同一路径。静止时各层对齐，导航和底栏固定。
- **柔和减速**。从当前页坐标 x₀、当前速度 v₀（页/秒）到目标 q，取 d = x₀ − q，t 为秒，x(t) = q + [d + (v₀ + 9.4d)t] exp(−9.4t)。静止出发 150 / 300 / 600ms 约走 41% / 77% / 98%，最长 900ms 后落定。连续独立按键按既有目标 ±1，忽略系统自动重复，反向也保留瞬时位置和速度。越过首尾只循环取内容，落定再归一化坐标。单张专辑不翻页。
- **抓取与释放**。避开导航、按钮、进度条和输入控件。鼠标横拖 1:1，触控板横向主导（`|Δx| > 1.2|Δy|`）即跟手，累计位移 0.62W 对应一页。保留纵向滚动。接管在途动画时从当前画面开始，以最近页为基准。释放时偏移超过 18%，或超过 4% 且同向速度超过 1 页/秒，翻一页，否则回弹。停住超过 145ms 再松手视为零速度。取消回到基准页。原生以手势结束为准，忽略惯性尾段，单次手势最多翻一页。
- **减少动态效果**。保留手势判定，取消跟手平移、视差和弹簧，确认后直接到位或仅做 ≤80ms 淡入。
- **专辑详情**：同一背景，压得更暗；导航与 `‹ back` 严格按 §3.3 的宽度规则固定，任何高度都不压缩。曲名保持 24 pt、行高 56 pt、options 预留 84 pt；艺人为可点入口，四个操作文案完整（`play album` 为唯一品红填充主操作；`shuffle` / `add to queue` / `add to playlist` 三个次级文字字号只按窗口宽独立取值：宽 ≥1280 为 21 pt，否则 19 pt；操作热高与歌单按钮宽另算，仅宽 ≥1280 且高 ≥800 时为 44 / 110，其余一律 36 / 100。三组映射统一由页头布局计划与 `AlbumDetailActionLayout` 同源给出，测宽、排版、渲染共用同一字号，次级标签按实际渲染的 Regular Barlow Condensed 字号测宽；验证 1000×800 = 19/36/100、1279×799 与 1279×800 = 19/36/100、1280×799 与 1440×700 = 21/36/100、1280×800 与 1440×800 = 21/44/110。四文案完整无裁切、不缩字、不侵入艺人或曲目区。宽矮样例见画板 03 `3.3c` / `3.3d`）非紧凑宽版（宽 ≥ 1000 且高 ≥ 800）保持原样：封面 288 在左，标题单行 132 / 两行 80（中日韩 112 / 68），艺人与统计一行、操作下一行，保留独立碟名行；版本副行为标题下间隔 12、24 / 32。
  - **紧凑判定与垂直预算**：仅专辑在宽 < 1000 **或** 高 < 800 时使用紧凑页头。设 T = 返回底（宽 < 1000 为 120，宽 ≥ 1000 为 148），B = 窗口高 − 72（MiniPlayer）− 280（5 × 56 曲目行）− T。页头总高（含留白）≤ B；页头带固定在 [T, T + B]，封面、右栏底排都对齐到页头带底。封面边长 = `min(144, B)`，右栏与封面间距 24，右栏左缘 `x = 页边距 + 封面 + 24`、宽 `窗口宽 − 2×页边距 − 封面 − 24`。首曲顶 = T + B = 窗口高 − 352，第五首底 = 窗口高 − 72（正好接在播放条上方）。紧凑下不插独立碟名行，跨碟边界用行内 `D碟.号` 编号，保证跨碟前 5 首完整可见。900×600：封面 (32,120) 128×128、右栏 x=184、操作排 y 212–248、首曲 y 248、第五底 528；1000×600：T=148、B=100、封面 100。
  - **紧凑双行（无版本）**：艺人与四操作同排底对齐（操作高 36），不显示年份、曲目数、时长统计。标题框下缘到该排间距 ≥ 12，标题行框总高预算 = `B − 48`（12 间距 + 36 操作排）。从原字号（拉丁 64 / 中日韩 56）按 4 pt 步进降档，按真实字形宽度断成两行、按宽度容纳整行，行高仍为拉丁 0.905 / 中日韩 1.08 四舍五入；900×600（B=128，预算 80）得拉丁 44（行高 40）/ 中日韩 36（行高 39）。极矮窗口继续按 `B − 48` 降档，最小档仍放不下才省略，省略号前不留半个词。
  - **紧凑单行**：先尝试保留统计（标题 + ≥12 间距 + 28 高「艺人 + 统计」行 + 8 间距 + 36 操作排）；放不下先收统计，再把艺人与四操作并排成底排。单行原字号 64（中日韩 56），若行高超过 `B − 48` 也按 4 pt 步进降档适配。
  - **版本副行（独立与内联）**：独立副行在标题下间隔 8、字号 20 / 行高 24（宽版为间隔 12、24 / 32）。紧凑双行带版本的标题字号为拉丁 48 / 中日韩 40（行高均 43）。`B ≥ 168` 必须用独立副行、禁止内联（页头内容高 166 ≤ 168，页头带高可为 168，封面 144 底对齐）。`B < 168` 时仅双行可把「艺人、版本、四操作」放在最后一排，且仅当 48/40 两行 + 12 + 36 ≤ B 并且版本整字段宽度在右栏内放得下才内联。
  - **版本整字段取舍与全称**：版本放不进当前排布时整字段不显示，不截成残句、不留半个词或孤立分隔符（内联版本与艺人之间只用间距、不插 `·` 分隔）。完整标题原文（含全部版本字段原文与原始大小写）始终写入页头标题的 `.help` 与无障碍标签；显示中的独立 / 内联版本也各自带完整版本字段原文（保留原始大小写，非小写展示副本）`.help` 与无障碍标签。页头标题不得用父级 `children: .ignore` 吞掉独立版本副行：独立版本必须是可单独读到的无障碍元素（独立 identifier 与原文 label/help），内联版本同样以自身元素暴露原文 label/help；版本省略时不产生空版本元素，完整原文仍由标题 `.help` 与标签保留。
  - **单行带版本**：先尝试保留独立版本副行（先试带统计堆叠，再试收统计并排），副行放不进 B 则回退为不显示版本副行的单行排布（回到「先收统计再并排」与 `B − 48` 规则），版本全称仍留在悬停与无障碍标签里。

### 3.15 Collection · artist and playlist detail

Use the typography and the cover to carry identity across navigation. This section governs these two details, including their rows, over the generic defaults in §§3.1 and 3.5. See board 05, the local Collection prototype and the error case on 03. Keep the main pivots, visible back link and 72 pt mini player in their current locations.

| Window | 900 × 600 | 1100 × 700 | 1440 × 900 |
|---|---:|---:|---:|
| Gutter | 32 | 40 | 56 |
| Heading / secondary pivot | 76 / 30 | 102 / 32 | 136 / 40 |
| Art square / header height | 140 / 148 | 176 / 192 | 244 / 260 |
| Space before header / after header | 12 / 22 | 12 / 20 | 12 / 12 |
| Complete 56 pt song rows with player | 4 | 4 | 7 |

- Use the existing width breakpoints. Bound header height by the available height as well. With a player and four or more songs, keep at least four rows visible at the minimum window. On a wide, short window step down the header, art, type and controls together before sacrificing songs. Use compact vertical metrics if needed. Keep the width-specific gutters.
- Align the first ink of the heading and the primary content with the back chevron. Use Barlow Condensed ExtraLight, tracking −0.025 em, lowercase display for Latin names. Keep original casing in the library, accessibility labels, help and editing. CJK uses the system light face at 48 / 68 / 96 pt with normal tracking. Reserve 36 pt between text and art. For long names measure actual glyphs, step down toward 48 / 64 / 80 pt (CJK 36 / 48 / 64), then truncate at the tail with the full name on hover and in accessibility. Never stack artwork below the title. Keep descenders clear of the metadata.
- Artist artwork uses the newest available release cover on the right. Playlist art follows §3.6. Use a dark, low-chroma wash of an available cover behind the content with the list scrim from §3.14. Preserve contrast under bright artwork. With no usable cover omit the square and use paper. No synthetic catalogue identifiers. Count available releases and songs with singular forms. For playlists show song count and running time once. Omit unknown duration.
- Keep secondary text in reading case. Song title 22/25 regular, artist byline 16/19, album 18/22, secondary ink #BDB8B1, tabular duration. Keep the 40 pt covers. Show the album once per row on artist detail without repeating the artist. Use whole-row playlist dragging and reserve 84 pt for options (§3.16). Retain keyboard access, selection, missing state and context menus. Use §3.14 action buttons in reading case, 36 pt for compact and regular, 44 pt for wide.
- Artist opens on **songs**. The words **songs** and **albums** are the controls, 26 pt apart, with a 44 pt hit height. Use full ink for current and 55% for inactive. Preserve shuffle across both views. Album tiles open album detail. Returning restores the chosen view and scroll position. Keep the controls reachable when scrolled via native keyboard focus. Expose selected state, full labels, and Left / Right when focused. Keep the main pivots independent.
- Allow horizontal dragging on the artist content and precise two-finger scrolling. Lock the dominant axis, preserve vertical scrolling, and exclude controls, text selection and reordering. A panel travels its width plus 40 pt. Release beyond 26% commits, otherwise return. No wrap. On macOS use gesture phases, ignore momentum tails, and cancel to the starting panel. The browser approximates the end after 110 ms without horizontal input. Settle from the current position with remaining fraction (1 + 14t) exp(−14t), t in seconds, settling at 8/14 s. Start the album grid at the top when switching from songs.
- For parent and child transitions use §3.16. Keep the local pivot separate.
- Empty playlist keeps the name, one sentence, **add songs** and **edit playlist**. Remove placeholder art, duplicate counts and disabled playback. Distinguish it from the empty playlist library on 3.9. Search with zero total matches keeps the field and clear action, hides empty filters and uses one suggestion. Restore filters for positive totals. In populated search, keep counts on filters, omit repeated numbers in show-all actions. Inside a genre omit redundant type and genre labels on album cards. The source-free Settings window leads with **add a folder…**. Explain nested folders in one sentence. Retain source management and scan actions once sources exist, and show validation when it is relevant.
- The standalone Collection study demonstrates layout, scrolling and artist pivots. Playback, editing, search submission and folder access stay native. Verify with short and long names, CJK, unavailable artwork, single releases, mixed covers, actual gesture phases, keyboard navigation, reduced motion and active playback before shipping.


---

### 3.16 Depth, actions and the playback byline · 1.5

[Flow prototype](canvas/Flow-Prototype.html) is the interactive reference. Boards 03–05 specify the windows. The older Home and Collection studies cover local gestures and layout only. The prototype uses fictional data, simulated folders, optional synthetic audio and a still background for the full player. Keep the native wall, media engine and keyboard shortcuts. Preview controls above the window are for design review only.

**Navigation**

- Use depth when entering a detail (album, artist, playlist, genre) or opening Now Playing. Reverse on Back, Escape or Command–[. Close the active menu, sheet or drawer first. Return to the same query, filter, scroll position, pivot and focus target. Preserve playback across the stack. Sibling navigation and the artist pivot stay horizontal. Keep §3.14 for the home panorama.
- Keep traffic lights stationary. Exclude the bottom 72 pt from both moving layers when both pages share the player. When opening Now Playing, transition the whole content area. Render backgrounds behind both text planes. Anchor at 50% width and 46% height with 1000 pt perspective. Suppress interaction on visual copies and expose only one accessible live view.
- Enter in 720 ms and return in 600 ms. Interpolate scale before converting it to depth. For elapsed fraction p, clamp all intervals to [0,1]. Let D(x) = expm1(3.6x) / expm1(3.6) and A(x) = expm1(−4.8x) / expm1(−4.8). Outgoing progress is D(p / 0.44) forward or D(p / 0.43) back. Incoming progress is A((p − 0.285) / 0.715). Forward scales are 1 → 2.65 and 0.46 → 1. Back scales are 1 → 0.46 and 2.65 → 1. For a perspective layer use z = 1000 × (1 − 1/scale). Fade outgoing from 18.5% to 43.3%, incoming from 27.7% to 50.4% using smoothstep. See profile('expo', p, direction) for the slower moving backgrounds.
- Reverse an interrupted entrance from the displayed frame. Clear temporary layers on finish, cancellation and resize. Reduce Motion skips spatial animation and directly switches the byline. Respect focus, reading order and nonanimated navigation.

**Text actions**

- Album shows **play album**, shuffle, add to queue and add to playlist. The artist credit opens the artist. Playlist shows **play playlist**, add songs, add to queue and edit playlist (rename or delete). Empty playlists offer **add songs** and edit playlist. Reserve the pink fill for the primary action. Secondary words use regular Barlow Condensed 21 or 19 pt with a 44 or 36 pt hit height. On Album, secondary font size is width-only (21 pt at width ≥ 1280, otherwise 19 pt) and is decoupled from target height and playlist button width, which are 44 / 110 only when width ≥ 1280 **and** height ≥ 800 and 36 / 100 everywhere else (verified tuples (font/target/playlist): 1000×800, 1279×799 and 1279×800 = 19 / 36 / 100; 1280×799 and 1440×700 = 21 / 36 / 100; 1280×800 and 1440×800 = 21 / 44 / 110). Measurement, layout and rendering share that single secondary font size; all four labels render whole with no clipping, no font shrinking and no overlap with artist or track rows. Keep existing type and size tokens. Show **song options** in Now Playing.
- Each library song reserves 84 pt for **options**. Reveal on hover, selection, keyboard focus or open menu without moving the duration. Row click selects, title click plays, double-click or Return plays. The title play hit box covers only the laid-out visible single-line text bounding rect (including inter-word spaces and truncation ellipsis, height = title line box, 26 pt for the 24 pt Album title), never a full-column fill and never per-glyph hit testing. Single-clicking a short title's right blank space, the track number or other non-control whitespace selects only with zero playback requests. Modified (Command/Shift) click on a title selects only and never plays. Track numbers show a select-and-double-play hint: single-clicking the number selects only and double-clicking it plays once. Title single click, title double-click, row-body double-click and row Return each play exactly once; dragging never plays; options Return opens only the menu. Preserve modified selection. See board 03 `3.3d` for the annotated hit box. Right-click and Shift+F10 open the same menu. Anchor within the window, allow arrows and Return, dismiss with Escape and restore focus. Offer play now, play next, add to queue, add to playlist, go to album and go to artist where applicable. Remove from playlist only within that playlist. Use a numbered column or playing indicator, allow whole-row reorder in playlists and keep a keyboard alternative. Retain the queue’s own drag and remove controls.

**Mini player**

- At all widths use one 20 pt clipped byline under the fixed title. Keep the 48 pt current cover, title, seek and controls still. Default is the artist in 17/20 regular. After 5000 ms of actual playback, roll to NEXT (JetBrains Mono Medium 11/16, tracking 0.085 em), 7 pt gap and the next title (17/20). Restore the artist at 9450 ms. In the final 10 s show the actual next track until handoff. Merge overlapping windows. The production version is text only.
- Move outgoing up 105% and incoming from 105% below, 420 ms cubic-bezier(.2,.72,.22,1), incoming delayed 45 ms, opacity 280 ms ease-out. Reverse the motion to restore. Ellipsize long text at the end and provide full names on hover. Preserve the current track and artist for accessibility. Expose the next title separately without repeated announcements.
- Pause holds the playback clock and displays the artist. Resume uses the existing clock. Reset on track start only. Changing pages, seeking, opening the full player, queue edits or resize must not restart the preview. A seek changes remaining time on commit. Follow the resolved playback order including shuffle, queue edits and repeat. Keep the artist for repeat-one, no next track or the same track. Unknown duration omits the end cue. No separate next slot or thumbnail.

**Review** at 900×600, 1100×700 and 1440×900. Include scrolling, mid-transition reversal, focus return, narrow and CJK titles, a missing file, a paused or exhausted queue and reduced motion. Review the installed macOS build with real input separately from the browser study.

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
| MiniPlayer 进度 | 5pt + 把手 + 时间提示 | 跟手预览 | 2pt ink 外环 + ←/→ 5s | — | ink3 | — |
| NowPlaying Scrubber | 6pt + 把手 + 时间提示 | 拖动中 | 2pt ink 外环 + ←/→ 5s | — | onArt.24 | — |

**焦点规则**：
1. Focus-visible 只在键盘导航时出现（`@FocusState` + `.focusEffectDisabled()` 后自绘环；不在鼠标点击后出现）。
2. 焦点环与选中态**不得同时以同一视觉表示**：选中用 accent 左缘/底色，焦点用 ink 外环，二者可叠加但可区分。
3. 默认画板不展示焦点环；焦点仅出现在 02-Components 的 focus-visible 规格行与 01-Foundations 的焦点章节。

### 4.2 键盘与快捷键

“已实现”= 当前 main 已上线；“待办”= 规范要求但尚未实现。

| 动作 | 快捷键 | 状态 |
|---|---|---|
| 切换 Pivot | ⌘1–⌘5 | 已实现 |
| 全景翻页 | ← / →；触控板横扫；横向滚轮；分页指示器可点 | 已实现 |
| 返回 / 前进 | ⌘[ / ⌘] | 已实现 |
| 详情页返回 | Esc（同 ⌘[） | 待办 |
| 关闭 Sheet / Drawer / NowPlaying | Esc（先关 Drawer，再退出 NowPlaying） | 已实现 |
| 搜索 | ⌘F | 已实现 |
| 新建歌单 | ⌘N | 已实现 |
| 播放/暂停 | Space（非文本输入焦点时） | 已实现 |
| 上一首 / 下一首 | ⌘← / ⌘→ | 已实现 |
| 快退 / 快进 15s | ⇧⌘← / ⇧⌘→ | 已实现 |
| 滑块微调 5s | 进度条聚焦时 ← / → | §3.11、§4 |
| 音量 | ⌘↑ / ⌘↓ | 已实现 |
| NowPlaying | ⌘L | 已实现 |
| 撤销 / 重做 | ⌘Z / ⇧⌘Z（删除歌单、移出歌单） | 已实现；移出 Up Next 的撤销为待办 |
| 列表 | ↑/↓ 移动，Return 播放 | 已实现 |
| Up Next | ⌥⌘U | 待办 |
| 列表批量 | ⌘A 全选，Delete 移除（歌单 / Up Next 内） | 待办 |

### 4.3 无障碍清单

- 对比度：见 §2.1；信息性文字 ≥ 4.5:1（ink2 起），UI 组件/大字 ≥ 3:1（ink3 起）。
- 所有 IconButton 有 `accessibilityLabel` 与 `.help()`。
- 行：`accessibilityElement(children: .combine)`，label = "标题, 艺人, 时长"，traits 含 `.isSelected` / "正在播放"。
- 全景页：每个 pivot 页为 `accessibilityElement(children: .contain)` 并带 heading trait。
- Reduce Motion：取消全景惯性动画、骨架呼吸、EQ 动画（改为静态三竖条）。
- Increase Contrast（待办）：ink2 → `#A39D94`，ink3 → `#8A847B`，描边 ink4 → ink3。
- 动态字号（待办；macOS 无系统级 Dynamic Type）：提供设置中的"文字大小"三档，映射整个字阶 ×0.9 / ×1 / ×1.15。

---

## 5. 实现状态与待办

本规范的迁移已分四批上线（#71 Wave 1 基础 token 与组件 · #72 Wave 2 浏览与输入 · #73 Wave 3 播放器与 NowPlaying · #74 Wave 4 歌单、搜索与设置）。Home 分层切换、Pivot 新位置、长名字规则（§3.3、§3.11、§3.14）随 #80 上线。已上线部分不再单列；以下是规范要求但尚未实现的部分：

- **NowPlaying scrim 调整**（§3.12）：移除全墙 scrim.artDim，并将 scrim.artTop 改为左上角局部遮罩，待工程实现。
- **Playlist Picker sheet**（§3.9）：从专辑 / 曲目把歌曲加入某个歌单的模态选择器，替代当前的 `AddToPlaylistMenu` 上下文菜单。
- **Up Next 增强**：⌥⌘U 开关；头部 `SAVE AS PLAYLIST`；Clear 与移出曲目支持 Undo Toast + ⌘Z；选中行 ⌫ 移除；列表内 ⌘A。
- **Increase Contrast** 映射与设置中的“文字大小”三档（§4.3）。
- **Loading 骨架**（§3.13）：画板 03 · 3.11 已有设计，app 内尚未统一使用。
- **分页数据排序**：Artists / Albums 的排序在已加载页上做，大库下结果不完整（UX_CRITIQUE D8）。
- **Artists 行尾 `OPEN →`**：整行已可点，冗余，应删除（UX_CRITIQUE D9）。

新增需求先改 `tokens.json` 与画板，再开实现 PR；设计走查结论记录在对应 PR。

---

## 6. 画布索引（`design/canvas/`）

| 文件 | 尺寸 | 内容 |
|---|---|---|
| `01-Foundations.dc.html` | 2200 × 5240 | 颜色、对比度表、onArt、字阶样张、CJK、间距、断点、标题栏/拖拽区、描边/层级、动效曲线、焦点 |
| `02-Components.dc.html` | 2200 × 6780 | 按钮矩阵 + new-playlist 决策、IconButton/Play Disc、Pivot/Chip/Back、5 种 Track Row 与状态矩阵（焦点单独一行）、MediaCard、GenreTile、UnderlineInput、4 个 Sheet（Name、Delete、Track Picker、Playlist Picker 目标）、Toast、空/未找到/错误/加载 |
| `03-Home-Browse.dc.html` | 3696 × 12120 | 透明标题栏说明、Home（默认、切换中、短名、长名、三张 900×600、文字规格）、Albums、Album 详情（含长名）、Playlists、Artists（索引条）、Search 结果、Album 900×600、Search 空（流派）、Playlists 空、Not Found、Loading、本地错误 Toast、Genre 结果（wide + 900×600） |
| `04-Player-NowPlaying.dc.html` | 3696 × 3632 | MiniPlayer 状态与解剖、Up Next 规则、NowPlaying wide+rail（scrubber hover）、rail 关闭、compact、compact drawer |
| `05-Collection.dc.html` | 3696 × 7300 | Artist songs and albums, playlist and first song, no matches, empty settings, CJK |
| `Flow-Prototype.html` | Interactive | Full flow, depth, text actions and playback byline. See §3.16. |
| `Collection-Prototype.html` | Interactive | 900 / 1100 / 1440 pt, scrolling and artist pivots. See §3.15. |
| `Home-Prototype.html` | 可交互 | Home 的切换、长名字、900×600；双指横滑 / 拖动 / ← →，底栏可定位，按键 1 / 2 / 3。模板在 `tools/home_prototype.tpl.html` |
| `canvas.json` | — | 画板坐标、页面、启动视图 |
| `ds/resonant/tokens.css` · `components.css` | — | 画布共享样式（tokens.css 由生成器从 `design/system/tokens.css` 生成，网络字体换成本地 `fonts.css`） |
| `ds/resonant/fonts.css` · `fonts/` | — | 本地字体：Barlow Condensed 200–600、JetBrains Mono 可变字重（与 app 打包的字体文件相同） |
| `_runtime/*.js` | — | OpenDesign DC 运行时（复制自参考项目，未修改） |

03、04 的完整界面都放在 macOS 桌面里展示（菜单栏、壁纸、Dock、窗口投影），窗口按 1:1 绘制：1440×900 放在 1728×1117 桌面上，900×600 放在 1124×812 桌面上。桌面部分（`.desk`）只用于展示，不属于应用 UI；壁纸和 Dock 图标都是占位图形。

示例数据（专辑、艺人、曲目）全部为虚构。
