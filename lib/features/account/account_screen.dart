import 'package:dinpet/data/demo_credentials.dart';
import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';

import '../pets/pet_profiles_screen.dart';
import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_ui.dart';
import 'account_extended_sheets.dart';

/// Route đăng nhập khách hàng riêng biệt (`/tai-khoan/dang-nhap`),
/// dùng chung form hiện đại của DinPet và tự chuyển về `/tai-khoan` khi đăng nhập xong.
class AccountLoginScreen extends StatelessWidget {
  const AccountLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);
    final signedIn = controller.customer != null;

    return Scaffold(
      backgroundColor: DinPetPalette.canvas,
      appBar: AppBar(
        backgroundColor: DinPetPalette.canvas,
        foregroundColor: DinPetPalette.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        leadingWidth: signedIn ? 64 : 0,
        leading: signedIn
            ? Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Center(
                  child: Material(
                    color: DinPetPalette.softSurface,
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: () {
                        if (Navigator.canPop(context)) {
                          Navigator.pop(context);
                        } else {
                          Navigator.pushReplacementNamed(
                            context,
                            AppRoutes.account,
                          );
                        }
                      },
                      customBorder: const CircleBorder(),
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          size: 20,
                          color: DinPetPalette.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : null,
        title: const Text(
          'Đăng nhập',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: DinPetPalette.ink,
          ),
        ),
      ),
      body: const AccountScreen(standaloneLogin: true),
    );
  }
}

