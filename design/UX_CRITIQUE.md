# Reborn Zune · macOS UX 评审（Resonant）

> 范围：仅 macOS app（`Apps/macOS` + `Sources/RebornZuneCore/Views/Resonant`），对照分支 `main@c52b245`。
> 视口：默认 1440×900、最小 900×600。
> 分级：**P0** = 阻断核心任务、可用性/可达性缺陷或误导用户，须优先修复；**P1** = 明显降低效率或一致性，下一轮修复；**P2** = 打磨项。
> 每条给出"现象 → 原因（源码位置）→ 建议（对应 `DESIGN_SYSTEM.md` 章节 / 画布画板）"。下文的现象与源码行号记录的是评审时（`c52b245`）的状态。

## 处理状态（对照 main@cfadbf3）

| 状态 | 条目 |
|---|---|
| 已解决 · Wave 1（#71） | A5、A8、B2、B3、B4、B5、B6、B7、C5 |
| 已解决 · Wave 2（#72） | A1、A2、A3、A6（⌘] / ⌘N / ⌘Z / Esc）、A7、B1、D1 |
| 已解决 · Wave 3（#73） | A4、C1、C2、C3、C4 |
| 已解决 · Wave 4（#74） | B8、D2、D3、D4、D5、D6、D7 |
| 未解决 | A6 剩余（⌥⌘U、列表 ⌘A / Delete）· D8 分页数据的客户端排序 · D9 Artists 行尾冗余 `OPEN →` |

未解决项同时列在 `DESIGN_SYSTEM.md` §5。

---

## 总结：最关键的 8 条

1. **P0 · 详情页头部不滚动，900×600 下列表只剩约 3 行**：巨字标题 + 封面固定在 ScrollView 之外。
2. **P0 · 150–180pt 固定巨字**在 1440×900 与 900×600 下都在挤压可操作内容，缩放是连续乘法而非断点。
3. **P0 · NowPlaying 168pt 返回圆环与红绿灯区域冲突**，且是唯一一处圆环形返回控件。
4. **P0 · Home 全景只能拖拽**：滚轮、触控板横扫、方向键都无效——mac 用户最常用的输入全部失灵。
5. **P0 · 行的单击语义不一致**：Album/Playlist/Artist 行单击即播放，Search 行单击选中、双击播放。
6. **P0 · 几乎没有 focus-visible**：除搜索结果外，键盘无法到达行、卡片、按钮。
7. **P0 · 路由未找到时静默回退到第一张专辑/艺人**，用户看到的是错误内容而不是"未找到"。
8. **P1 · 歌单管理缺少撤销与真正的模态**：自绘 overlay 不阻断菜单命令，Delete 无默认按钮，Toast 2s 无撤销，错误被 `catch {}` 吞掉。

---

## A. Mac 鼠标 / 键盘

### P0-A1 · 全景仅支持拖拽
- **现象**：Home 横向全景只能按住拖动；两指横扫、Shift+滚轮、←/→ 都不翻页。分页指示器 2pt 高，点击区约 8×2pt。
- **原因**：`HomeScreen.swift:293` 只挂 `DragGesture(minimumDistance: 8)`；指示器 `HomeScreen.swift:324-326`。
- **建议**：增加 `onScrollWheel`（NSEvent 横向 delta）与 pivot 栏焦点下的 ←/→；指示器点击区 ≥ 28pt。见 §3.3、§4.2；画板 03 · 3.1。

### P0-A2 · 焦点可见性几乎为零
- **现象**：Tab 无法到达曲目行、卡片、Pivot、Chip；除 `MacSearchScreen` 与 Sheet 外无 `.focusable()`。纯键盘用户无法浏览库。
- **原因**：`.focusable()` 仅出现在 `MacSearchScreen.swift:240/273`、`MacPlaylistSheets.swift:103`。
- **建议**：所有可交互组件实现 focus-visible（2pt ink 外环，偏移 2pt），并与"选中"视觉区分。见 §4.1；画板 01 焦点章节、02 focus-visible 规格行。

