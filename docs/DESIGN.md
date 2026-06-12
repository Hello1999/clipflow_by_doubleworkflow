# ClipFlow 设计系统

> 参考实现：`/Users/yanwenjie/private_projects/sonnet/clipflow/`
> 所有 Flutter Plan 必须遵循此文档。

---

## 1. 颜色系统（Design Tokens）

### 调色板（`CfColors`）

#### 主题无关的语义色
| 名称 | 值 | 用途 |
|---|---|---|
| `green / greenDk` | `#16A34A / #34D399` | 在线状态、成功 |
| `indigo / indigoDark` | `#6366F1 / #818CF8` | Relay 徽章、代码类 clip |
| `indigoWash / indigoWashDark` | `#EEF0FE / #286366F1` | Relay 徽章背景 |
| `violet / violetDkDk` | `#7C3AED / #A78BFA` | 图片类 clip |
| `amber / amberDkDk` | `#CA8A04 / #FBBF24` | 文件类 clip |

#### 背景层级（浅色 / 深色）
| Token | 浅色 | 深色 | 用途 |
|---|---|---|---|
| `stage` | `#E7E4DE` | `#0C0B0A` | 最外层底板（桌面悬浮窗背景） |
| `bg` | `#FAF9F6` | `#161512` | 页面背景 |
| `surface` | `#FFFFFF` | `#1E1C18` | 卡片/侧边栏 |
| `surface2` | `#F4F2EC` | `#262320` | 图标容器、次级背景 |
| `hover` | `#F0EEE7` | `#2A2723` | hover 状态 |
| `border` | `#EAE7DF` | `#2C2925` | 主边框 |
| `border2` | `#DAD0D0` | `#3A352F` | 次级边框（ghost 按钮） |
| `hairline` | `#F0EDE6` | `#242118` | 行内分隔线 |

#### 文字层级
| Token | 浅色 | 深色 | 用途 |
|---|---|---|---|
| `text` | `#1C1A17` | `#F6F3ED` | 主文字 |
| `text2` | `#6C6860` | `#A8A399` | 次级文字 |
| `text3` | `#A29D93` | `#6E6960` | 辅助/占位文字 |

### Accent 系统

Accent 颜色由用户选择，6 个预设：

| 名称 | 颜色值 |
|---|---|
| orange（默认） | `#F97316` |
| blue | `#3B82F6` |
| violet | `#7C3AED` |
| green | `#16A34A` |
| rose | `#E11D48` |
| teal | `#0D9488` |

`CfThemeData` 从 accent 颜色派生：
- `accentPress`：HSL 亮度 -8%
- `accentSoft`：HSL 亮度 +10%
- `accentWash`：浅色 `accent.withOpacity(0.13)` blend white；深色 `accent.withOpacity(0.17)`
- `accentText`：浅色 lerp(accent, black, 0.2)；深色 lerp(accent, white, 0.4)
- `onAccent`：`Colors.white`

---

## 2. 排版

| 函数 | 字体 | 用途 |
|---|---|---|
| `cfUI({size, weight, color, ...})` | **Hanken Grotesk** | 所有 UI 文字 |
| `cfMono({size, weight, color, ...})` | **JetBrains Mono** | 代码、链接、数字、徽章 |

> ⚠️ 字体必须**离线打包**（bundle 到 `assets/fonts/`），禁止使用 `google_fonts` 的运行时联网下载（中国网络无法访问 gstatic）。`google_fonts` 包可保留但须配置 `GoogleFonts.config.allowRuntimeFetching = false`，或直接用 `TextStyle` + `fontFamily` 指向 asset。

### 常用字号
| 场景 | 大小 | Weight |
|---|---|---|
| 主标题（Hero） | 46px（桌面）/ 34px（移动） | w700 |
| 卡片标题 | 15px | w700 |
| 正文 | 13.5–15.5px | w500–w600 |
| 小标签 | 11–12.5px | w500–w600 |
| 单色数字（统计） | 23–30px | w500 |
| 徽章文字 | 10–11px | w700 |

---

## 3. 圆角

```dart
const double rCard = 16;   // 卡片
const double rBtn  = 11;   // 按钮
const double rChip = 8;    // 图标容器
const double rPill = 999;  // 胶囊（tab bar, 徽章）
```

---

## 4. 主题传递

