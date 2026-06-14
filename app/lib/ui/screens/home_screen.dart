import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:local_notifier/local_notifier.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/models/ui_models.dart';
import '../../core/sync/lan_state.dart';
import '../../core/lan/lan_peer.dart';
import '../../core/file/file_transfer_service.dart';
import '../widgets/cf_widgets.dart';
import 'login_screen.dart';
import 'devices_screen.dart';
import 'feed_screen.dart';
import 'transfers_screen.dart';
import '../../core/account/account_service.dart' show AccountService;
import '../../core/pairing/pairing_models.dart';
import '../../core/pairing/pairing_state.dart';
import '../../core/pairing/pairing_service.dart';

DeviceType _platformToDeviceType(String platform) => switch (platform) {
  'macos' => DeviceType.laptop,
  'ios' => DeviceType.phone,
  'android' => DeviceType.phone,
  'windows' || 'linux' => DeviceType.desktop,
  _ => DeviceType.laptop,
};

DeviceInfo _peerToDeviceInfo(LanPeer peer) => DeviceInfo(
  name: peer.name,
  type: _platformToDeviceType(peer.platform),
  subtitle: '${peer.platform} · LAN 直连',
  online: peer.isOnline,
);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription<String>? _noticeSub;
  StreamSubscription<FileTransfer>? _transferSub;
  final _shownDialogIds = <String>{};
  PairingState? _watchedPairingState;
  bool _pairingDialogShowing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _noticeSub?.cancel();
    _transferSub?.cancel();
    final lan = context.lanState;
    if (lan != null) {
      _noticeSub = lan.notices.listen((msg) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(msg)));
        }
      });
      _transferSub = lan.orchestrator.fileTransfer.transfers.listen(_onTransfer);
      _watchedPairingState?.removeListener(_onPairingStateChanged);
      _watchedPairingState = lan.pairingState;
      _watchedPairingState!.addListener(_onPairingStateChanged);
      lan.pairingService.onEmojiReady ??= (emoji) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          showDialog(
            context: context,
            builder: (_) => _EmojiConfirmDialog(emoji: emoji),
          );
        });
      };
    }
  }

  @override
  void dispose() {
    _noticeSub?.cancel();
    _transferSub?.cancel();
    _watchedPairingState?.removeListener(_onPairingStateChanged);
    super.dispose();
  }

  void _onTransfer(FileTransfer t) {
    if (!t.isOutgoing && t.status == TransferStatus.pending) {
      if (_shownDialogIds.contains(t.transferId)) return;
      _shownDialogIds.add(t.transferId);
      if (mounted) {
        _showIncomingDialog(t);
      } else {
        _sendBackgroundNotification(t);
      }
    }
  }

  void _showIncomingDialog(FileTransfer t) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text('${t.peerName} 想发送文件'),
        content: Text('${t.fileName}（${_formatSize(t.fileSize)}）'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.lanState?.orchestrator.fileTransfer.reject(t.transferId);
            },
            child: const Text('拒绝'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.lanState?.orchestrator.fileTransfer.accept(t.transferId);
            },
            child: const Text('接受'),
          ),
        ],
      ),
    );
  }

  void _sendBackgroundNotification(FileTransfer t) {
    final notification = LocalNotification(
      title: 'ClipFlow：收到文件传输请求',
      body: '${t.peerName} 想发送 ${t.fileName}，打开 App 确认',
    );
    notification.show();
  }

  Future<void> _pickAndSend() async {
    final lan = context.lanState;
    if (lan == null) return;
    final online = lan.peers.where((p) => p.isOnline).toList();
    if (online.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('没有在线设备')),
      );
      return;
    }

    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.single.path == null) return;
    final file = File(result.files.single.path!);

    if (!mounted) return;

    final target = await showDialog<LanPeer>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('选择目标设备'),
        children: online.map((p) => SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, p),
          child: Text('${p.name} (${p.platform})'),
        )).toList(),
      ),
    );
    if (target == null) return;

    await lan.orchestrator.fileTransfer.sendFile(file, target);
  }

  void _onPairingStateChanged() {
    final requests = _watchedPairingState?.pendingRequests ?? [];
    if (requests.isEmpty) return;
    final req = requests.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_pairingDialogShowing) return; // guard against duplicate dialogs
      _pairingDialogShowing = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => _IncomingPairDialog(
          request: req,
          onAccept: () async {
            final lan = context.lanState;
            if (lan == null) return;
            try {
              final emoji = await lan.pairingService.acceptPairing(req);
              if (!mounted) return;
              showDialog(
                context: context,
                builder: (_) => _EmojiConfirmDialog(emoji: emoji),
              );
            } catch (_) {
              if (!mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('配对失败，请重试')));
            }
          },
          onReject: () {
            context.lanState?.pairingService.rejectPairing(req);
          },
        ),
      ).whenComplete(() {
        if (mounted) setState(() => _pairingDialogShowing = false);
      });
    });
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery.of(context).size.width >= 900
        ? _DesktopHome(onSendFile: _pickAndSend)
        : _PhoneHome(onSendFile: _pickAndSend);
  }
}

