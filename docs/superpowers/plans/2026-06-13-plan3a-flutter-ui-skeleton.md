# ClipFlow — Plan 3a: Flutter App 骨架 + 设计系统 + 静态 UI

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 `/Users/yanwenjie/private_projects/clipflow/app/` 创建 Flutter 应用，完整实现 DESIGN.md 规定的设计系统（离线字体、主题、所有 UI 组件），用静态 mock 数据渲染出可交互的概览页面（桌面 + 手机双布局），所有 widget 测试绿色。

**Architecture:** 单一 `app/` Flutter 项目，`lib/core/` 放主题/状态/模型，`lib/ui/` 放 widgets + screens。参考实现在 `/Users/yanwenjie/private_projects/sonnet/clipflow/`（已有完整可用代码），Plan 3a 将其迁移到新项目并：①改用离线字体（禁 google_fonts 运行时下载），②加 widget 测试，③补 window_manager 桌面初始化。

**Tech Stack:** Flutter 3.41.6、Dart 3.11.4、window_manager ^0.4.3、tray_manager ^0.2.3、离线字体（Hanken Grotesk 400/500/600/700、JetBrains Mono 400/500/600）

> ⚠️ **环境说明：** 所有 `flutter` 命令在 `app/` 目录下执行（`cd /Users/yanwenjie/private_projects/clipflow/app && flutter ...`）。参考代码在 `/Users/yanwenjie/private_projects/sonnet/clipflow/lib/`，直接复用其逻辑，勿重新发明。

---

## 文件结构

```
app/
├── pubspec.yaml
├── analysis_options.yaml
├── assets/fonts/
│   ├── HankenGrotesk-Regular.ttf
│   ├── HankenGrotesk-Medium.ttf
│   ├── HankenGrotesk-SemiBold.ttf
│   ├── HankenGrotesk-Bold.ttf
│   ├── JetBrainsMono-Regular.ttf
│   ├── JetBrainsMono-Medium.ttf
│   └── JetBrainsMono-SemiBold.ttf
├── macos/Runner/
│   ├── DebugProfile.entitlements
│   └── Release.entitlements
├── test/
│   ├── theme_test.dart
│   └── widgets_test.dart
└── lib/
    ├── main.dart
    ├── core/
    │   ├── theme/
    │   │   ├── cf_theme.dart
    │   │   └── app_state.dart
    │   └── models/
    │       └── ui_models.dart
    └── ui/
        ├── widgets/
        │   └── cf_widgets.dart
        └── screens/
            └── home_screen.dart
```

---

### Task 1: Flutter 项目 + pubspec.yaml

**Files:**
- Create: `app/` (via flutter create)
- Modify: `app/pubspec.yaml`
- Modify: `app/analysis_options.yaml`

- [ ] **Step 1: 在项目根目录创建 Flutter 应用**

```bash
cd /Users/yanwenjie/private_projects/clipflow
flutter create --org app.clipflow --platforms macos,ios,android app
```

Expected output ends with: `All done!`

- [ ] **Step 2: 替换 `app/pubspec.yaml`**

```yaml
name: clipflow
description: Cross-device clipboard sync and file transfer
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: ^3.11.4

dependencies:
  flutter:
    sdk: flutter
  window_manager: ^0.4.3
  tray_manager: ^0.2.3

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^6.0.0

flutter:
  uses-material-design: true

  assets:
    - assets/fonts/

  fonts:
    - family: HankenGrotesk
      fonts:
        - asset: assets/fonts/HankenGrotesk-Regular.ttf
          weight: 400
        - asset: assets/fonts/HankenGrotesk-Medium.ttf
          weight: 500
        - asset: assets/fonts/HankenGrotesk-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/HankenGrotesk-Bold.ttf
          weight: 700
    - family: JetBrainsMono
      fonts:
        - asset: assets/fonts/JetBrainsMono-Regular.ttf
          weight: 400
        - asset: assets/fonts/JetBrainsMono-Medium.ttf
          weight: 500
        - asset: assets/fonts/JetBrainsMono-SemiBold.ttf
          weight: 600
```

- [ ] **Step 3: 替换 `app/analysis_options.yaml`**

```yaml
include: package:flutter_lints/flutter.yaml

linter:
  rules:
    prefer_const_constructors: false
    prefer_const_literals_to_create_immutables: false
```

- [ ] **Step 4: 安装依赖**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter pub get
```

Expected: `Got dependencies!`

- [ ] **Step 5: 创建 assets/fonts 目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/assets/fonts
```

- [ ] **Step 6: Commit**

```bash
cd /Users/yanwenjie/private_projects/clipflow
git add app/
git commit -m "feat(app): create flutter project skeleton with pubspec"
```

---

### Task 2: 字体下载 + macOS 网络权限

**Files:**
- Create: `app/assets/fonts/*.ttf` (7 files)
- Modify: `app/macos/Runner/DebugProfile.entitlements`
- Modify: `app/macos/Runner/Release.entitlements`

- [ ] **Step 1: 从 Google Fonts CDN 下载字体（TTF 格式，稳定 URL）**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app/assets/fonts

curl -Lo HankenGrotesk-Regular.ttf \
  "https://fonts.gstatic.com/s/hankengrotesk/v12/ieVq2YZDLWuGJpnzaiwFXS9tYvBRzyFLlZg_f_Ncs2Zq5vBJ.ttf"
curl -Lo HankenGrotesk-Medium.ttf \
  "https://fonts.gstatic.com/s/hankengrotesk/v12/ieVq2YZDLWuGJpnzaiwFXS9tYvBRzyFLlZg_f_NcgWZq5vBJ.ttf"
curl -Lo HankenGrotesk-SemiBold.ttf \
  "https://fonts.gstatic.com/s/hankengrotesk/v12/ieVq2YZDLWuGJpnzaiwFXS9tYvBRzyFLlZg_f_NcbWFq5vBJ.ttf"
curl -Lo HankenGrotesk-Bold.ttf \
  "https://fonts.gstatic.com/s/hankengrotesk/v12/ieVq2YZDLWuGJpnzaiwFXS9tYvBRzyFLlZg_f_NcVGFq5vBJ.ttf"
curl -Lo JetBrainsMono-Regular.ttf \
  "https://fonts.gstatic.com/s/jetbrainsmono/v24/tDbY2o-flEEny0FZhsfKu5WU4zr3E_BX0PnT8RD8yKxTOlOQ.ttf"
curl -Lo JetBrainsMono-Medium.ttf \
  "https://fonts.gstatic.com/s/jetbrainsmono/v24/tDbY2o-flEEny0FZhsfKu5WU4zr3E_BX0PnT8RD8-qxTOlOQ.ttf"
curl -Lo JetBrainsMono-SemiBold.ttf \
  "https://fonts.gstatic.com/s/jetbrainsmono/v24/tDbY2o-flEEny0FZhsfKu5WU4zr3E_BX0PnT8RD8FqtTOlOQ.ttf"

ls -lh *.ttf
```

Expected: 7 个 .ttf 文件，每个 50–300 KB。

- [ ] **Step 2: 替换 `app/macos/Runner/DebugProfile.entitlements`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.cs.allow-jit</key>
    <true/>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.network.server</key>
    <true/>
</dict>
</plist>
```

- [ ] **Step 3: 替换 `app/macos/Runner/Release.entitlements`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.network.server</key>
    <true/>