```dart
// 在 MaterialApp builder 包裹
CfInheritedTheme(data: cf, child: child)

// 任意 Widget 内获取
final t = context.cfTheme;
```

`AppState extends ChangeNotifier` 管理 `isDark` + `accentName`，产生 `CfThemeData`。

---

## 5. 卡片装饰

```dart
BoxDecoration cardDecoration(CfThemeData t)
// → color: t.surface, border: t.border, radius: rCard, 浅色/深色阴影
```

---

## 6. 核心组件

### OnlineDot
```dart
OnlineDot(online: bool, size: double = 7)
```
在线时绿色脉冲动画（2s repeat），离线时灰色静态圆点。

### NetBadge
```dart
NetBadge(net: NetType) // NetType.lan | NetType.relay
```
LAN → accent wash 背景 + accentText；Relay → indigo wash 背景 + indigo。

### 按钮
```dart
AccentButton(icon, label, onTap)   // 填充 accent 色
GhostButton(icon, label, onTap, compact: false)  // border2 边框
SquareIconButton(icon, onTap)      // 44×44 surface2 背景
```

### PanelHeader
```dart
PanelHeader(title: '最近', titleEn: 'Recent', count: '24', linkLabel: 'Feed', onLink: () {})
```
左侧中文标题 + EN 大写 mono 副标题 + 计数 pill；右侧可选链接箭头。

### FlowRailCard
```dart
FlowRailCard(compact: false)
```
带动画的"本机 ←→ 其他设备"流动线条卡片（2600ms 循环）。

### StatsGrid
```dart
StatsGrid(compact: false)
```
三列统计 tile：图标、标签、单色大数字、详情文字。

### RecentPanel / DevicesPanel / TransferPanel
完整的内容面板，包含 `PanelHeader` + 行列表。

---

## 7. 布局模式

### 自适应断点
```dart
final isDesktop = MediaQuery.of(context).size.width >= 900;
```

### 桌面布局（≥900px）
```
┌────────────────────────────────────────────────┐
│ 84px Rail │ 1px border │     Main Content       │
│  (surface)│            │     (bg)               │
│   Logo    │            │  Scrollable            │
│   Nav     │            │  maxWidth: 1000        │
│   Status  │            │  padding: 44/34/44/46  │
│   Avatar  │            │                        │
└────────────────────────────────────────────────┘
```

Rail 导航项：概览 / Feed / 设备 / 传输 / 设置  
选中项：左侧 3px accent 条 + hover 背景 + accentText 颜色

### 手机布局（<900px）
```
┌──────────────────────────────┐
│  Scrollable Content          │
│  padding: 18/6/18/100        │
│                              │
│  Hero → Actions → FlowRail   │
│  → Stats → Sections          │
│                              │
├──────────────────────────────┤
│  84px Bottom Tab Bar         │
│  (surface 0.86 opacity)      │
└──────────────────────────────┘
```

### Hero 区域
桌面：46px 标题「All in sync」+ 绿点 + 状态行 + 右侧三按钮  
手机：34px 标题 + 绿点 + 全宽两按钮 + 方形图标按钮

### Bento Grid（桌面）
```
[ RecentPanel  (flex: 142) ] [ DevicesPanel (flex: 100) ]
                             [ TransferPanel             ]
gap: 13
```

---

## 8. 数据模型（UI 层）

```dart
enum ClipKind { link, text, code, image, file }
enum DeviceType { laptop, phone, desktop, tablet }
enum NetType { lan, relay }

class ClipItem { kind, main, source, sourceDevice, time, net, pinned }
class DeviceInfo { name, type, subtitle, online, isSelf }
class TransferItem { name, size, dest, progress, speed, remaining, net }
```

---

## 9. 动效规范

| 场景 | 时长 | 曲线 |
|---|---|---|
| 主题切换 | 200ms | — |
| 按钮 hover | AnimatedContainer 200ms | — |
| FlowLine 脉冲 | 2600ms repeat | 线性 |
| OnlineDot 脉冲 | 2000ms repeat | easeOut |
| TransferPanel 进度条入场 | 1100ms | easeOutCubic |
| ClipRow 点击闪光 | 700ms | ColorTween |

---

## 10. 浮动工具栏（桌面开发模式）

桌面布局顶部居中 floating toolbar：ClipFlow logo + 当前页面名称 + 浅/深色切换 + accent 色点选择器。  
使用 pill 形容器（surface, border, 28px 阴影）。
