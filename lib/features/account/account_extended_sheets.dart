import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';

import '../shared/dinpet_ui.dart';

/// Hộp thoại đăng ký tài khoản khách hàng (`/tai-khoan/dang-ky`).
Future<void> showRegisterSheet(
  BuildContext context, {
  required void Function(String email, String password) onRegistered,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: DinPetPalette.paper,
    builder: (_) => _RegisterSheet(onRegistered: onRegistered),
  );
}

class _RegisterSheet extends StatefulWidget {
  const _RegisterSheet({required this.onRegistered});

  final void Function(String email, String password) onRegistered;

  @override
  State<_RegisterSheet> createState() => _RegisterSheetState();
}

class _RegisterSheetState extends State<_RegisterSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _didAttemptSubmit = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Form(
        key: _formKey,
        autovalidateMode: _didAttemptSubmit
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Đăng ký tài khoản DinPet',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: DinPetPalette.ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Tạo tài khoản khách hàng để lưu lịch spa và đơn hàng.',
                style: TextStyle(fontSize: 13, color: DinPetPalette.muted),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                decoration: dinPetInputDecoration(
                  labelText: 'Họ và tên *',
                  prefixIcon: Icons.person_outline_rounded,
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Nhập họ tên' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: dinPetInputDecoration(
                  labelText: 'Email *',
                  prefixIcon: Icons.mail_outline_rounded,
                ),
                validator: (v) => (v == null || !v.contains('@'))
                    ? 'Email không hợp lệ'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _passCtrl,
                obscureText: _obscurePassword,
                decoration: dinPetInputDecoration(
                  labelText: 'Mật khẩu (tối thiểu 8 ký tự) *',
                  prefixIcon: Icons.lock_outline_rounded,
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
                validator: (v) => (v == null || v.length < 8)
                    ? 'Mật khẩu phải từ 8 ký tự'
                    : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: DinPetPalette.ctaRed,
                    fontSize: 12.5,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          if (!_formKey.currentState!.validate()) {
                            setState(() => _didAttemptSubmit = true);
                            return;
                          }
                          setState(() {
                            _didAttemptSubmit = false;
                            _busy = true;
                            _error = null;
                          });
                          try {
                            await DinPetScope.read(context).register(
                              name: _nameCtrl.text.trim(),
                              email: _emailCtrl.text.trim(),
                              password: _passCtrl.text,
                              staff: false,
                            );
                            if (!context.mounted) return;
                            Navigator.pop(context);
                            widget.onRegistered(
                              _emailCtrl.text.trim(),
                              _passCtrl.text,
                            );
                          } catch (e) {
                            setState(() {
                              _error = e is AppException
                                  ? e.message
                                  : 'Không thể đăng ký.';
                              _busy = false;
                            });
                          }
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: DinPetPalette.ink,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Đăng ký ngay',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hộp thoại xác minh email (`/tai-khoan/xac-minh-email`).
Future<bool> showVerifyEmailDialog(
  BuildContext context, {
  required String email,
}) async {
  var sent = false;
  try {
    await DinPetScope.read(context).requestAuthLink(
      email,
      AuthLinkPurpose.verifyEmail,
      staff: false,
    );
    sent = true;
  } catch (e) {
    if (context.mounted) {
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
    return false;
  }
  if (!context.mounted || !sent) return false;

  final verified = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Xác minh email'),
      content: Text(
        'Đã gửi liên kết xác minh tới $email (hộp thư thử nghiệm/outbox). Mở liên kết trong hộp thư để hoàn tất.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Đóng'),
        ),
      ],
    ),
  );
  return verified ?? false;
}