// ─── Desktop ──────────────────────────────────────────────────

class _DesktopHome extends StatefulWidget {
  final VoidCallback? onSendFile;
  const _DesktopHome({this.onSendFile});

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
          Builder(builder: (ctx) {
            final lan = ctx.lanState;
            final hasLan = (lan?.peers ?? []).any((p) => p.isOnline);
            final hasCloud = lan?.relayStatus == RelayStatus.connected;
            final isOnline = hasLan || hasCloud;
            final label = hasLan && hasCloud
                ? 'LAN+Cloud'
                : hasLan
                    ? 'LAN'
                    : hasCloud
                        ? 'Cloud'
                        : '离线';
            return Column(children: [
              OnlineDot(online: isOnline, size: 7),
              const SizedBox(height: 5),
              Text(isOnline ? '在线' : '离线',
                  style: cfUI(size: 11, weight: FontWeight.w600, color: t.text2)),
              Text(label, style: cfUI(size: 10, color: t.text3)),
            ]);
          }),
          const SizedBox(height: 10),
          Builder(builder: (ctx) {
            final lan = ctx.lanState;
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: () => setState(() => _navIndex = 4),
                  child: Icon(Icons.settings_outlined,
                      size: 18, color: t.text3),
                ),
                const SizedBox(width: 14),
                GestureDetector(
                  onTap: lan == null || lan.isLoggedIn
                      ? null
                      : () => Navigator.of(ctx).push(MaterialPageRoute(
                            builder: (_) =>
                                LoginScreen(accountState: lan.accountState),
                          )),
                  child: Stack(clipBehavior: Clip.none, children: [
                    Icon(Icons.person_outline,
                        size: 18,
                        color: lan != null && lan.isLoggedIn
                            ? t.accent
                            : t.text3),
                    if (lan != null && !lan.isLoggedIn)
                      Positioned(
                        right: -3,
                        top: -3,
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: Color(0xFFE11D48),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ]),
                ),
              ],
            );
          }),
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
      Expanded(
        child: Container(
          color: t.bg,
          child: IndexedStack(
            index: _navIndex,
            children: [
              _DesktopContent(
                onSendFile: widget.onSendFile,
                onNavToFeed: () => setState(() => _navIndex = 1),
                onNavToDevices: () => setState(() => _navIndex = 2),
                onNavToTransfers: () => setState(() => _navIndex = 3),
              ),
              const FeedPage(),
              const _DevicesTabContent(),
              const TransfersPage(),
              const _SettingsTabContent(),
            ],
          ),
        ),
      ),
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
  final VoidCallback? onSendFile;
  final VoidCallback? onNavToFeed;
  final VoidCallback? onNavToDevices;
  final VoidCallback? onNavToTransfers;
  const _DesktopContent({this.onSendFile, this.onNavToFeed, this.onNavToDevices, this.onNavToTransfers});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(44, 34, 44, 46),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _DesktopHero(onSendFile: onSendFile, onNavToDevices: onNavToDevices),
            const SizedBox(height: 22),
            const FlowRailCard(),
            const SizedBox(height: 22),
            const StatsGrid(),
            const SizedBox(height: 13),
            _BentoGrid(onNavToFeed: onNavToFeed, onNavToDevices: onNavToDevices, onNavToTransfers: onNavToTransfers),
          ]),
        ),
      ),
    );
  }
}

