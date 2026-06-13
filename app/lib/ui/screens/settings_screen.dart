import 'package:flutter/material.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/account/account_state.dart';
import '../../core/account/account_service.dart';
import '../../core/settings/settings_service.dart';
import 'devices_screen.dart';

class SettingsScreen extends StatefulWidget {
  final AccountState accountState;
  final SettingsService settingsService;
  final String currentDeviceId;

  const SettingsScreen({
    super.key,
    required this.accountState,
    required this.settingsService,
    required this.currentDeviceId,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController();
    _loadUrl();
  }

  Future<void> _loadUrl() async {
    final url = await widget.settingsService.getServerUrl();
    if (mounted) _urlCtrl.text = url;
  }

  Future<void> _saveUrl() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) return;
    setState(() => _saving = true);
    await widget.settingsService.saveServerUrl(url);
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
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.surface,
        elevation: 0,
        title: Text('设置',
            style: cfUI(size: 16, weight: FontWeight.w600, color: t.text)),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: t.text2),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Server URL',
                style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
            const SizedBox(height: 8),
            TextField(
              controller: _urlCtrl,
              decoration: InputDecoration(
                hintText: 'http://localhost:8080',
                hintStyle: cfUI(color: t.text3),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              style: cfUI(color: t.text),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _saving ? null : _saveUrl,
              style: ElevatedButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: t.onAccent,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(_saving ? '保存中...' : '保存',
                  style: cfUI(
                      size: 14, weight: FontWeight.w600, color: t.onAccent)),
            ),
            const SizedBox(height: 32),
            ListenableBuilder(
              listenable: widget.accountState,
              builder: (_, __) {
                if (widget.accountState.loginState != LoginState.loggedIn) {
                  return const SizedBox.shrink();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('管理设备', style: cfUI(color: t.text)),
                      trailing: Icon(Icons.arrow_forward_ios,
                          size: 14, color: t.text3),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DevicesScreen(
                            accountState: widget.accountState,
                            accountService:
                                AccountService(settings: widget.settingsService),
                            currentDeviceId: widget.currentDeviceId,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () async {
                        await widget.accountState.logout();
                        if (context.mounted) Navigator.of(context).pop();
                      },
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
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