/// Hộp thoại quên mật khẩu & đặt lại mật khẩu qua token (`/tai-khoan/quen-mat-khau`, `redeemAuthLink`).
Future<void> showForgotPasswordDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _ForgotPasswordDialog(),
  );
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog();

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  final _emailCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  bool _redeemMode = false;
  bool _obscurePassword = true;
  bool _busy = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _tokenCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      if (!_redeemMode) {
        final email = _emailCtrl.text.trim();
        await DinPetScope.read(context).requestAuthLink(
          email,
          AuthLinkPurpose.resetPassword,
          staff: false,
        );
        if (!mounted) return;
        setState(() {
          _redeemMode = true;
          _busy = false;
        });
        showDinPetToast(
          context,
          'Đã gửi token đặt lại mật khẩu tới $email.',
        );
      } else {
        await DinPetScope.read(context).redeemAuthLink(
          _tokenCtrl.text.trim(),
          AuthLinkPurpose.resetPassword,
          password: _newPassCtrl.text,
          staff: false,
        );
        if (!mounted) return;
        Navigator.pop(context);
        showDinPetToast(context, 'Đã đặt lại mật khẩu thành công.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: DinPetPalette.paper,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        _redeemMode ? 'Đặt lại mật khẩu bằng token' : 'Khôi phục mật khẩu',
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: DinPetPalette.ink,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_redeemMode) ...[
              const Text(
                'Nhập email đã xác minh để nhận liên kết/token đặt lại mật khẩu.',
                style: TextStyle(fontSize: 13, color: DinPetPalette.muted),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: dinPetInputDecoration(
                  labelText: 'Email tài khoản',
                  prefixIcon: Icons.mail_outline_rounded,
                ),
              ),
            ] else ...[
              TextField(
                controller: _tokenCtrl,
                decoration: dinPetInputDecoration(
                  labelText: 'Mã token từ email',
                  prefixIcon: Icons.key_rounded,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _newPassCtrl,
                obscureText: _obscurePassword,
                decoration: dinPetInputDecoration(
                  labelText: 'Mật khẩu mới (tối thiểu 8 ký tự)',
                  prefixIcon: Icons.lock_outline_rounded,
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() => _redeemMode = !_redeemMode),
                child: Text(
                  _redeemMode
                      ? '← Gửi lại email'
                      : 'Đã có mã token? Nhập tại đây',
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: DinPetPalette.ink,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          child: Text(
            _busy
                ? 'Đang xử lý...'
                : (_redeemMode ? 'Xác nhận đổi' : 'Gửi yêu cầu'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// Hộp thoại đổi mật khẩu (`/tai-khoan/doi-mat-khau`).
Future<void> showChangePasswordDialog(
  BuildContext context, {
  required String email,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _ChangePasswordDialog(),
  );
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _currentCtrl = TextEditingController();
  final _nextCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscureCurrent = true;
  bool _obscureNext = true;
  bool _didAttemptSubmit = false;
  bool _busy = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _nextCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      setState(() => _didAttemptSubmit = true);
      return;
    }
    setState(() {
      _didAttemptSubmit = false;
      _busy = true;
    });
    try {
      await DinPetScope.read(context).changePassword(
        _currentCtrl.text,
        _nextCtrl.text,
        staff: false,
      );
      if (!mounted) return;
      Navigator.pop(context);
      showDinPetToast(context, 'Đã đổi mật khẩu thành công.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showDinPetToast(
        context,
        e is AppException ? e.message : 'Không thể đổi mật khẩu.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: DinPetPalette.paper,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text(
        'Đổi mật khẩu',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: DinPetPalette.ink,
        ),
      ),
      content: Form(
        key: _formKey,
        autovalidateMode: _didAttemptSubmit
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _currentCtrl,
              obscureText: _obscureCurrent,
              decoration: dinPetInputDecoration(
                labelText: 'Mật khẩu hiện tại *',
                prefixIcon: Icons.lock_outline_rounded,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureCurrent = !_obscureCurrent),
                  icon: Icon(
                    _obscureCurrent
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Nhập mật khẩu hiện tại' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nextCtrl,
              obscureText: _obscureNext,
              decoration: dinPetInputDecoration(
                labelText: 'Mật khẩu mới (tối thiểu 8 ký tự) *',
                prefixIcon: Icons.lock_reset_rounded,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureNext = !_obscureNext),
                  icon: Icon(
                    _obscureNext
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
              ),
              validator: (v) => (v == null || v.length < 8)
                  ? 'Mật khẩu mới từ 8 ký tự'
                  : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: DinPetPalette.ink,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          child: Text(
            _busy ? 'Đang lưu...' : 'Cập nhật',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