class _DesktopHero extends StatelessWidget {
  final VoidCallback? onSendFile;
  final VoidCallback? onNavToDevices;
  const _DesktopHero({this.onSendFile, this.onNavToDevices});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final lan = context.lanState;
    final now = DateTime.now();
    final days = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    final timeStr = '${days[now.weekday % 7]} · ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final peerCount = lan?.peers.length ?? 0;
    final onlineCount = lan?.peers.where((p) => p.isOnline).length ?? 0;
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
          TextSpan(text: '$peerCount 台设备已配对，$onlineCount 台在线。', style: cfUI(size: 15.5, weight: FontWeight.w600, color: t.text, height: 1.55)),
          const TextSpan(text: '剪贴板正在跨设备实时流动，全程端到端加密。'),
        ])),
      ])),
      const SizedBox(width: 24),
      Wrap(spacing: 9, children: [
        AccentButton(icon: Icons.add_rounded, label: '捕获剪贴板', onTap: () => lan?.orchestrator.clipboard.poll()),
        GhostButton(icon: Icons.swap_vert_rounded, label: '发送文件', onTap: onSendFile ?? () {}),
        GhostButton(icon: Icons.devices_rounded, label: '配对设备', onTap: onNavToDevices ?? () {}),
      ]),
    ]);
  }
}

class _BentoGrid extends StatelessWidget {
  final VoidCallback? onNavToFeed;
  final VoidCallback? onNavToDevices;
  final VoidCallback? onNavToTransfers;
  const _BentoGrid({this.onNavToFeed, this.onNavToDevices, this.onNavToTransfers});

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(flex: 142, child: RecentPanel(onFeed: onNavToFeed)),
      const SizedBox(width: 13),
      Expanded(flex: 100, child: Column(children: [
        Builder(builder: (context) {
          final liveDevices = context.lanState?.peers.map(_peerToDeviceInfo).toList();
          return DevicesPanel(liveDevices: liveDevices, onManage: onNavToDevices);
        }),
        const SizedBox(height: 13),
        TransferPanel(onAll: onNavToTransfers),
      ])),
    ]);
  }
}

// ─── Phone ────────────────────────────────────────────────────

class _PhoneHome extends StatefulWidget {
  final VoidCallback? onSendFile;
  const _PhoneHome({this.onSendFile});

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
    return SafeArea(
      bottom: false,
      child: Stack(children: [
      Positioned.fill(child: IndexedStack(
        index: _tabIndex,
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _PhoneHero(), const SizedBox(height: 18),
              _PhoneActions(onSendFile: widget.onSendFile, onNavToDevices: () => setState(() => _tabIndex = 2)), const SizedBox(height: 18),
              const FlowRailCard(compact: true), const SizedBox(height: 14),
              const StatsGrid(compact: true), const SizedBox(height: 22),
              _PhoneSection(
                title: '最近', titleEn: 'Recent', linkLabel: 'Feed',
                onLink: () => setState(() => _tabIndex = 1),
                child: const RecentPanel()),
              const SizedBox(height: 22),
              _PhoneSection(
                title: '设备', titleEn: 'Devices', linkLabel: '管理',
                onLink: () => setState(() => _tabIndex = 2),
                child: Builder(builder: (context) {
                  final liveDevices = context.lanState?.peers.map(_peerToDeviceInfo).toList();
                  return DevicesPanel(liveDevices: liveDevices);
                })),
              const SizedBox(height: 22),
              _PhoneSection(
                title: '传输', titleEn: 'Transfers', linkLabel: '全部',
                onLink: () => setState(() => _tabIndex = 3),
                child: const TransferPanel()),
              const SizedBox(height: 22),
            ]),
          ),
          const FeedPage(),
          const _DevicesTabContent(),
          const TransfersPage(),
          const _SettingsTabContent(),
        ],
      )),
      Positioned(left: 0, right: 0, bottom: 0,
          child: _PhoneTabBar(tabs: _tabs, selectedIndex: _tabIndex, onTap: (i) => setState(() => _tabIndex = i))),
    ]));
  }
}