### P0-A3 · 行的点击语义不一致
- **现象**：在专辑、歌单、艺人页单击曲目立即播放（会打断当前播放）；在搜索页单击仅选中、双击才播放。用户在搜索中学到的操作，到详情页会误触发播放。
- **原因**：`AlbumScreen.swift:266`、`PlaylistScreen.swift:361`、`MacArtistScreen.swift:189` 均为 `.onTapGesture(perform: onPlay)`；`SearchSongRow`（`MacSearchScreen.swift:503`）使用 `count: 2`。
- **建议**：统一为"单击选中 / 双击或 Return 播放"，符合 Music.app/Finder 惯例。见 §3.5；画板 02 · Track rows。

### P0-A4 · NowPlaying 返回控件与红绿灯冲突
- **现象**：168pt 圆环返回按钮落在左上角，与悬浮红绿灯重叠/紧贴，容易误点关闭窗口；视觉上也是唯一的大圆形控件，违反零圆角语言。
- **原因**：`NowPlayingScreen.swift:264` `.frame(width: 168 * s, height: 168 * s)`。
- **建议**：36pt 方形 IconButton，位于 x=96（红绿灯安全区之外），附 `NOW PLAYING` + `ESC` 提示；NowPlaying 响应 Esc。见 §3.12、§2.3 `trafficClearX`；画板 04 · 4.7–4.10。

### P1-A5 · 不可见的拖拽区
- **现象**：`.hiddenTitleBar` 后，顶部哪里可以拖动窗口不明确；巨字标题与 pivot 占据顶部，用户在标题上拖动时可能触发全景拖拽而不是移动窗口。
- **建议**：顶部 28pt 全宽为窗口拖拽区（`.windowBackgroundDragBehavior` / `WindowDragGesture`），其中不放可点元素。见 §2.3；画板 01 标题栏/拖拽区图。

### P1-A6 · 缺失的快捷键
- **现象**：已有 ⌘1–5、⌘F、⌘L、⌘[、Space、⌘←/→、⇧⌘←/→、⌘↑/↓（`Apps/macOS/MacSystemCommands.swift`），但没有 ⌘]（前进）、⌘N（新建歌单）、⌘Z（撤销）、NowPlaying 的 Esc、Up Next 开关。
- **建议**：见 §4.2 快捷键表（标注了已实现 / 待办）。

### P1-A7 · 只在 hover 时出现的 ⋯ 菜单与播放圆盘
- **现象**：行尾 ⋯ 仅 hover 时出现，键盘与 VoiceOver 无法发现；卡片 hover 出现的播放圆盘是装饰，点击它和点击卡片效果相同（进入详情）。
- **建议**：⋯ 在 hover / 选中 / 焦点时都显示，并提供右键菜单；播放圆盘必须直接播放。见 §3.5、§3.6。

### P2-A8 · hover 位移抖动
- **现象**：多处行在 hover 时左内边距 +12 或 x 偏移，列表扫过时整列左右抖动，并改变点击目标位置。
- **原因**：`AlbumScreen.swift:263`、`MacArtistsScreen.swift:122`、`ArtistsScreen.swift:140/206/211`。
- **建议**：hover 只改背景色（surfaceHover），不改几何。见 §3.5。

---

## B. 信息密度与排版

### P0-B1 · 详情页头部不随列表滚动
- **现象**：Album / Playlist 详情把封面 + 巨字标题 + 按钮固定在 `ScrollView` 之外；900×600 下可见曲目仅约 3 行，1440×900 下约 7 行。
- **原因**：`AlbumScreen.swift:29-50`（`headerInfo` 在 `ScrollView` 之前），`PlaylistScreen.swift:182` 同构。
- **建议**：头部进入滚动内容，滚动后折叠为 56pt 紧凑头（标题 title-1 + Play）。画板 03 · 3.7（900×600 可见 7 行）。

### P0-B2 · 150–180pt 巨字
- **现象**：Home 页名 150pt（`HomeScreen.swift:466` `150 * scale`），详情页最高 168–180pt；标题本身可以出血，但它在纵向上占去 25–30% 的窗口高度，且长标题/CJK 被截断成只剩几个字。
- **建议**：用断点选择字阶（wide 128 / regular 96 / compact 72，矮窗再降一级），见 §2.2；画板 01 字阶样张、03 全部画板。

### P1-B3 · 字号碎片化
- **现象**：约 28 个不同字号（9、10、11、12、13、15、17、18、19、20、21、23、24、26、28、32 …），字距用绝对 pt（1.6、2.2 …），在不同字号下视觉字距不一致。
- **建议**：收敛到 14 级字阶，字距一律 em。见 §2.2 字阶表。