</dict>
</plist>
```

- [ ] **Step 4: Commit**

```bash
cd /Users/yanwenjie/private_projects/clipflow
git add app/assets/ app/macos/Runner/*.entitlements
git commit -m "feat(app): bundle offline fonts and add macos network entitlements"
```

---

### Task 3: 核心主题 `cf_theme.dart`（TDD）

**Files:**
- Create: `app/test/theme_test.dart`
- Create: `app/lib/core/theme/cf_theme.dart`

- [ ] **Step 1: 创建目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/lib/core/theme
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/test
```

- [ ] **Step 2: 创建 `app/test/theme_test.dart`**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/theme/cf_theme.dart';

void main() {
  group('CfThemeData', () {
    test('light theme has white surface', () {
      final t = CfThemeData.light(CfColors.orange);
      expect(t.isDark, false);
      expect(t.surface, const Color(0xFFFFFFFF));
    });

    test('dark theme has dark surface', () {
      final t = CfThemeData.dark(CfColors.orange);
      expect(t.isDark, true);
      expect(t.surface, const Color(0xFF1E1C18));
    });

    test('accentWash in light mode is semi-transparent', () {
      final t = CfThemeData.light(CfColors.orange);
      expect(t.accentWash.alpha, greaterThan(0));
      expect(t.accentWash.alpha, lessThan(255));
    });

    test('kAccents contains all 6 presets', () {
      expect(kAccents.length, 6);
      for (final key in ['orange', 'blue', 'violet', 'green', 'rose', 'teal']) {
        expect(kAccents.containsKey(key), true);
      }
    });
  });

  group('cfUI / cfMono', () {
    test('cfUI uses HankenGrotesk font family', () {
      expect(cfUI(size: 14).fontFamily, 'HankenGrotesk');
    });

    test('cfMono uses JetBrainsMono font family', () {
      expect(cfMono(size: 13).fontFamily, 'JetBrainsMono');
    });

    test('cfUI respects weight parameter', () {
      expect(cfUI(size: 14, weight: FontWeight.w700).fontWeight, FontWeight.w700);
    });
  });

  group('AppState', () {
    test('default is light orange', () {
      final s = AppState();
      expect(s.isDark, false);
      expect(s.accentName, 'orange');
    });

    test('setTheme toggles isDark', () {
      final s = AppState();
      s.setTheme(true);
      expect(s.isDark, true);
    });

    test('setAccent changes accent', () {
      final s = AppState();
      s.setAccent('blue');
      expect(s.accentName, 'blue');
      expect(s.theme.accent, const Color(0xFF3B82F6));
    });
  });
}
```

- [ ] **Step 3: 运行测试确认失败**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/theme_test.dart
```

Expected: FAILED — 找不到 `package:clipflow/core/theme/cf_theme.dart`

- [ ] **Step 4: 创建 `app/lib/core/theme/cf_theme.dart`**

```dart
import 'package:flutter/material.dart';

class CfColors {
  static const orange = Color(0xFFF97316);
  static const blue   = Color(0xFF3B82F6);
  static const violet = Color(0xFF7C3AED);
  static const green  = Color(0xFF16A34A);
  static const rose   = Color(0xFFE11D48);
  static const teal   = Color(0xFF0D9488);

  static const indigo        = Color(0xFF6366F1);
  static const indigoWash    = Color(0xFFEEF0FE);
  static const indigoDark    = Color(0xFF818CF8);
  static const indigoWashDark = Color(0x286366F1);
  static const amber         = Color(0xFFCA8A04);
  static const amberDark     = Color(0xFFFBBF24);

  // Light
  static const stageLt   = Color(0xFFE7E4DE);
  static const bgLt      = Color(0xFFFAF9F6);
  static const surfaceLt = Color(0xFFFFFFFF);
  static const surface2Lt = Color(0xFFF4F2EC);
  static const hoverLt   = Color(0xFFF0EEE7);
  static const borderLt  = Color(0xFFEAE7DF);
  static const border2Lt = Color(0xFFDAD0D0);
  static const hairlineLt = Color(0xFFF0EDE6);
  static const textLt    = Color(0xFF1C1A17);
  static const text2Lt   = Color(0xFF6C6860);
  static const text3Lt   = Color(0xFFA29D93);
  static const greenLt   = Color(0xFF16A34A);
  static const violetLt  = Color(0xFF7C3AED);
  static const amberLt   = Color(0xFFCA8A04);

  // Dark
  static const stageDk    = Color(0xFF0C0B0A);
  static const bgDk       = Color(0xFF161512);
  static const surfaceDk  = Color(0xFF1E1C18);
  static const surface2Dk = Color(0xFF262320);
  static const hoverDk    = Color(0xFF2A2723);
  static const borderDk   = Color(0xFF2C2925);
  static const border2Dk  = Color(0xFF3A352F);
  static const hairlineDk = Color(0xFF242118);
  static const textDk     = Color(0xFFF6F3ED);
  static const text2Dk    = Color(0xFFA8A399);
  static const text3Dk    = Color(0xFF6E6960);
  static const greenDk    = Color(0xFF34D399);
  static const violetDkDk = Color(0xFFA78BFA);
  static const amberDkDk  = Color(0xFFFBBF24);
}

class CfThemeData {
  final Color stage, bg, surface, surface2, hover, border, border2, hairline;
  final Color text, text2, text3;
  final Color accent, accentPress, accentSoft, accentWash, accentText, onAccent;
  final Color green, indigo, indigoWash, violet, amber;
  final bool isDark;

  const CfThemeData({
    required this.stage, required this.bg, required this.surface,
    required this.surface2, required this.hover, required this.border,
    required this.border2, required this.hairline,
    required this.text, required this.text2, required this.text3,
    required this.accent, required this.accentPress, required this.accentSoft,
    required this.accentWash, required this.accentText, required this.onAccent,
    required this.green, required this.indigo, required this.indigoWash,
    required this.violet, required this.amber, required this.isDark,
  });

  static CfThemeData light(Color accent) {
    final accentWash = Color.alphaBlend(accent.withOpacity(0.13), Colors.white);
    final accentText = Color.lerp(accent, const Color(0xFF1a0d00), 0.2)!;
    return CfThemeData(
      stage: CfColors.stageLt, bg: CfColors.bgLt, surface: CfColors.surfaceLt,
      surface2: CfColors.surface2Lt, hover: CfColors.hoverLt, border: CfColors.borderLt,
      border2: CfColors.border2Lt, hairline: CfColors.hairlineLt,
      text: CfColors.textLt, text2: CfColors.text2Lt, text3: CfColors.text3Lt,
      accent: accent, accentPress: _darken(accent, 0.08), accentSoft: _lighten(accent, 0.1),
      accentWash: accentWash, accentText: accentText, onAccent: Colors.white,
      green: CfColors.greenLt, indigo: CfColors.indigo, indigoWash: CfColors.indigoWash,
      violet: CfColors.violetLt, amber: CfColors.amberLt, isDark: false,
    );
  }

  static CfThemeData dark(Color accent) {
    final accentWash = accent.withOpacity(0.17);
    final accentText = Color.lerp(accent, Colors.white, 0.4)!;
    return CfThemeData(
      stage: CfColors.stageDk, bg: CfColors.bgDk, surface: CfColors.surfaceDk,
      surface2: CfColors.surface2Dk, hover: CfColors.hoverDk, border: CfColors.borderDk,
      border2: CfColors.border2Dk, hairline: CfColors.hairlineDk,
      text: CfColors.textDk, text2: CfColors.text2Dk, text3: CfColors.text3Dk,
      accent: accent, accentPress: _darken(accent, 0.08), accentSoft: _lighten(accent, 0.1),
      accentWash: accentWash, accentText: accentText, onAccent: Colors.white,
      green: CfColors.greenDk, indigo: CfColors.indigoDark, indigoWash: CfColors.indigoWashDark,
      violet: CfColors.violetDkDk, amber: CfColors.amberDkDk, isDark: true,
    );
  }

  static Color _darken(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
  }

  static Color _lighten(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
  }
}

const Map<String, Color> kAccents = {
  'orange': Color(0xFFF97316),
  'blue':   Color(0xFF3B82F6),
  'violet': Color(0xFF7C3AED),
  'green':  Color(0xFF16A34A),
  'rose':   Color(0xFFE11D48),
  'teal':   Color(0xFF0D9488),
};

TextStyle cfUI({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? letterSpacing,
  double? height,
}) => TextStyle(
  fontFamily: 'HankenGrotesk',
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: letterSpacing,
  height: height,
);

TextStyle cfMono({
  double size = 13,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? letterSpacing,
}) => TextStyle(
  fontFamily: 'JetBrainsMono',
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: letterSpacing,
);

const double rCard = 16;
const double rBtn  = 11;
const double rChip = 8;
const double rPill = 999;

BoxDecoration cardDecoration(CfThemeData t) => BoxDecoration(
  color: t.surface,
  border: Border.all(color: t.border),
  borderRadius: BorderRadius.circular(rCard),
  boxShadow: t.isDark
      ? [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 2, offset: const Offset(0, 1))]
      : [
          BoxShadow(color: const Color(0x0A1C1A17), blurRadius: 2, offset: const Offset(0, 1)),
          BoxShadow(color: const Color(0x0D1C1A17), blurRadius: 3, offset: const Offset(0, 1)),
        ],
);

extension CfThemeContext on BuildContext {
  CfThemeData get cfTheme => CfInheritedTheme.of(this);
}

class CfInheritedTheme extends InheritedWidget {
  final CfThemeData data;
  const CfInheritedTheme({super.key, required this.data, required super.child});

  static CfThemeData of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<CfInheritedTheme>()?.data
        ?? CfThemeData.light(CfColors.orange);
  }

  @override
  bool updateShouldNotify(CfInheritedTheme old) => old.data != data;
}

// AppState lives here to avoid circular imports between theme_test and app_state
class AppState extends ChangeNotifier {
  bool _isDark = false;
  String _accentName = 'orange';

  bool get isDark => _isDark;
  String get accentName => _accentName;
  Color get accent => kAccents[_accentName] ?? CfColors.orange;
  CfThemeData get theme => _isDark ? CfThemeData.dark(accent) : CfThemeData.light(accent);

  void setTheme(bool dark) { _isDark = dark; notifyListeners(); }
  void setAccent(String name) { _accentName = name; notifyListeners(); }
}
```

- [ ] **Step 5: 运行测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/theme_test.dart
```

Expected: All PASSED

- [ ] **Step 6: Commit**

```bash
cd /Users/yanwenjie/private_projects/clipflow
git add app/lib/core/theme/ app/test/theme_test.dart
git commit -m "feat(app): add core theme, design tokens, AppState"
```

---

### Task 4: UI 模型 `ui_models.dart`

**Files:**
- Create: `app/lib/core/models/ui_models.dart`

- [ ] **Step 1: 创建目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/lib/core/models
```

- [ ] **Step 2: 创建 `app/lib/core/models/ui_models.dart`**

```dart
import 'package:flutter/material.dart';

enum ClipKind  { link, text, code, image, file }
enum DeviceType { laptop, phone, desktop, tablet }
enum NetType   { lan, relay }

class ClipItem {
  final ClipKind kind;
  final String main, source, time;
  final DeviceType sourceDevice;
  final NetType net;
  final bool pinned;
  const ClipItem({required this.kind, required this.main, required this.source,
    required this.sourceDevice, required this.time, required this.net, this.pinned = false});
}

class DeviceInfo {
  final String name, subtitle;
  final DeviceType type;
  final bool online, isSelf;
  const DeviceInfo({required this.name, required this.type, required this.subtitle,
    required this.online, this.isSelf = false});
}

class TransferItem {
  final String name, size, dest, speed, remaining;
  final double progress;
  final NetType net;
  const TransferItem({required this.name, required this.size, required this.dest,
    required this.progress, required this.speed, required this.remaining, required this.net});
}

const kClips = [
  ClipItem(kind: ClipKind.link,  main: 'github.com/clipflow/releases/tag/v1.0.0',
    source: 'MacBook', sourceDevice: DeviceType.laptop,  time: '2 分钟前', net: NetType.lan, pinned: true),
  ClipItem(kind: ClipKind.code,  main: 'git clone git@github.com:clipflow/clipflow.git',
    source: 'Office-PC', sourceDevice: DeviceType.desktop, time: '11:05', net: NetType.lan),
  ClipItem(kind: ClipKind.text,  main: '下午三点的发布评审改到 4F 会议室，记得带上变更日志。',
    source: 'iPhone', sourceDevice: DeviceType.phone,   time: '14:20', net: NetType.relay),
  ClipItem(kind: ClipKind.image, main: '截图 2026-06-10 21.42.png',
    source: 'iPad',   sourceDevice: DeviceType.tablet,  time: '昨天 · 1.8 MB', net: NetType.lan),
  ClipItem(kind: ClipKind.text,  main: 'yan.clip@proton.me · 验证码 482915',
    source: 'iPhone', sourceDevice: DeviceType.phone,   time: '昨天 18:03', net: NetType.relay),
];

const kDevices = [
  DeviceInfo(name: 'MacBook',   type: DeviceType.laptop,  subtitle: 'macOS 14 · LAN 直连',          online: true,  isSelf: true),
  DeviceInfo(name: 'iPhone',    type: DeviceType.phone,   subtitle: 'iOS 17 · Relay 中转',           online: true),
  DeviceInfo(name: 'Office-PC', type: DeviceType.desktop, subtitle: 'Windows 11 · LAN 直连',         online: true),
  DeviceInfo(name: 'iPad',      type: DeviceType.tablet,  subtitle: 'iPadOS · 上次活动 2 小时前',     online: false),
];

const kActiveTransfer = TransferItem(
  name: 'clipflow-redesign.sketch', size: '248 MB', dest: 'iPhone',
  progress: 0.68, speed: '12 MB/s', remaining: '剩 18 秒', net: NetType.lan,
);

IconData deviceIcon(DeviceType t) => switch (t) {
  DeviceType.laptop  => Icons.laptop_mac_outlined,
  DeviceType.phone   => Icons.phone_iphone_outlined,
  DeviceType.desktop => Icons.desktop_mac_outlined,
  DeviceType.tablet  => Icons.tablet_mac_outlined,
};

IconData clipIcon(ClipKind k) => switch (k) {
  ClipKind.link  => Icons.link_rounded,
  ClipKind.text  => Icons.short_text_rounded,
  ClipKind.code  => Icons.code_rounded,
  ClipKind.image => Icons.image_outlined,
  ClipKind.file  => Icons.insert_drive_file_outlined,
};

Color clipColor(ClipKind k, {required Color accent, required Color accentText,
    required Color violet, required Color indigo, required Color amber, required Color text2}) =>
  switch (k) {
    ClipKind.link  => accentText,
    ClipKind.text  => text2,
    ClipKind.code  => indigo,
    ClipKind.image => violet,
    ClipKind.file  => amber,
  };
```

- [ ] **Step 3: 验证无分析错误**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze lib/core/models/
```

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
cd /Users/yanwenjie/private_projects/clipflow
git add app/lib/core/models/ui_models.dart
git commit -m "feat(app): add ui models and sample data"
```

---

### Task 5: 设计组件 `cf_widgets.dart`（TDD）

**Files:**
- Create: `app/test/widgets_test.dart`
- Create: `app/lib/ui/widgets/cf_widgets.dart`

- [ ] **Step 1: 创建目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/lib/ui/widgets
```

- [ ] **Step 2: 创建 `app/test/widgets_test.dart`**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/theme/cf_theme.dart';
import 'package:clipflow/core/models/ui_models.dart';
import 'package:clipflow/ui/widgets/cf_widgets.dart';
import 'package:clipflow/ui/screens/home_screen.dart';

Widget wrap(Widget child, {bool dark = false}) {
  final t = dark ? CfThemeData.dark(CfColors.orange) : CfThemeData.light(CfColors.orange);
  return CfInheritedTheme(data: t, child: MaterialApp(home: Scaffold(body: child)));
}

void main() {
  group('OnlineDot', () {
    testWidgets('renders when online', (tester) async {
      await tester.pumpWidget(wrap(const OnlineDot(online: true)));
      expect(find.byType(OnlineDot), findsOneWidget);
    });
    testWidgets('renders when offline', (tester) async {
      await tester.pumpWidget(wrap(const OnlineDot(online: false)));
      expect(find.byType(OnlineDot), findsOneWidget);
    });
  });

  group('NetBadge', () {
    testWidgets('shows LAN', (tester) async {
      await tester.pumpWidget(wrap(const NetBadge(net: NetType.lan)));
      expect(find.text('LAN'), findsOneWidget);
    });
    testWidgets('shows Relay', (tester) async {
      await tester.pumpWidget(wrap(const NetBadge(net: NetType.relay)));
      expect(find.text('Relay'), findsOneWidget);
    });
  });

  group('AccentButton', () {
    testWidgets('renders label', (tester) async {
      await tester.pumpWidget(wrap(AccentButton(icon: Icons.add, label: '测试', onTap: () {})));
      expect(find.text('测试'), findsOneWidget);
    });
  });

  group('PanelHeader', () {
    testWidgets('shows title and EN uppercase', (tester) async {
      await tester.pumpWidget(wrap(const PanelHeader(title: '最近', titleEn: 'Recent')));
      expect(find.text('最近'), findsOneWidget);
      expect(find.text('RECENT'), findsOneWidget);
    });
    testWidgets('shows count when provided', (tester) async {
      await tester.pumpWidget(wrap(const PanelHeader(title: '最近', titleEn: 'Recent', count: '5')));
      expect(find.text('5'), findsOneWidget);
    });
  });

  group('RecentPanel', () {
    testWidgets('renders sample clips', (tester) async {
      await tester.pumpWidget(wrap(const RecentPanel()));
      await tester.pump();
      expect(find.textContaining('github.com'), findsOneWidget);
    });
  });

  group('HomeScreen', () {
    testWidgets('desktop layout at 1280x800', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(wrap(const HomeScreen()));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('All in sync'), findsOneWidget);
      expect(find.text('概览'), findsWidgets);
    });

    testWidgets('phone layout at 390x844', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(wrap(const HomeScreen()));
      await tester.pump();
      expect(find.text('All in sync'), findsOneWidget);
    });
  });
}
```

- [ ] **Step 3: 运行测试确认失败**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/widgets_test.dart
```

Expected: FAILED — `package:clipflow/ui/widgets/cf_widgets.dart` not found

- [ ] **Step 4: 创建 `app/lib/ui/widgets/cf_widgets.dart`**

（从参考实现 `/Users/yanwenjie/private_projects/sonnet/clipflow/lib/widgets/cf_widgets.dart` 迁移，更新 import 路径，移除 google_fonts 依赖）

```dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/models/ui_models.dart';

// ─── OnlineDot ────────────────────────────────────────────────
class OnlineDot extends StatefulWidget {
  final bool online;
  final double size;
  const OnlineDot({super.key, required this.online, this.size = 7});

  @override
  State<OnlineDot> createState() => _OnlineDotState();
}

class _OnlineDotState extends State<OnlineDot> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
    _pulse = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final color = widget.online ? t.green : t.text3;
    if (!widget.online) {
      return Container(
        width: widget.size, height: widget.size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
    }
    return AnimatedBuilder(
      animation: _pulse,
      builder: (_, __) {
        final p = _pulse.value;
        return SizedBox(
          width: widget.size + 12, height: widget.size + 12,
          child: Stack(alignment: Alignment.center, children: [
            if (p < 0.7)
              Container(
                width: widget.size + p * 14, height: widget.size + p * 14,
                decoration: BoxDecoration(shape: BoxShape.circle,
                    color: t.green.withOpacity((1 - p / 0.7) * 0.35)),
              ),
            Container(width: widget.size, height: widget.size,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          ]),
        );
      },
    );
  }
}

// ─── NetBadge ─────────────────────────────────────────────────
class NetBadge extends StatelessWidget {
  final NetType net;
  const NetBadge({super.key, required this.net});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final isLan = net == NetType.lan;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isLan ? t.accentWash : t.indigoWash,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(isLan ? 'LAN' : 'Relay',
          style: cfMono(size: 10, weight: FontWeight.w700,
              color: isLan ? t.accentText : t.indigo, letterSpacing: 0.03)),
    );
  }
}

// ─── AccentButton ─────────────────────────────────────────────
class AccentButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const AccentButton({super.key, required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 40, padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(rBtn),
            boxShadow: [BoxShadow(color: t.accentPress.withOpacity(0.3), blurRadius: 2, offset: const Offset(0, 1))]),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: t.onAccent), const SizedBox(width: 8),
          Text(label, style: cfUI(size: 14, weight: FontWeight.w600, color: t.onAccent)),
        ]),
      ),
    );
  }
}

// ─── GhostButton ──────────────────────────────────────────────
class GhostButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool compact;
  const GhostButton({super.key, required this.icon, required this.label, this.onTap, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: compact ? 44 : 40, padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 15),
        decoration: BoxDecoration(color: t.surface, border: Border.all(color: t.border2),
            borderRadius: BorderRadius.circular(rBtn)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: t.text2), const SizedBox(width: 8),
          Text(label, style: cfUI(size: 14, weight: FontWeight.w600, color: t.text)),
        ]),
      ),
    );
  }
}

// ─── SquareIconButton ─────────────────────────────────────────
class SquareIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const SquareIconButton({super.key, required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44, height: 44,
        decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(rBtn)),
        child: Icon(icon, size: 19, color: t.text2),
      ),
    );
  }
}

// ─── PanelHeader ──────────────────────────────────────────────
class PanelHeader extends StatelessWidget {
  final String title, titleEn;
  final String? count, linkLabel;
  final VoidCallback? onLink;
  const PanelHeader({super.key, required this.title, required this.titleEn,
      this.count, this.linkLabel, this.onLink});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 13),
      child: Row(children: [
        Text(title, style: cfUI(size: 15, weight: FontWeight.w700, color: t.text, letterSpacing: -0.01)),
        const SizedBox(width: 10),
        Text(titleEn.toUpperCase(), style: cfMono(size: 11, weight: FontWeight.w500, color: t.text3, letterSpacing: 0.02)),
        if (count != null) ...[
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(rPill)),
            child: Text(count!, style: cfUI(size: 11.5, weight: FontWeight.w600, color: t.text3)),
          ),
        ],
        const Spacer(),
        if (linkLabel != null)
          GestureDetector(
            onTap: onLink,
            child: Row(children: [
              Text(linkLabel!, style: cfUI(size: 12.5, weight: FontWeight.w600, color: t.text3)),
              Icon(Icons.chevron_right_rounded, size: 15, color: t.text3),
            ]),
          ),
      ]),
    );
  }
}

// ─── FlowRailCard ─────────────────────────────────────────────
class FlowRailCard extends StatefulWidget {
  final bool compact;
  const FlowRailCard({super.key, this.compact = false});

  @override
  State<FlowRailCard> createState() => _FlowRailCardState();
}

class _FlowRailCardState extends State<FlowRailCard> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      decoration: cardDecoration(t),
      padding: EdgeInsets.symmetric(horizontal: widget.compact ? 16 : 22, vertical: widget.compact ? 14 : 17),
      child: Row(children: [
        _FlowNode(icon: Icons.laptop_mac_outlined, name: 'MacBook', subtitle: '此设备 · macOS', isSelf: true),
        const SizedBox(width: 20),
        Expanded(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, __) => SizedBox(
              height: 20,
              child: CustomPaint(
                painter: _FlowLinePainter(progress: _ctrl.value, accent: t.accent, hairline: t.hairline),
                size: Size.infinite,
              ),
            ),
          ),
        ),
        const SizedBox(width: 20),
        Wrap(spacing: 8, children: [
          _PeerChip(icon: Icons.phone_iphone_outlined,  label: widget.compact ? null : 'iPhone',    online: true),
          _PeerChip(icon: Icons.desktop_mac_outlined,   label: widget.compact ? null : 'Office-PC', online: true),
          _PeerChip(icon: Icons.tablet_mac_outlined,    label: widget.compact ? null : 'iPad',      online: false),
        ]),
      ]),
    );
  }
}

class _FlowLinePainter extends CustomPainter {
  final double progress;
  final Color accent, hairline;
  _FlowLinePainter({required this.progress, required this.accent, required this.hairline});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2),
        Paint()..color = hairline..strokeWidth = 2..style = PaintingStyle.stroke..strokeCap = StrokeCap.round);
    final tw = size.width * 0.34;
    final ts = progress * (size.width + tw) - tw;
    canvas.drawLine(
      Offset(ts.clamp(0.0, size.width), size.height / 2),
      Offset((ts + tw).clamp(0.0, size.width), size.height / 2),
      Paint()
        ..shader = LinearGradient(colors: [Colors.transparent, accent, Colors.transparent])
            .createShader(Rect.fromLTWH(ts, 0, tw, size.height))
        ..strokeWidth = 2..style = PaintingStyle.stroke..strokeCap = StrokeCap.round,
    );
    final dx = progress * size.width;
    if (progress > 0.04 && progress < 0.96) {
      final op = progress < 0.08 ? progress / 0.08 : (progress > 0.88 ? (1 - progress) / 0.12 : 1.0);
      canvas.drawCircle(Offset(dx, size.height / 2), 5.5, Paint()..color = accent.withOpacity(0.3 * op));
      canvas.drawCircle(Offset(dx, size.height / 2), 3.5, Paint()..color = accent.withOpacity(op));
    }
  }

  @override
  bool shouldRepaint(_FlowLinePainter old) => old.progress != progress;
}

class _FlowNode extends StatelessWidget {
  final IconData icon;
  final String name, subtitle;
  final bool isSelf;
  const _FlowNode({required this.icon, required this.name, required this.subtitle, this.isSelf = false});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 38, height: 38,
        decoration: BoxDecoration(color: isSelf ? t.accentWash : t.surface2, borderRadius: BorderRadius.circular(11)),
        child: Icon(icon, size: 20, color: isSelf ? t.accentText : t.text2),
      ),
      const SizedBox(width: 10),
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(name, style: cfUI(size: 14, weight: FontWeight.w600, color: t.text)),
        Text(subtitle, style: cfUI(size: 11.5, weight: FontWeight.w500, color: isSelf ? t.accentText : t.text3)),
      ]),
    ]);
  }
}

class _PeerChip extends StatelessWidget {
  final IconData icon;
  final String? label;
  final bool online;
  const _PeerChip({required this.icon, this.label, required this.online});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Opacity(
      opacity: online ? 1.0 : 0.5,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: label != null ? 11 : 8, vertical: 6),
        decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(rPill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: t.text3),
          if (label != null) ...[const SizedBox(width: 7), Text(label!, style: cfUI(size: 12.5, weight: FontWeight.w600, color: t.text2))],
          const SizedBox(width: 7),
          OnlineDot(online: online, size: 6),
        ]),
      ),
    );
  }
}

// ─── StatsGrid ────────────────────────────────────────────────
class StatsGrid extends StatelessWidget {
  final bool compact;
  const StatsGrid({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(child: _StatTile(icon: Icons.bolt_rounded,      label: '今日同步', value: '24',  unit: '条',  detail: '↑ 8  较昨日',         compact: compact)),
      SizedBox(width: compact ? 9 : 13),
      Expanded(child: _StatTile(icon: Icons.swap_vert_rounded, label: '本周传输', value: '1.2', unit: 'GB', detail: '12 个文件 · 局域网为主', compact: compact)),
      SizedBox(width: compact ? 9 : 13),
      Expanded(child: _StatTile(icon: Icons.shield_outlined,   label: '加密会话', value: '100', unit: '%',  detail: 'X25519 · 端到端',       compact: compact)),
    ]);
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label, value, unit, detail;
  final bool compact;
  const _StatTile({required this.icon, required this.label, required this.value,
      required this.unit, required this.detail, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      decoration: cardDecoration(t),
      padding: EdgeInsets.symmetric(horizontal: compact ? 13 : 19, vertical: compact ? 13 : 17),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 15, color: t.text3), const SizedBox(width: 7),
          Expanded(child: Text(label, style: cfUI(size: compact ? 11 : 12, weight: FontWeight.w600, color: t.text3, letterSpacing: 0.02))),
        ]),
        const SizedBox(height: 7),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(value, style: cfMono(size: compact ? 23 : 30, weight: FontWeight.w500, color: t.text)),
          const SizedBox(width: 6),
          Text(unit, style: cfUI(size: 14, weight: FontWeight.w500, color: t.text3)),
        ]),
        if (!compact) ...[const SizedBox(height: 7), Text(detail, style: cfUI(size: 12, color: t.text2))],
      ]),
    );
  }
}

// ─── RecentPanel ──────────────────────────────────────────────
class RecentPanel extends StatelessWidget {
  const RecentPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      decoration: cardDecoration(t),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PanelHeader(title: '最近', titleEn: 'Recent', count: '24', linkLabel: 'Feed', onLink: () {}),
        ...kClips.map((clip) => _ClipRow(clip: clip)),
      ]),
    );
  }
}

class _ClipRow extends StatefulWidget {
  final ClipItem clip;
  const _ClipRow({required this.clip});

  @override
  State<_ClipRow> createState() => _ClipRowState();
}

class _ClipRowState extends State<_ClipRow> with SingleTickerProviderStateMixin {
  bool _hover = false;
  late AnimationController _flashCtrl;
  late Animation<Color?> _flashAnim;

  @override
  void initState() {
    super.initState();
    _flashCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  }

  @override
  void dispose() { _flashCtrl.dispose(); super.dispose(); }

  void _onTap() {
    final t = context.cfTheme;
    _flashAnim = ColorTween(begin: t.accentWash, end: Colors.transparent).animate(_flashCtrl);
    _flashCtrl.forward(from: 0);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制到剪贴板', style: cfUI(color: Colors.white)), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final iconColor = clipColor(widget.clip.kind, accent: t.accent, accentText: t.accentText,
        violet: t.violet, indigo: t.indigo, amber: t.amber, text2: t.text2);
    final isMono = widget.clip.kind == ClipKind.link || widget.clip.kind == ClipKind.code;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: _onTap,
        child: AnimatedBuilder(
          animation: _flashCtrl,
          builder: (_, __) {
            final bg = _flashCtrl.isAnimating ? _flashAnim.value : null;
            return Container(
              color: bg ?? (_hover ? t.hover : Colors.transparent),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(children: [
                Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(10)),
                  child: Icon(clipIcon(widget.clip.kind), size: 17, color: iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.clip.main, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: isMono
                          ? cfMono(size: 12.5, weight: FontWeight.w500, color: t.text)
                          : cfUI(size: 13.5, weight: FontWeight.w500, color: t.text)),
                  const SizedBox(height: 3),
                  Row(children: [
                    Icon(deviceIcon(widget.clip.sourceDevice), size: 13, color: t.text3),
                    const SizedBox(width: 5),
                    Text(widget.clip.source, style: cfUI(size: 11.5, weight: FontWeight.w500, color: t.text3)),
                    const SizedBox(width: 8),
                    Text('· ${widget.clip.time}', style: cfUI(size: 11.5, color: t.text3)),
                  ]),
                ])),
                const SizedBox(width: 8),
                if (widget.clip.pinned) ...[Icon(Icons.push_pin_rounded, size: 14, color: t.accentText), const SizedBox(width: 8)],
                NetBadge(net: widget.clip.net),
              ]),
            );
          },
        ),
      ),
    );
  }
}

// ─── DevicesPanel ─────────────────────────────────────────────
class DevicesPanel extends StatelessWidget {
  const DevicesPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      decoration: cardDecoration(t),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PanelHeader(title: '设备', titleEn: 'Devices', count: '3 / 4', linkLabel: '管理', onLink: () {}),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
          child: Column(children: kDevices.map((d) => _DeviceRow(device: d)).toList()),
        ),
      ]),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  final DeviceInfo device;
  const _DeviceRow({required this.device});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.hairline))),
      child: Row(children: [
        Container(
          width: 34, height: 34,
          decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(10)),
          child: Icon(deviceIcon(device.type), size: 18, color: t.text2),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(device.name, style: cfUI(size: 13.5, weight: FontWeight.w600, color: t.text)),
            if (device.isSelf) ...[
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: t.accentWash, borderRadius: BorderRadius.circular(5)),
                child: Text('此设备', style: cfUI(size: 10, weight: FontWeight.w700, color: t.accentText, letterSpacing: 0.02)),
              ),
            ],
          ]),
          const SizedBox(height: 2),
          Text(device.subtitle, style: cfUI(size: 11.5, color: t.text3)),
        ])),
        Row(children: [
          OnlineDot(online: device.online, size: 7), const SizedBox(width: 6),
          Text(device.online ? '在线' : '离线',
              style: cfUI(size: 11.5, weight: FontWeight.w600, color: device.online ? t.text2 : t.text3)),
        ]),
      ]),
    );
  }
}

// ─── TransferPanel ────────────────────────────────────────────
class TransferPanel extends StatefulWidget {
  const TransferPanel({super.key});

  @override
  State<TransferPanel> createState() => _TransferPanelState();
}

class _TransferPanelState extends State<TransferPanel> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fillAnim;
  double _liveProgress = 0.68;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
    _fillAnim = Tween<double>(begin: 0, end: 0.68).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    _ctrl.forward();
    _ctrl.addStatusListener((s) { if (s == AnimationStatus.completed) _startDrift(); });
  }

  void _startDrift() {
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      setState(() { _liveProgress = math.min(0.99, _liveProgress + math.Random().nextDouble() * 0.014); });
      _startDrift();
    });
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final progress = _ctrl.isCompleted ? _liveProgress : _fillAnim.value;
    return Container(
      decoration: cardDecoration(t),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PanelHeader(title: '传输', titleEn: 'Transfers', linkLabel: '全部', onLink: () {}),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 38, height: 38,
                decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(11)),
                child: Icon(Icons.insert_drive_file_outlined, size: 19, color: t.amber),
              ),
              const SizedBox(width: 11),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(kActiveTransfer.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: cfUI(size: 13.5, weight: FontWeight.w600, color: t.text))),
                  const SizedBox(width: 7),
                  Icon(Icons.arrow_forward_rounded, size: 13, color: t.text3),
                  const SizedBox(width: 4),
                  Text('iPhone', style: cfUI(size: 13, color: t.text3)),
                ]),
                const SizedBox(height: 2),
                Text('${kActiveTransfer.size} · 端到端加密', style: cfUI(size: 11.5, color: t.text3)),
              ])),
              const SizedBox(width: 8),
              Text('${(progress * 100).round()}%', style: cfMono(size: 15, weight: FontWeight.w500, color: t.text)),
            ]),
            const SizedBox(height: 11),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (_, __) => LinearProgressIndicator(value: progress,
                    backgroundColor: t.surface2, valueColor: AlwaysStoppedAnimation(t.accent), minHeight: 6),
              ),
            ),
            const SizedBox(height: 11),
            Row(children: [
              Text(kActiveTransfer.speed, style: cfMono(size: 11.5, color: t.text3)),
              const SizedBox(width: 9), Text('·', style: cfUI(size: 11.5, color: t.text3)), const SizedBox(width: 9),
              Text(kActiveTransfer.remaining, style: cfUI(size: 11.5, color: t.text3)),
              const Spacer(),
              NetBadge(net: kActiveTransfer.net),
            ]),
            Container(
              margin: const EdgeInsets.only(top: 13), padding: const EdgeInsets.only(top: 11),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: t.hairline))),
              child: Row(children: [
                Icon(Icons.check_circle_outline_rounded, size: 17, color: t.green), const SizedBox(width: 10),
                Expanded(child: Text('report.pdf', style: cfUI(size: 12.5, weight: FontWeight.w600, color: t.text))),
                Text('已接收 · 4 MB', style: cfUI(size: 12.5, color: t.text2)), const SizedBox(width: 8),
                Text('14:02', style: cfUI(size: 11.5, color: t.text3)),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}
```

- [ ] **Step 5: 运行 widget 测试（不含 HomeScreen 组，该组在 Step 6 后通过）**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/widgets_test.dart --name "OnlineDot|NetBadge|AccentButton|PanelHeader|RecentPanel"
```

Expected: All PASSED

- [ ] **Step 6: Commit**

```bash
cd /Users/yanwenjie/private_projects/clipflow
git add app/lib/ui/widgets/cf_widgets.dart app/test/widgets_test.dart
git commit -m "feat(app): add design system widgets"
```

---

### Task 6: Home Screen

**Files:**
- Create: `app/lib/ui/screens/home_screen.dart`

- [ ] **Step 1: 创建目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/lib/ui/screens
```

- [ ] **Step 2: 创建 `app/lib/ui/screens/home_screen.dart`**

（从 `/Users/yanwenjie/private_projects/sonnet/clipflow/lib/screens/home_screen.dart` 迁移，更新 import 路径）

```dart
import 'package:flutter/material.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/models/ui_models.dart';
import '../widgets/cf_widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MediaQuery.of(context).size.width >= 900
        ? const _DesktopHome()
        : const _PhoneHome();
  }
}

// ─── Desktop ──────────────────────────────────────────────────

class _DesktopHome extends StatefulWidget {
  const _DesktopHome();

  @override
  State<_DesktopHome> createState() => _DesktopHomeState();
}

class _DesktopHomeState extends State<_DesktopHome> {
  int _navIndex = 0;
  static const _navItems = [
    (Icons.grid_view_rounded, '概览'),
    (Icons.list_alt_rounded, 'Feed'),
    (Icons.devices_rounded, '设备'),
    (Icons.swap_vert_rounded, '传输'),
    (Icons.settings_outlined, '设置'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Row(children: [
      Container(
        width: 84, color: t.surface,
        child: Column(children: [
          const SizedBox(height: 22),
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(9)),
            child: const Icon(Icons.content_copy_rounded, size: 18, color: Colors.white),
          ),
          const SizedBox(height: 18),
          for (int i = 0; i < _navItems.length; i++)
            _RailButton(icon: _navItems[i].$1, label: _navItems[i].$2,
                selected: i == _navIndex, onTap: () => setState(() => _navIndex = i)),
          const Spacer(),
          Column(children: [
            OnlineDot(online: true, size: 7), const SizedBox(height: 5),
            Text('在线', style: cfUI(size: 11, weight: FontWeight.w600, color: t.text2)),
            Text('LAN', style: cfUI(size: 10, color: t.text3)),
          ]),
          const SizedBox(height: 14),
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                  colors: t.isDark
                      ? [const Color(0xFF3A2A1A), const Color(0xFF5A3A1E)]
                      : [const Color(0xFFFFE8D2), const Color(0xFFFFD3AE)]),
              border: Border.all(color: t.border),
            ),
            child: Center(child: Text('Y', style: cfUI(size: 13, weight: FontWeight.w700, color: const Color(0xFF7A3B12)))),
          ),
          const SizedBox(height: 18),
        ]),
      ),
      Container(width: 1, color: t.border),
      Expanded(child: Container(color: t.bg, child: const _DesktopContent())),
    ]);
  }
}

class _RailButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _RailButton({required this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 60, margin: const EdgeInsets.symmetric(vertical: 1.5),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(color: selected ? t.hover : Colors.transparent, borderRadius: BorderRadius.circular(14)),
        child: Stack(alignment: Alignment.center, children: [
          if (selected)
            Positioned(left: -18, child: Container(
              width: 3, height: 22,
              decoration: BoxDecoration(color: t.accent,
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(3))),
            )),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 21, color: selected ? t.accentText : t.text3),
            const SizedBox(height: 5),
            Text(label, style: cfUI(size: 10.5, weight: FontWeight.w600,
                color: selected ? t.accentText : t.text3, letterSpacing: 0.01)),
          ]),
        ]),
      ),
    );
  }
}

class _DesktopContent extends StatelessWidget {
  const _DesktopContent();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(44, 34, 44, 46),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _DesktopHero(),
            const SizedBox(height: 22),
            const FlowRailCard(),
            const SizedBox(height: 22),
            const StatsGrid(),
            const SizedBox(height: 13),
            _BentoGrid(),
          ]),
        ),
      ),
    );
  }
}

class _DesktopHero extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final now = DateTime.now();
    final days = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    final timeStr = '${days[now.weekday % 7]} · ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(timeStr, style: cfMono(size: 12, weight: FontWeight.w500, color: t.text3, letterSpacing: 0.04)),
          const SizedBox(width: 9),
          Container(width: 3, height: 3, decoration: BoxDecoration(color: t.border2, shape: BoxShape.circle)),
          const SizedBox(width: 9),
          OnlineDot(online: true, size: 6), const SizedBox(width: 6),
          Text('实时同步中', style: cfUI(size: 12, weight: FontWeight.w500, color: t.accentText)),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Text('All in sync', style: cfUI(size: 46, weight: FontWeight.w700, color: t.text, letterSpacing: -0.035, height: 1.02)),
          const SizedBox(width: 16),
          Container(width: 13, height: 13, margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(color: t.green, shape: BoxShape.circle)),
        ]),
        const SizedBox(height: 13),
        RichText(text: TextSpan(style: cfUI(size: 15.5, height: 1.55, color: t.text2), children: [
          TextSpan(text: '4 台设备已配对，3 台在线。', style: cfUI(size: 15.5, weight: FontWeight.w600, color: t.text, height: 1.55)),
          const TextSpan(text: '剪贴板正在跨设备实时流动，全程端到端加密。'),
        ])),
      ])),
      const SizedBox(width: 24),
      Wrap(spacing: 9, children: [
        AccentButton(icon: Icons.add_rounded, label: '捕获剪贴板', onTap: () {}),
        GhostButton(icon: Icons.swap_vert_rounded, label: '发送文件', onTap: () {}),
        GhostButton(icon: Icons.devices_rounded, label: '配对设备', onTap: () {}),
      ]),
    ]);
  }
}

class _BentoGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Expanded(flex: 142, child: RecentPanel()),
      const SizedBox(width: 13),
      Expanded(flex: 100, child: Column(children: [
        const DevicesPanel(), const SizedBox(height: 13), const TransferPanel(),
      ])),
    ]);
  }
}

// ─── Phone ────────────────────────────────────────────────────

class _PhoneHome extends StatefulWidget {
  const _PhoneHome();

  @override
  State<_PhoneHome> createState() => _PhoneHomeState();
}

class _PhoneHomeState extends State<_PhoneHome> {
  int _tabIndex = 0;
  static const _tabs = [
    (Icons.grid_view_rounded, '概览'),
    (Icons.list_alt_rounded, 'Feed'),
    (Icons.devices_rounded, '设备'),
    (Icons.swap_vert_rounded, '传输'),
    (Icons.settings_outlined, '设置'),
  ];

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _PhoneHero(), const SizedBox(height: 18),
          _PhoneActions(), const SizedBox(height: 18),
          const FlowRailCard(compact: true), const SizedBox(height: 14),
          const StatsGrid(compact: true), const SizedBox(height: 22),
          _PhoneSection(title: '最近', titleEn: 'Recent', linkLabel: 'Feed', onLink: () {}, child: const RecentPanel()),
          const SizedBox(height: 22),
          _PhoneSection(title: '设备', titleEn: 'Devices', linkLabel: '管理', onLink: () {}, child: const DevicesPanel()),
          const SizedBox(height: 22),
          _PhoneSection(title: '传输', titleEn: 'Transfers', child: const TransferPanel()),
          const SizedBox(height: 22),
        ]),
      )),
      Positioned(left: 0, right: 0, bottom: 0,
          child: _PhoneTabBar(tabs: _tabs, selectedIndex: _tabIndex, onTap: (i) => setState(() => _tabIndex = i))),
    ]);
  }
}

class _PhoneHero extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('周四 · 9:41', style: cfMono(size: 12, weight: FontWeight.w500, color: t.text3, letterSpacing: 0.04)),
          const SizedBox(width: 9),
          Container(width: 3, height: 3, decoration: BoxDecoration(color: t.border2, shape: BoxShape.circle)),
          const SizedBox(width: 9),
          OnlineDot(online: true, size: 6), const SizedBox(width: 6),
          Text('同步中', style: cfUI(size: 12, weight: FontWeight.w500, color: t.accentText)),
        ]),
        const SizedBox(height: 11),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Text('All in sync', style: cfUI(size: 34, weight: FontWeight.w700, color: t.text, letterSpacing: -0.035, height: 1.02)),
          const SizedBox(width: 11),
          Container(width: 11, height: 11, margin: const EdgeInsets.only(bottom: 5),
              decoration: BoxDecoration(color: t.green, shape: BoxShape.circle)),
        ]),
        const SizedBox(height: 11),
        RichText(text: TextSpan(style: cfUI(size: 14, height: 1.55, color: t.text2), children: [
          TextSpan(text: '4 台设备已配对，3 台在线。', style: cfUI(size: 14, weight: FontWeight.w600, color: t.text, height: 1.55)),
          const TextSpan(text: '内容跨设备实时流动。'),
        ])),
      ]),
    );
  }
}

class _PhoneActions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(child: SizedBox(height: 44, child: _AccentFull(icon: Icons.add_rounded, label: '捕获'))),
      const SizedBox(width: 9),
      Expanded(child: SizedBox(height: 44, child: _GhostFull(icon: Icons.swap_vert_rounded, label: '发送文件'))),
      const SizedBox(width: 9),
      SquareIconButton(icon: Icons.devices_rounded, onTap: () {}),
    ]);
  }
}

class _AccentFull extends StatelessWidget {
  final IconData icon;
  final String label;
  const _AccentFull({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return GestureDetector(
      child: Container(
        decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(rBtn),
            boxShadow: [BoxShadow(color: t.accentPress.withOpacity(0.3), blurRadius: 2, offset: const Offset(0, 1))]),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 18, color: t.onAccent), const SizedBox(width: 8),
          Text(label, style: cfUI(size: 14, weight: FontWeight.w600, color: t.onAccent)),
        ]),
      ),
    );
  }
}

class _GhostFull extends StatelessWidget {
  final IconData icon;
  final String label;
  const _GhostFull({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return GestureDetector(
      child: Container(
        decoration: BoxDecoration(color: t.surface, border: Border.all(color: t.border2), borderRadius: BorderRadius.circular(rBtn)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 18, color: t.text2), const SizedBox(width: 8),
          Text(label, style: cfUI(size: 14, weight: FontWeight.w600, color: t.text)),
        ]),
      ),
    );
  }
}

class _PhoneSection extends StatelessWidget {
  final String title, titleEn;
  final String? linkLabel;
  final VoidCallback? onLink;
  final Widget child;
  const _PhoneSection({required this.title, required this.titleEn, this.linkLabel, this.onLink, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 11),
        child: Row(children: [
          Text(title, style: cfUI(size: 15, weight: FontWeight.w700, color: t.text)),
          const SizedBox(width: 9),
          Text(titleEn.toUpperCase(), style: cfMono(size: 10.5, weight: FontWeight.w500, color: t.text3)),
          const Spacer(),
          if (linkLabel != null)
            GestureDetector(onTap: onLink, child: Row(children: [
              Text(linkLabel!, style: cfUI(size: 12.5, weight: FontWeight.w600, color: t.text3)),
              Icon(Icons.chevron_right_rounded, size: 15, color: t.text3),
            ])),
        ]),
      ),
      child,
    ]);
  }
}

class _PhoneTabBar extends StatelessWidget {
  final List<(IconData, String)> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTap;
  const _PhoneTabBar({required this.tabs, required this.selectedIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      height: 84,
      decoration: BoxDecoration(color: t.surface.withOpacity(0.86), border: Border(top: BorderSide(color: t.border))),
      child: Row(children: [
        for (int i = 0; i < tabs.length; i++)
          Expanded(child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap(i),
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(tabs[i].$1, size: 23, color: i == selectedIndex ? t.accent : t.text3),
                const SizedBox(height: 4),
                Text(tabs[i].$2, style: cfUI(size: 10.5, weight: FontWeight.w600, color: i == selectedIndex ? t.accent : t.text3)),
              ]),
            ),
          )),
      ]),
    );
  }
}
```

- [ ] **Step 3: 运行全量测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test
```

Expected: All PASSED

- [ ] **Step 4: Commit**

```bash
cd /Users/yanwenjie/private_projects/clipflow
git add app/lib/ui/screens/home_screen.dart
git commit -m "feat(app): add adaptive home screen (desktop rail + phone tab layout)"
```

---

### Task 7: main.dart + 桌面初始化

**Files:**
- Create: `app/lib/main.dart`

- [ ] **Step 1: 替换 `app/lib/main.dart`**

```dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'core/theme/cf_theme.dart';
import 'ui/screens/home_screen.dart';
import 'ui/widgets/cf_widgets.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(size: Size(1280, 800), minimumSize: Size(900, 600), center: true, title: 'ClipFlow'),
      () async { await windowManager.show(); await windowManager.focus(); },
    );
  }

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark,
  ));

  runApp(const ClipFlowApp());
}

class ClipFlowApp extends StatefulWidget {
  const ClipFlowApp({super.key});

  @override
  State<ClipFlowApp> createState() => _ClipFlowAppState();
}

class _ClipFlowAppState extends State<ClipFlowApp> {
  final _appState = AppState();

  @override
  void initState() { super.initState(); _appState.addListener(() => setState(() {})); }

  @override
  void dispose() { _appState.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final cf = _appState.theme;
    return CfInheritedTheme(
      data: cf,
      child: MaterialApp(
        title: 'ClipFlow',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme(
            brightness: cf.isDark ? Brightness.dark : Brightness.light,
            primary: cf.accent, onPrimary: cf.onAccent,
            secondary: cf.accent, onSecondary: cf.onAccent,
            surface: cf.surface, onSurface: cf.text,
            error: const Color(0xFFE11D48), onError: Colors.white,
          ),
          scaffoldBackgroundColor: cf.bg,
          snackBarTheme: SnackBarThemeData(
            backgroundColor: cf.text,
            contentTextStyle: cfUI(color: cf.bg),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rPill)),
            behavior: SnackBarBehavior.floating,
          ),
        ),
        builder: (context, child) => _AppShell(appState: _appState, child: child!),
        home: const Scaffold(body: HomeScreen()),
      ),
    );
  }
}

class _AppShell extends StatelessWidget {
  final AppState appState;
  final Widget child;
  const _AppShell({required this.appState, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    if (!isDesktop) return child;
    return Stack(children: [
      Positioned.fill(child: Container(color: t.stage, child: child)),
      Positioned(top: 18, left: 0, right: 0,
          child: Center(child: _FloatingToolbar(appState: appState))),
    ]);
  }
}

class _FloatingToolbar extends StatelessWidget {
  final AppState appState;
  const _FloatingToolbar({required this.appState});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      decoration: BoxDecoration(
        color: t.surface, border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(rPill),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.16), blurRadius: 28, offset: const Offset(0, 8))],
      ),
      padding: const EdgeInsets.fromLTRB(18, 7, 8, 7),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Container(width: 20, height: 20,
              decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(5)),
              child: const Icon(Icons.content_copy_rounded, size: 12, color: Colors.white)),
          const SizedBox(width: 9),
          Text('ClipFlow', style: cfUI(size: 14, weight: FontWeight.w600, color: t.text, letterSpacing: -0.01)),
        ]),
        _Sep(),
        Text('主屏 · 概览', style: cfUI(size: 12.5, weight: FontWeight.w500, color: t.text3)),
        _Sep(),
        Container(
          decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(rPill)),
          padding: const EdgeInsets.all(3),
          child: Row(children: [
            _ThemeBtn(label: '浅色', icon: Icons.wb_sunny_outlined, isActive: !appState.isDark, onTap: () => appState.setTheme(false)),
            _ThemeBtn(label: '深色', icon: Icons.nightlight_outlined, isActive: appState.isDark, onTap: () => appState.setTheme(true)),
          ]),
        ),
        _Sep(),
        Row(children: kAccents.entries.map((e) {
          final isOn = appState.accentName == e.key;
          return GestureDetector(
            onTap: () => appState.setAccent(e.key),
            child: Container(
              width: 17, height: 17, margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(color: e.value, shape: BoxShape.circle,
                  boxShadow: isOn
                      ? [BoxShadow(color: t.surface, spreadRadius: 2), BoxShadow(color: e.value, spreadRadius: 3.5)]
                      : null),
            ),
          );
        }).toList()),
      ]),
    );
  }
}

class _Sep extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 14), color: t.border);
  }
}

class _ThemeBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;
  const _ThemeBtn({required this.label, required this.icon, required this.isActive, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? (t.isDark ? t.accent : t.surface) : Colors.transparent,
          borderRadius: BorderRadius.circular(rPill),
          boxShadow: isActive && !t.isDark
              ? [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 2, offset: const Offset(0, 1))] : null,
        ),
        child: Row(children: [
          Icon(icon, size: 15, color: isActive ? (t.isDark ? t.onAccent : t.text) : t.text3),
          const SizedBox(width: 6),
          Text(label, style: cfUI(size: 12.5, weight: FontWeight.w600,
              color: isActive ? (t.isDark ? t.onAccent : t.text) : t.text3)),
        ]),
      ),
    );
  }
}
```

- [ ] **Step 2: 运行全量测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test
```

Expected: All PASSED

- [ ] **Step 3: flutter analyze**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze
```

Expected: No errors

- [ ] **Step 4: Commit**

```bash
cd /Users/yanwenjie/private_projects/clipflow
git add app/lib/main.dart
git commit -m "feat(app): add main entry with window_manager init and floating toolbar"
```

---

### Task 8: macOS 运行验证

- [ ] **Step 1: 全量测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test
```

Expected: All PASSED

- [ ] **Step 2: 启动 macOS**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter run -d macos
```

Expected（目视验证）:
- 窗口 1280×800 打开
- 顶部悬浮工具栏：ClipFlow logo + 浅/深色切换 + 6 个 accent 色点
- 左侧 84px Rail：Logo + 5 个导航项（概览选中，左侧 accent 条）+ 在线绿点 + 头像
- 右侧：Hero "All in sync" + 绿圆点 + FlowRailCard 动画 + StatsGrid + Bento Grid
- 浅/深色切换：200ms 过渡生效
- 切换 accent 色：立即生效
- 点击 clip 行：SnackBar "已复制到剪贴板"

- [ ] **Step 3: 验收清单**

```
- [ ] flutter test 全绿（theme_test + widgets_test）
- [ ] flutter analyze 无 error
- [ ] macOS 窗口正常，1280×800
- [ ] 桌面布局：Rail + 内容区 + 顶部悬浮工具栏
- [ ] 手机布局（窗口宽度 < 900px）：竖向滚动 + 底部 Tab Bar
- [ ] 浅/深色 + accent 色切换正常
- [ ] 字体正确（无需网络访问 gstatic）
- [ ] 所有动效运行正常
```
