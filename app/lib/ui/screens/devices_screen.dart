import 'package:flutter/material.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/account/account_service.dart';
import '../../core/account/account_state.dart';

class DevicesScreen extends StatefulWidget {
  final AccountState accountState;
  final AccountService accountService;
  final String currentDeviceId;

  const DevicesScreen({
    super.key,
    required this.accountState,
    required this.accountService,
    required this.currentDeviceId,
  });

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<DeviceInfo>? _devices;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = widget.accountState.token;
    if (token == null) return;
    try {
      final devices = await widget.accountService.listDevices(token);
      if (mounted) setState(() { _devices = devices; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _delete(DeviceInfo device) async {
    final token = widget.accountState.token;
    if (token == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('删除设备'),
        content: Text('确认移除「${device.name}」？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFE11D48)),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.accountService.deleteDevice(token, device.id);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('删除失败：$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.surface,
        elevation: 0,
        title: Text('设备管理',
            style: cfUI(size: 16, weight: FontWeight.w600, color: t.text)),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: t.text2),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _buildBody(t),
    );
  }

  Widget _buildBody(CfThemeData t) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
          child: Text(_error!, style: cfUI(color: const Color(0xFFE11D48))));
    }
    final devices = _devices ?? [];
    if (devices.isEmpty) {
      return Center(child: Text('暂无设备', style: cfUI(color: t.text3)));
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: devices.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: t.border),
      itemBuilder: (_, i) {
        final d = devices[i];
        final isCurrent = d.id == widget.currentDeviceId;
        return ListTile(
          leading: Icon(_platformIcon(d.platform), color: t.text2),
          title: Row(children: [
            Text(d.name, style: cfUI(color: t.text)),
            if (isCurrent) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: t.accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text('本机',
                    style: cfUI(
                        size: 11, weight: FontWeight.w600, color: t.accent)),
              ),
            ],
          ]),
          subtitle: Text(d.platform, style: cfUI(size: 12, color: t.text3)),
          trailing: isCurrent
              ? null
              : IconButton(
                  icon: const Icon(Icons.delete_outline,
                      color: Color(0xFFE11D48)),
                  onPressed: () => _delete(d),
                ),
        );
      },
    );
  }

  IconData _platformIcon(String platform) => switch (platform) {
        'ios' => Icons.phone_iphone,
        'android' => Icons.phone_android,
        'macos' => Icons.laptop_mac,
        'windows' => Icons.desktop_windows,
        'linux' => Icons.computer,
        _ => Icons.devices,
      };
}