class _PhoneHero extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final lan = context.lanState;
    final now = DateTime.now();
    final days = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    final timeStr = '${days[now.weekday % 7]} · ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final peerCount = lan?.peers.length ?? 0;
    final onlineCount = lan?.peers.where((p) => p.isOnline).length ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(timeStr, style: cfMono(size: 12, weight: FontWeight.w500, color: t.text3, letterSpacing: 0.04)),
          const SizedBox(width: 9),
          Container(width: 3, height: 3, decoration: BoxDecoration(color: t.border2, shape: BoxShape.circle)),
          const SizedBox(width: 9),
          OnlineDot(online: true, size: 6), const SizedBox(width: 6),
          Text('同步中', style: cfUI(size: 12, weight: FontWeight.w500, color: t.accentText)),
        ]),
        const SizedBox(height: 11),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Flexible(child: Text('All in sync', style: cfUI(size: 34, weight: FontWeight.w700, color: t.text, letterSpacing: -0.035, height: 1.02))),
          const SizedBox(width: 11),
          Container(width: 11, height: 11, margin: const EdgeInsets.only(bottom: 5),
              decoration: BoxDecoration(color: t.green, shape: BoxShape.circle)),
        ]),
        const SizedBox(height: 11),
        RichText(text: TextSpan(style: cfUI(size: 14, height: 1.55, color: t.text2), children: [
          TextSpan(text: '$peerCount 台设备已配对，$onlineCount 台在线。', style: cfUI(size: 14, weight: FontWeight.w600, color: t.text, height: 1.55)),
          const TextSpan(text: '内容跨设备实时流动。'),
        ])),
      ]),
    );
  }
}

class _PhoneActions extends StatelessWidget {
  final VoidCallback? onSendFile;
  final VoidCallback? onNavToDevices;
  const _PhoneActions({this.onSendFile, this.onNavToDevices});

  @override
  Widget build(BuildContext context) {
    final lan = context.lanState;
    return Row(children: [
      Expanded(child: SizedBox(height: 44, child: _AccentFull(icon: Icons.add_rounded, label: '捕获', onTap: () => lan?.orchestrator.clipboard.poll()))),
      const SizedBox(width: 9),
      Expanded(child: SizedBox(height: 44, child: _GhostFull(icon: Icons.swap_vert_rounded, label: '发送文件', onTap: onSendFile))),
      const SizedBox(width: 9),
      SquareIconButton(icon: Icons.devices_rounded, onTap: onNavToDevices ?? () {}),
    ]);
  }
}

class _AccentFull extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _AccentFull({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(rBtn),
            boxShadow: [BoxShadow(color: t.accentPress.withValues(alpha: 0.3), blurRadius: 2, offset: const Offset(0, 1))]),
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
  final VoidCallback? onTap;
  const _GhostFull({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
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

// ─── 设备 Tab ─────────────────────────────────────────────────

class _DevicesTabContent extends StatelessWidget {
  const _DevicesTabContent();

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final lan = context.lanState;
    if (lan == null) return const SizedBox.shrink();
    final pairedIds = lan.pairingState.pairedDevices.map((d) => d.deviceId).toSet();
    final peers = lan.peers;
    final pairedPeers = peers.where((p) => pairedIds.contains(p.deviceId)).toList();
    final unpairedPeers = peers.where((p) => !pairedIds.contains(p.deviceId)).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 80),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('已配对设备', style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
        const SizedBox(height: 12),
        if (pairedPeers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(child: Text('暂无已配对的在线设备', style: cfUI(size: 13, color: t.text3))),
          )
        else
          for (final peer in pairedPeers) _PeerRow(peer: peer, isPaired: true),
        if (unpairedPeers.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('附近设备', style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
          const SizedBox(height: 12),
          for (final peer in unpairedPeers)
            _UnpairedPeerRow(peer: peer, pairingService: lan.pairingService),
        ],
        if (lan.isLoggedIn) ...[
          const SizedBox(height: 24),
          Container(
            decoration: BoxDecoration(
              color: t.surface, border: Border.all(color: t.border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ListTile(
              title: Text('管理已注册设备', style: cfUI(color: t.text)),
              trailing: Icon(Icons.arrow_forward_ios, size: 14, color: t.text3),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => DevicesScreen(
                  accountState: lan.accountState,
                  accountService: AccountService(settings: lan.settingsService),
                  currentDeviceId: lan.ownDeviceId,
                ),
              )),
            ),
          ),
        ],
      ]),
    );
  }
}

