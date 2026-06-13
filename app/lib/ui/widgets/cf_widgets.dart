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
        Flexible(fit: FlexFit.loose, child: _FlowNode(icon: Icons.laptop_mac_outlined, name: 'MacBook', subtitle: widget.compact ? '此设备' : '此设备 · macOS', isSelf: true)),
        const SizedBox(width: 12),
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
        const SizedBox(width: 12),
        Flexible(child: Wrap(spacing: 8, children: [
          _PeerChip(icon: Icons.phone_iphone_outlined,  label: widget.compact ? null : 'iPhone',    online: true),
          _PeerChip(icon: Icons.desktop_mac_outlined,   label: widget.compact ? null : 'Office-PC', online: true),
          _PeerChip(icon: Icons.tablet_mac_outlined,    label: widget.compact ? null : 'iPad',      online: false),
        ])),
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
      Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: cfUI(size: 14, weight: FontWeight.w600, color: t.text)),
        Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: cfUI(size: 11.5, weight: FontWeight.w500, color: isSelf ? t.accentText : t.text3)),
      ])),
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
          Flexible(child: Text(value, style: cfMono(size: compact ? 23 : 30, weight: FontWeight.w500, color: t.text))),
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
                    Flexible(child: Text(widget.clip.source, maxLines: 1, overflow: TextOverflow.ellipsis, style: cfUI(size: 11.5, weight: FontWeight.w500, color: t.text3))),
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
  /// 若不为 null，展示真实发现的设备；否则展示 kDevices 示例数据。
  final List<DeviceInfo>? liveDevices;
  const DevicesPanel({super.key, this.liveDevices});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final devices = liveDevices ?? kDevices;
    final onlineCount = devices.where((d) => d.online).length;
    return Container(
      decoration: cardDecoration(t),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PanelHeader(
          title: '设备',
          titleEn: 'Devices',
          count: '$onlineCount / ${devices.length}',
          linkLabel: '管理',
          onLink: () {},
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
          child: Column(
            children: devices.map((d) => _DeviceRow(device: d)).toList(),
          ),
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