### P1-B4 · 长标题与 CJK
- **现象**：`textCase(.uppercase)` 作用于 CJK 无意义；Barlow 200 回退到 PingFang 时过细；超长曲名在巨字下截断后无 tooltip。
- **建议**：CJK 不做大小写变换、字距归零、字重下限 300；截断 + `.help()` 完整标题。见 §2.2 CJK 规则；画板 01 CJK 区、03 长标题示例。

### P2-B5 · 9pt 标签
- **现象**：大量 `resonantTag(size: 9)` 与 9pt mono，在非 Retina 外接屏上难以辨认。
- **建议**：最小 label-s 10pt。

### P2-B6 · 三套字体混用
- **现象**：同一行中同时出现 Barlow、SF Mono（系统 `monospaced`）、JetBrains Mono，时长列与标签字形不一致。
- **建议**：所有数字与标签统一 JetBrains Mono（`numeric` 启用 `tnum`）。

### P2-B7 · 窗口底色与 paper 不一致
- **现象**：窗口背景 `Color(white: 0.10)`（#1A1A1A，`TileWallView.swift:100`、`CanvasTileWallView.swift:147`）与 paper #0E0D0A 不同，窗口缩放/转场时边缘露出灰带。
- **建议**：统一 paper。见 §2.1。

### P2-B8 · Search 卡片网格固定 5 列
- **原因**：`MacSearchScreen.swift:32` `count: 5`。
- **建议**：`GridItem(.adaptive(minimum: 180, maximum: 240))`。画板 03 · 3.6。

---

## C. 播放

### P1-C1 · Scrubber 只有 2pt，没有 hover 态
- **现象**：NowPlaying 进度条与音量条高 2pt（`NowPlayingScreen.swift:384/388/483/486`），没有把手、没有 hover 放大、没有悬停时间提示；鼠标精确定位困难。
- **建议**：轨道 4pt，hover 6pt + 12pt 圆形把手 + 时间提示，点击区 24pt；焦点时 ←/→ 5s。见 §3.12；画板 04 · 4.7（scrubber hover）。

### P1-C2 · 1000px rail / drawer 切换过早，且两种形态视觉语言不同
- **现象**：宽度 ≥1000 即常驻 Up Next rail（`NowPlayingScreen.swift:158/174/209/230`），在 1000–1110 区间 rail 与曲目 meta 重叠；rail 与 drawer 的头部、行、动作各自实现。
- **建议**：阈值提到 1200；rail 与 drawer 共用头部与 `ResonantTrackRow(.upNext)`，只换容器。见 §2.3、§3.12；画板 04 · 4.6 规则、4.7–4.10。

### P1-C3 · MiniPlayer 曲名/下一首自动轮播
- **现象**：MiniPlayer 的 meta 区在当前曲目与"下一首"之间定时轮播（`MiniPlayer.swift:12/65/92`），用户扫视时经常看到的不是当前曲目；reduce motion 下仍然轮播。
- **建议**：取消轮播，"NEXT · …" 固定在右侧，窄时隐藏。见 §3.11；画板 04 · 4.1–4.5。

### P0-C4 · 假的"喜欢"按钮
- **现象**：NowPlaying 的心形只切换本地 `@State liked`（`NowPlayingScreen.swift:14/278/280`），不持久、换曲后不变、其他地方看不到——误导用户以为已收藏。
- **建议**：接入真实数据，或在有数据模型之前移除。

### P1-C5 · NowPlaying 颜色硬编码
- **现象**：`NowPlayingScreen.swift` 内约 24 处 `opacity(0.x)`，相同语义使用不同透明度；`PlayerChrome.swift:154` 还有第二个品红 #ED2E8C。
- **建议**：onArt 七级梯度 + scrim 四种；删除 #ED2E8C。见 §2.1。

---

## D. 歌单与资料库管理

### P0-D1 · 未找到时回退到无关内容
- **现象**：深链或已删除的专辑/艺人路由会显示库中第一张专辑/第一个艺人，用户无法察觉内容是错的。
- **原因**：`ResonantApp.swift:385-387`（`?? library.albums.first`）、`ResonantApp.swift:128/446`。
- **建议**：Not Found 视图 + `BACK ⌘[`。见 §3.13；画板 03 · 3.10。

