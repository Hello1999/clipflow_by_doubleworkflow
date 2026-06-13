import 'package:flutter/material.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/account/account_state.dart';

class LoginScreen extends StatefulWidget {
  final AccountState accountState;
  const LoginScreen({super.key, required this.accountState});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isRegister = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isRegister) {
      await widget.accountState.register(_emailCtrl.text.trim(), _passCtrl.text);
    } else {
      await widget.accountState.login(_emailCtrl.text.trim(), _passCtrl.text);
    }
    if (!mounted) return;
    if (widget.accountState.loginState == LoginState.loggedIn) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return ListenableBuilder(
      listenable: widget.accountState,
      builder: (ctx, _) {
        final isLoading =
            widget.accountState.loginState == LoginState.loggingIn;
        return Scaffold(
          backgroundColor: t.bg,
          appBar: AppBar(
            backgroundColor: t.surface,
            elevation: 0,
            title: Text(_isRegister ? '注册账号' : '登录',
                style: cfUI(size: 16, weight: FontWeight.w600, color: t.text)),
            leading: IconButton(
              icon: Icon(Icons.close, color: t.text2),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: '邮箱',
                    labelStyle: cfUI(color: t.text3),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  style: cfUI(color: t.text),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: '密码',
                    labelStyle: cfUI(color: t.text3),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  style: cfUI(color: t.text),
                ),
                const SizedBox(height: 8),
                if (widget.accountState.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(widget.accountState.errorMessage!,
                        style: cfUI(size: 12, color: const Color(0xFFE11D48))),
                  ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: t.accent,
                    foregroundColor: t.onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(_isRegister ? '注册' : '登录',
                          style: cfUI(
                              size: 14,
                              weight: FontWeight.w600,
                              color: t.onAccent)),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () =>
                      setState(() => _isRegister = !_isRegister),
                  child: Text(
                    _isRegister ? '已有账号？登录' : '没有账号？注册',
                    style: cfUI(size: 13, color: t.accent),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child:
                      Text('跳过', style: cfUI(size: 13, color: t.text3)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