class _PeerRow extends StatelessWidget {
  final LanPeer peer;
  final bool isPaired;
  const _PeerRow({required this.peer, this.isPaired = false});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surface, border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        OnlineDot(online: peer.isOnline, size: 7),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(peer.name, style: cfUI(size: 13, weight: FontWeight.w600, color: t.text)),
            Text('${peer.platform} · ${peer.ip}', style: cfUI(size: 11, color: t.text3)),
          ]),
        ),
        if (isPaired)
          Icon(Icons.link_rounded, size: 16, color: t.green),
      ]),
    );
  }
}

class _UnpairedPeerRow extends StatefulWidget {
  final LanPeer peer;
  final PairingService pairingService;
  const _UnpairedPeerRow({required this.peer, required this.pairingService});

  @override
  State<_UnpairedPeerRow> createState() => _UnpairedPeerRowState();
}

class _UnpairedPeerRowState extends State<_UnpairedPeerRow> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surface, border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        OnlineDot(online: widget.peer.isOnline, size: 7),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.peer.name, style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
            Text('${widget.peer.platform} · ${widget.peer.ip}', style: cfUI(size: 11, color: t.text3)),
          ]),
        ),
        if (_loading)
          SizedBox(
            width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: t.accent),
          )
        else
          GhostButton(
            icon: Icons.link_rounded,
            label: '配对',
            onTap: _requestPairing,
          ),
      ]),
    );
  }

  Future<void> _requestPairing() async {
    setState(() => _loading = true);
    try {
      await widget.pairingService.requestPairing(widget.peer).timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('对方未响应，请重试')));
          }
        },
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('无法连接到对方')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

// ─── 设置 Tab ─────────────────────────────────────────────────

class _SettingsTabContent extends StatefulWidget {
  const _SettingsTabContent();

  @override
  State<_SettingsTabContent> createState() => _SettingsTabContentState();
}

class _SettingsTabContentState extends State<_SettingsTabContent> {
  final _urlCtrl = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _loadUrl();
  }

  Future<void> _loadUrl() async {
    final lan = context.lanState;
    if (lan == null || !mounted) return;
    final url = await lan.settingsService.getServerUrl();
    if (mounted) setState(() => _urlCtrl.text = url);
  }

  Future<void> _save() async {
    final lan = context.lanState;
    if (lan == null) return;
    setState(() => _saving = true);
    await lan.settingsService.saveServerUrl(_urlCtrl.text.trim());
    if (mounted) setState(() => _saving = false);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final lan = context.lanState;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 80),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _ThemeColorSection(),
        const SizedBox(height: 32),
        Text('Server URL',
            style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
        const SizedBox(height: 8),
        TextField(
          controller: _urlCtrl,
          decoration: InputDecoration(
            hintText: 'http://localhost:8080',
            hintStyle: cfUI(color: t.text3),
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          style: cfUI(color: t.text),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: t.accent,
            foregroundColor: t.onAccent,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(_saving ? '保存中...' : '保存',
              style:
                  cfUI(size: 14, weight: FontWeight.w600, color: t.onAccent)),
        ),
        if (lan != null && lan.isLoggedIn) ...[
          const SizedBox(height: 32),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('管理设备', style: cfUI(color: t.text)),
            trailing:
                Icon(Icons.arrow_forward_ios, size: 14, color: t.text3),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => DevicesScreen(
                accountState: lan.accountState,
                accountService:
                    AccountService(settings: lan.settingsService),
                currentDeviceId: lan.ownDeviceId,
              ),
            )),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => lan.accountState.logout(),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFE11D48),
              side: const BorderSide(color: Color(0xFFE11D48)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('退出登录',
                style: cfUI(
                    size: 14,
                    weight: FontWeight.w600,
                    color: const Color(0xFFE11D48))),
          ),
        ],
      ]),
    );
  }
}