### P1-D2 · 自绘 overlay 不是模态
- **现象**：新建/重命名/删除/添加到歌单使用自绘 overlay（`MacPlaylistSheets.swift`），⌘1–5、Space 等菜单命令仍作用于背后视图；Delete 对话框没有默认按钮，Return 无效；Picker 使用系统圆角 TextField，风格断裂。
- **建议**：`.sheet` 挂窗口；Create/Delete 声明 `.defaultAction`；Picker 使用 UnderlineInput 与零圆角复选框。见 §3.9；画板 02 · modal sheets。

### P1-D3 · 无撤销，Toast 过短，错误被吞掉
- **现象**：删除歌单、移出曲目不可撤销；Toast 固定 2s（`ResonantApp.swift:255`）且不带动作；歌单写入失败被 `catch {}` 吞掉（`ResonantApp.swift:293/306/319`），用户以为成功。
- **建议**：Toast 4s / 含撤销 8s / 错误常驻，hover 暂停；⌘Z 撤销；歌单写入错误显示常驻错误 Toast + DISMISS。见 §3.10；画板 02 toasts、03 · 3.12。

### P1-D4 · Playlists 没有空状态，歌单封面用无关专辑补位
- **现象**：没有歌单时页面只剩标题与按钮；空歌单/曲目不足 4 首的歌单用库中任意专辑补满 mosaic（`PlaylistsScreen.swift:109` 注释 "arbitrary albums if the playlist is empty"），让用户误以为歌单里有这些专辑。空歌单详情的说明文案在页面中重复出现两次。
- **建议**：Playlists 空状态（标题 + 一句说明 + `+ NEW PLAYLIST ⌘N`）；mosaic 按实际封面数 1/2/3/4 布局，0 首显示 `mosaic-empty`。见 §3.6、§3.13；画板 03 · 3.4、3.9。

### P1-D5 · Settings 与主界面视觉割裂
- **现象**：`LibrarySourcesSettingsView.swift` 是系统 Form 外观（圆角、系统字体、蓝色强调），与 Resonant 完全不同；从主界面进入设置像换了一个 app。
- **建议**：保留系统 Settings 窗口结构，但套用 Resonant 字阶、paper 底、品红强调与零圆角按钮。

### P1-D6 · 文案问题
- "Add some and relaunch, or scan again."（`ResonantApp.swift:642`）——不应要求重启。
- "Drag-and-drop is coming later."（`ResonantApp.swift:711`）——不要在 UI 中承诺未实现的功能。
- "TOP TRACKS"（`ArtistScreen.swift:149`）——数据并非按播放次数排序，应为 "TRACKS"。
- eyebrow 中计数单位混用（曲目数 vs 专辑数）。
- **建议**：见 §3.13 状态文案结构。

### P1-D7 · 流派卡片只填充搜索词
- **现象**：点击流派只把文字写入搜索框，结果是模糊文本匹配而不是该流派的专辑/曲目。
- **建议**：路由到流派结果页。见 §3.7；画板 03 · 3.13、3.14。

### P1-D8 · 对分页数据做客户端排序
- **现象**：列表筛选/排序在已加载的页面上做，大库下排序结果不完整，滚动加载后顺序跳变。
- **建议**：排序下推到数据层，或在加载完毕前禁用排序 Chip（显示骨架）。

### P2-D9 · 其他
- `MacArtistsScreen.swift:117` 行尾冗余 "OPEN →"（整行已可点）。
- 分隔线粗细/颜色不统一（ink4、white 0.08、0.1 混用）→ `stroke.hairline`。

---

## E. 已在画布中给出的解决方案对照

| 问题 | 画板 |
|---|---|
| 字阶、对比度、ink3 提亮、拖拽区、焦点规则 | `01-Foundations` |
| 按钮五态、行统一、Sheet、Toast、空/错/加载/未找到 | `02-Components` |
| 详情页可滚动头部、900×600 密度、Playlists 空状态、Not Found、Loading、错误 Toast、流派结果 | `03-Home-Browse` |
| MiniPlayer 无轮播、Scrubber hover、rail ≥1200 / drawer、返回控件避让红绿灯 | `04-Player-NowPlaying` |
