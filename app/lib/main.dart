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
      const WindowOptions(size: Size(1280, 800), minimumSize: Size(375, 600), center: true, title: 'ClipFlow'),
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
      builder: (context, child) => _AppShell(child: child!),
      home: const Scaffold(body: HomeScreen()),
    );

    Widget tree = CfInheritedTheme(data: cf, child: app);
    tree = InheritedAppState(appState: _appState, child: tree);
    if (_lanState != null) {
      tree = InheritedLan(state: _lanState!, child: tree);
    }
    return tree;
  }
}

class _AppShell extends StatelessWidget {
  final Widget child;
  const _AppShell({required this.child});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    if (!isDesktop) return child;
    return Stack(children: [
      Positioned.fill(child: Container(color: t.stage, child: child)),
      Positioned(top: 18, left: 0, right: 0,
          child: const Center(child: _FloatingToolbar())),
    ]);
  }
}

class _FloatingToolbar extends StatelessWidget {
  const _FloatingToolbar();

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      decoration: BoxDecoration(
        color: t.surface, border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(rPill),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 28, offset: const Offset(0, 8))],
      ),
      padding: const EdgeInsets.fromLTRB(18, 7, 18, 7),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 20, height: 20,
            decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(5)),
            child: const Icon(Icons.content_copy_rounded, size: 12, color: Colors.white)),
        const SizedBox(width: 9),
        Text('ClipFlow', style: cfUI(size: 14, weight: FontWeight.w600, color: t.text, letterSpacing: -0.01)),
        _Sep(),
        Text('主屏 · 概览', style: cfUI(size: 12.5, weight: FontWeight.w500, color: t.text3)),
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

