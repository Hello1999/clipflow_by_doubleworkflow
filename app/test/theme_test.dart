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