// ─── 主题/颜色设置 ────────────────────────────────────────────

class _ThemeColorSection extends StatelessWidget {
  const _ThemeColorSection();

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final app = context.appState;
    if (app == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('外观', style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
      const SizedBox(height: 12),
      Container(
        decoration: BoxDecoration(
          color: t.surface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.border),
        ),
        padding: const EdgeInsets.all(3),
        child: Row(children: [
          _ThemeToggleBtn(
            label: '浅色', icon: Icons.wb_sunny_outlined,
            isActive: !app.isDark,
            onTap: () => app.setTheme(false),
          ),
          _ThemeToggleBtn(
            label: '深色', icon: Icons.nightlight_outlined,
            isActive: app.isDark,
            onTap: () => app.setTheme(true),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      Text('主题色', style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
      const SizedBox(height: 12),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: kAccents.entries.map((e) {
          final isOn = app.accentName == e.key;
          return GestureDetector(
            onTap: () => app.setAccent(e.key),
            child: Container(
              width: 28, height: 28,
              decoration: BoxDecoration(
                color: e.value, shape: BoxShape.circle,
                boxShadow: isOn
                    ? [BoxShadow(color: t.surface, spreadRadius: 2), BoxShadow(color: e.value, spreadRadius: 4)]
                    : null,
              ),
              child: isOn ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
            ),
          );
        }).toList(),
      ),
    ]);
  }
}

class _ThemeToggleBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;
  const _ThemeToggleBtn({required this.label, required this.icon, required this.isActive, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? t.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isActive && !t.isDark
                ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                : null,
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 15, color: isActive ? t.text : t.text3),
            const SizedBox(width: 6),
            Text(label, style: cfUI(size: 13, weight: FontWeight.w600, color: isActive ? t.text : t.text3)),
          ]),
        ),
      ),
    );
  }
}

// ─── Phone Tab Bar ────────────────────────────────────────────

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
      decoration: BoxDecoration(color: t.surface.withValues(alpha: 0.86), border: Border(top: BorderSide(color: t.border))),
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

// ─── Pairing Dialogs ──────────────────────────────────────────

IconData _iconForPlatformLocal(String platform) {
  switch (platform) {
    case 'ios': return Icons.phone_iphone_rounded;
    case 'android': return Icons.phone_android_rounded;
    case 'macos': return Icons.laptop_mac_rounded;
    case 'windows': return Icons.desktop_windows_rounded;
    default: return Icons.devices_rounded;
  }
}

class _IncomingPairDialog extends StatelessWidget {
  final PairRequest request;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  const _IncomingPairDialog({required this.request, required this.onAccept, required this.onReject});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return AlertDialog(
      backgroundColor: t.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(children: [
        Icon(_iconForPlatformLocal(request.platform), size: 22, color: t.text2),
        const SizedBox(width: 10),
        Expanded(child: Text('${request.name} 想要连接',
            style: cfUI(size: 15, weight: FontWeight.w600, color: t.text))),
      ]),
      content: Text('${request.ip} · ClipFlow',
          style: cfUI(size: 13, color: t.text3)),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            onReject();
          },
          child: Text('拒绝', style: cfUI(color: const Color(0xFFE11D48))),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            onAccept();
          },
          child: Text('接受', style: cfUI(color: t.accentText, weight: FontWeight.w600)),
        ),
      ],
    );
  }
}

class _EmojiConfirmDialog extends StatelessWidget {
  final List<String> emoji;
  const _EmojiConfirmDialog({required this.emoji});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return AlertDialog(
      backgroundColor: t.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('确认配对', style: cfUI(size: 15, weight: FontWeight.w600, color: t.text)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('请与对方核对以下 emoji 是否一致',
            style: cfUI(size: 13, color: t.text2)),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: emoji.map((e) => Text(e, style: const TextStyle(fontSize: 32))).toList()),
      ]),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('跳过，直接完成', style: cfUI(color: t.text3)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('确认一致', style: cfUI(color: t.accentText, weight: FontWeight.w600)),
        ),
      ],
    );
  }
}