/// Màn hình tài khoản khách hàng: đăng nhập, đăng ký, xác minh email, đổi/quên mật khẩu,
/// hồ sơ thú cưng và lối vào khu vực Nhân viên/Quản trị.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, this.standaloneLogin = false});

  final bool standaloneLogin;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    try {
      await DinPetScope.read(context)
          .signIn(email: _emailCtrl.text.trim(), password: _passwordCtrl.text);
    } catch (e) {
      if (!mounted) return;
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
  }

  void _fillDemo() {
    _emailCtrl.text = 'demo@dinpet.vn';
    _passwordCtrl.text = demoPassword;
  }

  static const Color _darkPill = DinPetPalette.ink;
  static const Color _softSurface = DinPetPalette.softSurface;
  static const Color _badgeBlue = DinPetPalette.skyTint;
  static const Color _badgePink = DinPetPalette.roseTint;
  static const Color _badgeLavender = DinPetPalette.skyTint;
  static const Color _badgeMint = DinPetPalette.softSurface;

  Widget _badge(IconData icon, Color bg, Color fg) {
    return CircleAvatar(
      radius: 20,
      backgroundColor: bg,
      child: Icon(icon, color: fg, size: 20),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: DinPetPalette.muted,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _groupCard(List<Widget> rows) {
    return Material(
      color: DinPetPalette.paper,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, indent: 68, color: _softSurface),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _menuRow({
    required IconData icon,
    required Color bg,
    required Color fg,
    required String title,
    required VoidCallback onTap,
    int badgeCount = 0,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      visualDensity: VisualDensity.compact,
      leading: _badge(icon, bg, fg),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: DinPetPalette.ink,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (badgeCount > 0) ...[
            Container(
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: DinPetPalette.ctaRed,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                badgeCount > 99 ? '99+' : '$badgeCount',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          const Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: DinPetPalette.muted,
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);
    final customer = controller.customer;
    final showStaffEntry = controller.employee != null;

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppTheme.spacing,
            AppTheme.spacing,
            AppTheme.spacing,
            96,
          ),
          children: [
            if (customer == null)
              _buildLoginView(context, controller)
            else
              _buildProfileView(context, controller, customer, showStaffEntry),
          ],
        ),
      ),
    );

    if (widget.standaloneLogin) return content;

    return DinPetShell(
      currentRoute: AppRoutes.account,
      title: 'Tài khoản',
      body: content,
    );
  }

  Widget _buildLoginView(BuildContext context, AppController controller) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: DinPetPalette.paper,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const DinPetLogoMark(size: 46),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Đăng nhập DinPet',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: DinPetPalette.ink,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Quản lý lịch spa, hồ sơ bé và đơn hàng.',
                        style: TextStyle(
                          fontSize: 13,
                          color: DinPetPalette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'Email',
                prefixIcon: const Icon(Icons.email_outlined),
                filled: true,
                fillColor: _softSurface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
              validator: (v) =>
                  (v == null || !v.contains('@')) ? 'Email không hợp lệ' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: 'Mật khẩu',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
                filled: true,
                fillColor: _softSurface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Vui lòng nhập mật khẩu' : null,
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => showForgotPasswordDialog(context),
                  child: const Text('Quên mật khẩu?'),
                ),
                if (!controller.liveMode)
                  TextButton(
                    onPressed: _fillDemo,
                    child: const Text('Tài khoản thử'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: controller.authBusy ? null : _signIn,
                style: FilledButton.styleFrom(
                  backgroundColor: _darkPill,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: controller.authBusy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Đăng nhập',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => showRegisterSheet(
                  context,
                  onRegistered: (email, pass) {
                    _emailCtrl.text = email;
                    _passwordCtrl.text = pass;
                    showDinPetToast(
                      context,
                      controller.liveMode ? 'Đăng ký thành công.' : 'Đăng ký thành công (mock). Hãy đăng nhập hoặc bấm Tài khoản thử.',
                    );
                  },
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: DinPetPalette.skyTint,
                  foregroundColor: DinPetPalette.primary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: const Text(
                  'Tạo tài khoản mới',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileView(
    BuildContext context,
    AppController controller,
    Account customer,
    bool showStaffEntry,
  ) {
    final verified = customer.verified;
    final mockAvatar = controller.liveMode
        ? null
        : DinPetFeatureBridge.instance.profileFor(customer).avatarBytes;
    final liveAvatarUrl = controller.liveMode ? controller.javaAvatarUrl : null;
    final trimmedName = customer.name.trim();
    final initial = trimmedName.isNotEmpty ? trimmedName[0].toUpperCase() : 'D';

    Widget avatarFallback() => Center(
      child: Text(
        initial,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: DinPetPalette.primary,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: DinPetPalette.paper,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: _badgeBlue,
                child: ClipOval(
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: liveAvatarUrl != null && liveAvatarUrl.isNotEmpty
                        ? Image.network(
                            liveAvatarUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => avatarFallback(),
                          )
                        : mockAvatar != null
                        ? Image.memory(
                            mockAvatar,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => avatarFallback(),
                          )
                        : avatarFallback(),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            customer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: DinPetPalette.ink,
                            ),
                          ),
                        ),
                        if (verified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: DinPetPalette.success,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () =>
                          Navigator.pushNamed(
                            context,
                            AppRoutes.accountProfile,
                          ).then((_) {
                            if (mounted) setState(() {});
                          }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _badgeBlue,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Text(
                          'Chỉnh sửa hồ sơ',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: DinPetPalette.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _sectionLabel('Hoạt động'),
        _groupCard([
          _menuRow(
            icon: Icons.pets_rounded,
            bg: _badgePink,
            fg: DinPetPalette.primary,
            title: 'Thú cưng của tôi',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const PetProfilesScreen(),
              ),
            ),
          ),
          _menuRow(
            icon: Icons.receipt_long_outlined,
            bg: _badgeMint,
            fg: DinPetPalette.primary,
            title: 'Đơn hàng',
            onTap: () => dinPetNavigate(context, AppRoutes.orders),
          ),
          _menuRow(
            icon: Icons.spa_outlined,
            bg: _badgeLavender,
            fg: DinPetPalette.primary,
            title: 'Lịch hẹn',
            onTap: () => dinPetNavigate(context, AppRoutes.booking),
          ),
        ]),
        _sectionLabel('Cài đặt'),
        _groupCard([
          _menuRow(
            icon: Icons.location_on_outlined,
            bg: _badgeMint,
            fg: DinPetPalette.primary,
            title: 'Sổ địa chỉ',
            onTap: () =>
                Navigator.pushNamed(context, AppRoutes.accountAddresses).then((
                  _,
                ) {
                  if (mounted) setState(() {});
                }),
          ),
          _menuRow(
            icon: Icons.lock_outline_rounded,
            bg: _badgeLavender,
            fg: DinPetPalette.primary,
            title: 'Đổi mật khẩu',
            onTap: () =>
                Navigator.pushNamed(context, AppRoutes.accountPassword),
          ),
        ]),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: FilledButton.icon(
            onPressed: controller.authBusy
                ? null
                : () async {
                    await DinPetScope.read(context).signOut();
                    DinPetFeatureBridge.instance.clearFavoriteProducts();
                  },
            style: FilledButton.styleFrom(
              backgroundColor: _badgePink,
              foregroundColor: DinPetPalette.ctaRed,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text(
              'Đăng xuất',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
