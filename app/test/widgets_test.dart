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
      expect(find.textContaining('github.com'), findsWidgets);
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
