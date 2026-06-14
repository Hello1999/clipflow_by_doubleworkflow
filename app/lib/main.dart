import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'package:local_notifier/local_notifier.dart';
import 'core/theme/cf_theme.dart';
import 'core/device/device_identity.dart';
import 'core/lan/lan_peer_registry.dart';
import 'core/clipboard/clipboard_service.dart';
import 'core/sync/sync_orchestrator.dart';
import 'core/relay/relay_client.dart';
import 'core/account/account_service.dart';
import 'core/account/account_state.dart';
import 'core/settings/settings_service.dart';
import 'core/sync/lan_state.dart';
import 'ui/screens/home_screen.dart';
import 'package:http/http.dart' as http;
import 'core/crypto/escrow_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/pairing/pairing_key_store.dart';
import 'core/pairing/pairing_service.dart';
import 'core/pairing/pairing_state.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await localNotifier.setup(appName: 'ClipFlow');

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
  LanState? _lanState;
  AccountState? _accountState;
  SettingsService? _settingsService;
  DeviceIdentity? _identity;

  @override
  void initState() {
    super.initState();
    _appState.addListener(() => setState(() {}));
    _initLan();
  }

  Future<void> _initLan() async {
    _identity = await DeviceIdentity.load();
    _settingsService = SettingsService();
    final accountService = AccountService(settings: _settingsService!);
    final escrowService = EscrowService(
      settings: _settingsService!,
      httpClient: http.Client(),
    );
    _accountState = await AccountState.load(
      service: accountService,
      settings: _settingsService!,
      escrow: escrowService,
      secureStorage: FlutterSecureStorageAdapter(),
      deviceId: _identity!.id,
      deviceName: _identity!.name,
      platform: _identity!.platform,
    );

    final prefs = await SharedPreferences.getInstance();
    final pairingKeyStore = PairingKeyStore(
      secureStorage: FlutterSecureStorageAdapter(),
      prefs: prefs,
    );
    await pairingKeyStore.init();
    final pairingState = PairingState(pairedDevices: pairingKeyStore.pairedDevices);
    final sharedHttpClient = http.Client();
    final pairingService = PairingService(
      keyStore: pairingKeyStore,
      httpClient: sharedHttpClient,
      identity: _identity!,
    );
    pairingService.pairingState = pairingState;

    final registry = LanPeerRegistry();
    final clipboard = ClipboardService();
    final relay = _buildRelay(await _settingsService!.getServerUrl());

    final orchestrator = SyncOrchestrator(
      identity: _identity!,
      registry: registry,
      clipboard: clipboard,
      accountState: _accountState!,
      relay: relay,
      pairingKeyStore: pairingKeyStore,
      pairingService: pairingService,
      pairingState: pairingState,
      httpClient: sharedHttpClient,
    );
    final lan = LanState(
      orchestrator: orchestrator,
      registry: registry,
      accountState: _accountState!,
      settingsService: _settingsService!,
      pairingState: pairingState,
      pairingService: pairingService,
      relay: relay,
    );

    _accountState!.addListener(_onAccountChanged);
    _settingsService!.addListener(_onAccountChanged);
    lan.addListener(() => setState(() {}));
    setState(() => _lanState = lan);
    await lan.start();
  }

  RelayClient? _buildRelay(String serverUrl) {
    final token = _accountState?.token;
    if (token == null) return null;
    final wsBase = serverUrl.replaceFirst('http', 'ws');
    return RelayClient(ownDeviceId: _identity!.id, token: token, wsBase: wsBase);
  }

  Future<void> _onAccountChanged() async {
    if (_lanState == null || _identity == null || _settingsService == null) return;
    final serverUrl = await _settingsService!.getServerUrl();
    await _lanState!.swapRelay(_buildRelay(serverUrl));
  }

  @override
  void dispose() {
    _accountState?.removeListener(_onAccountChanged);
    _settingsService?.removeListener(_onAccountChanged);
    _lanState?.stop();
    _lanState?.dispose();
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cf = _appState.theme;
    final app = MaterialApp(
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
    );

    Widget tree = CfInheritedTheme(data: cf, child: app);
    if (_lanState != null) {
      tree = InheritedLan(state: _lanState!, child: tree);
    }
    return tree;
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
