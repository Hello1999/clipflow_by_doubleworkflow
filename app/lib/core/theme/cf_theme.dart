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
    final accentWash = accent.withOpacity(0.13);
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
      ? [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 2, offset: const Offset(0, 1))]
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
  bool updateShouldNotify(CfInheritedTheme old) =>
      old.data.isDark != data.isDark || old.data.accent != data.accent;
}

class InheritedAppState extends InheritedWidget {
  final AppState appState;
  const InheritedAppState({super.key, required this.appState, required super.child});

  static AppState? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<InheritedAppState>()?.appState;

  @override
  bool updateShouldNotify(InheritedAppState old) => old.appState != appState;
}

extension AppStateContext on BuildContext {
  AppState? get appState => InheritedAppState.of(this);
}

// AppState lives here to avoid circular imports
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
