import 'dart:typed_data';

import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../chat/chat_screen.dart';
import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_ui.dart';

enum CustomerProfileSection { profile, addresses, password, notifications }

/// Bộ màn hình Hồ sơ & Cài đặt tài khoản khách hàng, tách gọn từng mục:
/// - `profile`: Hồ sơ cá nhân (avatar, họ tên, email, SĐT, ngày sinh, giới tính)
/// - `addresses`: Sổ địa chỉ (1 địa chỉ giao hàng mặc định theo contract hiện tại)
/// - `password`: Đổi mật khẩu
/// - `notifications`: Cài đặt & danh sách thông báo
class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({
    super.key,
    this.initialSection = CustomerProfileSection.profile,
  });

  final CustomerProfileSection initialSection;

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  final _profileFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  final _currentPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  Uint8List? _mockAvatarBytes;
  DateTime? _birthDate;
  String _gender = '';
  bool _bookingEmail = true;
  bool _orderEmail = true;
  bool _promoEmail = false;
  String _theme = 'light';

  bool _loading = false;
  bool _savingProfile = false;
  bool _savingAvatar = false;
  bool _savingPassword = false;
  bool _savingNotifications = false;
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _initialized = false;
  String? _loadError;

  List<Map<String, dynamic>> _javaNotifications = const [];
  List<CustomerAddress> _javaAddresses = const [];
  bool _addressBusy = false;

  static const _genderOptions = ['Nam', 'Nữ', 'Khác'];
  static const _darkButton = DinPetPalette.ink;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final controller = DinPetScope.read(context);
    final customer = controller.customer;
    if (customer != null) {
      _nameCtrl.text = customer.name;
      _emailCtrl.text = customer.email;
      if (controller.liveMode) {
        _phoneCtrl.text = customer.phone;
        _addressCtrl.text = controller.javaCustomerAddress;
        final dobRaw = controller.javaCustomerBirthDate;
        if (dobRaw.isNotEmpty) {
          _birthDate = DateTime.tryParse(dobRaw);
        }
        _gender = controller.javaCustomerGender;
        if (widget.initialSection == CustomerProfileSection.notifications) {
          _loadJavaExtras();
        } else if (widget.initialSection == CustomerProfileSection.addresses) {
          _loadJavaAddresses();
        }
      } else {
        final ext = DinPetFeatureBridge.instance.profileFor(customer);
        _mockAvatarBytes = ext.avatarBytes;
        _phoneCtrl.text = ext.phone;
        _addressCtrl.text = ext.address;
        _birthDate = ext.birthDate;
        _gender = ext.gender;
        _bookingEmail = ext.notifyBookingEmail;
        _orderEmail = ext.notifyOrderEmail;
        _promoEmail = ext.notifyPromotions;
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  String get _title => switch (widget.initialSection) {
        CustomerProfileSection.profile => 'Hồ sơ cá nhân',
        CustomerProfileSection.addresses => 'Sổ địa chỉ',
        CustomerProfileSection.password => 'Đổi mật khẩu',
        CustomerProfileSection.notifications => 'Cài đặt thông báo',
      };

  Future<void> _loadJavaExtras() async {
    final controller = DinPetScope.read(context);
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        controller.loadJavaPreferences(),
        controller.loadJavaNotifications(),
      ]);
      if (!mounted) return;
      final prefs = results[0];
      final notifData = results[1];
      final rawItems =
          (notifData['items'] ?? notifData['notifications']) as List?;
      setState(() {
        _bookingEmail =
            (prefs['notifyBookingEmail'] ?? prefs['bookingEmail']) == true;
        _orderEmail =
            (prefs['notifyOrderEmail'] ?? prefs['orderEmail']) == true;
        _promoEmail = prefs['notifyPromotions'] == true;
        _theme =
            (prefs['themePreference'] ?? prefs['theme'] ?? 'light').toString();
        _javaNotifications = (rawItems ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = dinPetErrorMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _pickAvatar() async {
    final controller = DinPetScope.read(context);
    final customer = controller.customer;
    if (customer == null || _savingAvatar) return;

    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (picked == null) return;
      setState(() => _savingAvatar = true);
      final image = await JavaImage.fromPicker(picked);

      if (controller.liveMode) {
        await controller.uploadJavaAvatar(image);
      } else {
        final bridge = DinPetFeatureBridge.instance;
        final current = bridge.profileFor(customer);
        bridge.saveProfile(
          customer.id,
          current.copyWith(avatarBytes: image.bytes),
        );
        _mockAvatarBytes = image.bytes;
      }
      if (!mounted) return;
      _showSnack('Đã cập nhật ảnh đại diện.');
    } catch (e) {
      if (!mounted) return;
      _showSnack(dinPetErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _savingAvatar = false);
    }
  }

  Future<void> _removeAvatar() async {
    final controller = DinPetScope.read(context);
    final customer = controller.customer;
    if (customer == null || _savingAvatar) return;

    setState(() => _savingAvatar = true);
    try {
      if (controller.liveMode) {
        await controller.removeJavaAvatar();
      } else {
        final bridge = DinPetFeatureBridge.instance;
        final current = bridge.profileFor(customer);
        bridge.saveProfile(customer.id, current.copyWith(clearAvatar: true));
        _mockAvatarBytes = null;
      }
      if (!mounted) return;
      _showSnack('Đã xóa ảnh đại diện.');
    } catch (e) {
      if (!mounted) return;
      _showSnack(dinPetErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _savingAvatar = false);
    }
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final initial = _birthDate ?? DateTime(now.year - 20, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(1920),
      lastDate: now,
      helpText: 'Chọn ngày sinh',
      cancelText: 'Hủy',
      confirmText: 'Chọn',
    );
    if (picked != null && mounted) {
      setState(() => _birthDate = picked);
    }
  }

  Future<void> _saveProfile() async {
    if (!_profileFormKey.currentState!.validate()) return;
    final controller = DinPetScope.read(context);
    final customer = controller.customer;
    if (customer == null) return;

    setState(() => _savingProfile = true);
    try {
      final name = _nameCtrl.text.trim();
      final phone = _phoneCtrl.text.trim();
      final address = _addressCtrl.text.trim();

      if (controller.liveMode) {
        final dobStr = _birthDate == null
            ? ''
            : '${_birthDate!.year.toString().padLeft(4, '0')}-${_birthDate!.month.toString().padLeft(2, '0')}-${_birthDate!.day.toString().padLeft(2, '0')}';
        await controller.saveJavaCustomerProfile(
          name,
          phone,
          address,
          birthDate: dobStr,
          gender: _gender,
        );
      } else {
        await controller.updateName(name, staff: false);
        final bridge = DinPetFeatureBridge.instance;
        final current = bridge.profileFor(customer);
        bridge.saveProfile(
          customer.id,
          current.copyWith(
            phone: phone,
            birthDate: _birthDate,
            clearBirthDate: _birthDate == null,
            gender: _gender,
          ),
        );
      }
      if (!mounted) return;
      _showSnack('Đã lưu hồ sơ cá nhân.');
    } catch (e) {
      if (!mounted) return;
      _showSnack(dinPetErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _changePassword() async {
    if (!_passwordFormKey.currentState!.validate()) return;
    final controller = DinPetScope.read(context);
    setState(() => _savingPassword = true);
    try {
      await controller.changePassword(
        _currentPassCtrl.text,
        _newPassCtrl.text,
        staff: false,
      );
      if (!mounted) return;
      _currentPassCtrl.clear();
      _newPassCtrl.clear();
      _confirmPassCtrl.clear();
      _passwordFormKey.currentState?.reset();
      _showSnack('Đã đổi mật khẩu thành công.');
    } catch (e) {
      if (!mounted) return;
      _showSnack(dinPetErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _savingPassword = false);
    }
  }

  Future<void> _saveNotificationPrefs() async {
    final controller = DinPetScope.read(context);
    final customer = controller.customer;
    if (customer == null) return;

    setState(() => _savingNotifications = true);
    try {
      if (controller.liveMode) {
        await controller.saveJavaPreferences(
          bookingEmail: _bookingEmail,
          orderEmail: _orderEmail,
          theme: _theme,
          notifyPromotions: _promoEmail,
        );
      } else {
        final bridge = DinPetFeatureBridge.instance;
        final current = bridge.profileFor(customer);
        bridge.saveProfile(
          customer.id,
          current.copyWith(
            notifyBookingEmail: _bookingEmail,
            notifyOrderEmail: _orderEmail,
            notifyPromotions: _promoEmail,
          ),
        );
      }
      if (!mounted) return;
      _showSnack('Đã lưu cài đặt thông báo.');
    } catch (e) {
      if (!mounted) return;
      _showSnack(dinPetErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _savingNotifications = false);
    }
  }

  Future<void> _openJavaNotification(Map<String, dynamic> item) async {
    final controller = DinPetScope.read(context);
    final id = item['id']?.toString();
    final wasRead = item['read'] == true;
    if (!wasRead && id != null && id.isNotEmpty) {
      try {
        await controller.markJavaNotificationsRead(id: id);
        if (mounted) {
          setState(() {
            _javaNotifications = [
              for (final n in _javaNotifications)
                if (n['id']?.toString() == id) {...n, 'read': true} else n,
            ];
          });
        }
      } catch (e) {
        if (mounted) _showSnack(dinPetErrorMessage(e), isError: true);
      }
    }
    if (!mounted) return;
    _navigateForNotification(
      link: (item['link'] ?? '').toString(),
      orderCode: (item['orderCode'] ?? '').toString(),
      title: (item['title'] ?? '').toString(),
    );
  }

  Future<void> _openMockNotification(
    Account customer,
    MockCustomerNotification item,
  ) async {
    if (!item.read) {
      DinPetFeatureBridge.instance.markNotificationsRead(
        customer.id,
        id: item.id,
      );
      if (mounted) setState(() {});
    }
    _navigateForNotification(title: item.title, orderCode: '', link: '');
  }

  void _navigateForNotification({
    required String link,
    required String orderCode,
    required String title,
  }) {
    final lowerLink = link.toLowerCase();
    final lowerTitle = dinPetFoldVietnamese(title);
    if (lowerLink.contains('tro-chuyen') || lowerTitle.contains('chat')) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const ChatScreen()),
      );
      return;
    }
    final isBooking = lowerLink.contains('dat-lich') ||
        lowerLink.contains('/tai-khoan/lich') ||
        orderCode.toUpperCase().startsWith('REQ-') ||
        lowerTitle.contains('lich');
    if (isBooking) {
      if (Navigator.canPop(context)) Navigator.pop(context);
      dinPetNavigate(context, AppRoutes.booking);
      return;
    }
    final isOrder = lowerLink.contains('don-hang') ||
        lowerLink.contains('tra-cuu-don') ||
        orderCode.isNotEmpty ||
        lowerTitle.contains('don hang');
    if (isOrder) {
      if (Navigator.canPop(context)) Navigator.pop(context);
      dinPetNavigate(context, AppRoutes.orders);
    }
  }

  Future<void> _markAllRead() async {
    final controller = DinPetScope.read(context);
    final customer = controller.customer;
    if (customer == null) return;
    try {
      if (controller.liveMode) {
        await controller.markJavaNotificationsRead();
        await _loadJavaExtras();
      } else {
        DinPetFeatureBridge.instance.markNotificationsRead(customer.id);
        final unread = DinPetFeatureBridge.instance
            .notificationsFor(customer.id)
            .where((n) => !n.read)
            .length;
        controller.setUnreadNotificationCount(unread);
        setState(() {});
      }
      if (!mounted) return;
      _showSnack('Đã đánh dấu đã đọc tất cả thông báo.');
    } catch (e) {
      if (!mounted) return;
      _showSnack(dinPetErrorMessage(e), isError: true);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    showDinPetToast(context, message, isError: isError);
  }

  InputDecoration _fieldDecoration({
    required String label,
    String? hint,
    IconData? icon,
    Widget? suffixIcon,
  }) => dinPetInputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: icon,
    suffixIcon: suffixIcon,
    radius: 14,
  );

  Widget _primaryButton({
    required String label,
    required bool busy,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: _darkButton,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        child: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _surface({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DinPetPalette.paper,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);
    final customer = controller.customer;
    final isLive = controller.liveMode;

    return Scaffold(
      backgroundColor: DinPetPalette.canvas,
      appBar: AppBar(
        backgroundColor: DinPetPalette.canvas,
        foregroundColor: DinPetPalette.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leadingWidth: 64,
        leading: Center(
          child: Material(
            color: DinPetPalette.softSurface,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.maybePop(context),
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 18,
                  color: DinPetPalette.ink,
                ),
              ),
            ),
          ),
        ),
        title: Text(
          _title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: customer == null
            ? const DinPetEmptyState(
                icon: Icons.person_outline_rounded,
                title: 'Bạn chưa đăng nhập',
                subtitle: 'Đăng nhập để quản lý thông tin tài khoản.',
              )
            : _loading
                ? const Center(child: CircularProgressIndicator())
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (_loadError != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: DinPetPalette.roseTint,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    color: DinPetPalette.ctaRed,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _loadError!,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: DinPetPalette.ctaRed,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          switch (widget.initialSection) {
                            CustomerProfileSection.profile =>
                              _buildProfileSection(controller, customer, isLive),
                            CustomerProfileSection.addresses =>
                              _buildAddressSection(customer, isLive),
                            CustomerProfileSection.password =>
                              _buildPasswordSection(),
                            CustomerProfileSection.notifications =>
                              _buildNotificationsSection(
                                controller,
                                customer,
                                isLive,
                              ),
                          },
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _buildProfileSection(
    AppController controller,
    Account customer,
    bool isLive,
  ) {
    final liveAvatarUrl = isLive ? controller.javaAvatarUrl : null;
    final hasAvatar =
        (liveAvatarUrl != null && liveAvatarUrl.isNotEmpty) ||
        _mockAvatarBytes != null;
    final verified = customer.verified;
    final trimmedName = customer.name.trim();
    final initial = trimmedName.isNotEmpty ? trimmedName[0].toUpperCase() : 'D';

    Widget avatarFallback() => Center(
      child: Text(
        initial,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: DinPetPalette.primary,
        ),
      ),
    );

    return _surface(
      child: Form(
        key: _profileFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: DinPetPalette.skyTint,
                  child: ClipOval(
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: liveAvatarUrl != null && liveAvatarUrl.isNotEmpty
                          ? Image.network(
                              liveAvatarUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => avatarFallback(),
                            )
                          : _mockAvatarBytes != null
                              ? Image.memory(
                                  _mockAvatarBytes!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => avatarFallback(),
                                )
                              : avatarFallback(),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _savingAvatar ? null : _pickAvatar,
                        style: FilledButton.styleFrom(
                          backgroundColor: DinPetPalette.skyTint,
                          foregroundColor: DinPetPalette.primary,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        icon: const Icon(Icons.photo_camera_outlined, size: 16),
                        label: Text(
                          _savingAvatar ? 'Đang tải...' : 'Đổi ảnh',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (hasAvatar)
                        TextButton(
                          onPressed: _savingAvatar ? null : _removeAvatar,
                          style: TextButton.styleFrom(
                            foregroundColor: DinPetPalette.ctaRed,
                          ),
                          child: const Text('Xóa ảnh'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _nameCtrl,
              decoration: _fieldDecoration(
                label: 'Họ và tên *',
                icon: Icons.person_outline_rounded,
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Vui lòng nhập họ tên' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _emailCtrl,
              readOnly: true,
              decoration: _fieldDecoration(
                label: verified ? 'Email (đã xác minh)' : 'Email (chưa xác minh)',
                icon: Icons.email_outlined,
                suffixIcon: verified
                    ? const Icon(
                        Icons.verified_rounded,
                        color: DinPetPalette.success,
                        size: 20,
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: _fieldDecoration(
                label: 'Số điện thoại',
                hint: 'VD: 0901234567',
                icon: Icons.phone_outlined,
              ),
              validator: (v) {
                final text = v?.trim() ?? '';
                if (text.isEmpty) return null;
                return RegExp(r'^\+?\d{7,15}$').hasMatch(text)
                    ? null
                    : 'SĐT gồm 7–15 chữ số';
              },
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _pickBirthDate,
              child: InputDecorator(
                decoration: _fieldDecoration(
                  label: 'Ngày sinh',
                  icon: Icons.cake_outlined,
                  suffixIcon: _birthDate != null
                      ? IconButton(
                          tooltip: 'Xóa ngày sinh',
                          onPressed: () => setState(() => _birthDate = null),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        )
                      : null,
                ),
                child: Text(
                  _birthDate == null ? 'Chọn ngày sinh' : dinPetFormatDate(_birthDate!),
                  style: TextStyle(
                    fontSize: 15,
                    color: _birthDate == null
                        ? DinPetPalette.muted
                        : DinPetPalette.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _gender.isEmpty ? null : _gender,
              decoration: _fieldDecoration(
                label: 'Giới tính',
                icon: Icons.wc_outlined,
              ),
              hint: const Text('Chọn giới tính'),
              items: _genderOptions
                  .map(
                    (g) => DropdownMenuItem(value: g, child: Text(g)),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _gender = v ?? ''),
            ),
            const SizedBox(height: 18),
            _primaryButton(
              label: 'Lưu hồ sơ',
              busy: _savingProfile,
              onPressed: _saveProfile,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _loadJavaAddresses() async {
    final controller = DinPetScope.read(context);
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final raw = await controller.loadJavaAddresses();
      if (!mounted) return;
      setState(() {
        _javaAddresses = raw.map(CustomerAddress.fromJson).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = dinPetErrorMessage(e);
        _loading = false;
      });
    }
  }

  Widget _buildAddressSection(Account customer, bool isLive) {
    final addresses = isLive
        ? _javaAddresses
        : DinPetFeatureBridge.instance.addressesFor(customer.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (addresses.isEmpty)
          _surface(
            child: Column(
              children: [
                const Icon(
                  Icons.location_off_outlined,
                  size: 32,
                  color: DinPetPalette.muted,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Chưa có địa chỉ giao hàng',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: DinPetPalette.ink,
                  ),
                ),
                if (isLive && _loadError != null) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _loadJavaAddresses,
                    child: const Text('Thử lại'),
                  ),
                ],
              ],
            ),
          )
        else
          for (var i = 0; i < addresses.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${addresses[i].recipientName} • ${addresses[i].phone}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: DinPetPalette.ink,
                          ),
                        ),
                      ),
                      if (addresses[i].isDefault)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: DinPetPalette.skyTint,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            'Mặc định',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: DinPetPalette.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    addresses[i].formattedAddress,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: DinPetPalette.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (!addresses[i].isDefault)
                        TextButton(
                          onPressed: _addressBusy
                              ? null
                              : () => _setDefaultAddress(
                                  customer,
                                  addresses[i].id,
                                  isLive,
                                ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Đặt mặc định'),
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed: _addressBusy
                            ? null
                            : () => _openAddressSheet(
                                customer,
                                isLive: isLive,
                                existing: addresses[i],
                              ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Sửa'),
                      ),
                      TextButton(
                        onPressed: _addressBusy
                            ? null
                            : () => _confirmDeleteAddress(
                                customer,
                                addresses[i],
                                isLive: isLive,
                              ),
                        style: TextButton.styleFrom(
                          foregroundColor: DinPetPalette.ctaRed,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Xóa'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        const SizedBox(height: 16),
        _primaryButton(
          label: 'Thêm địa chỉ mới',
          busy: _addressBusy,
          onPressed: () => _openAddressSheet(customer, isLive: isLive),
        ),
      ],
    );
  }

  Future<void> _setDefaultAddress(
    Account customer,
    String addressId,
    bool isLive,
  ) async {
    if (!isLive) {
      DinPetFeatureBridge.instance.setDefaultAddress(customer.id, addressId);
      setState(() {});
      return;
    }
    final controller = DinPetScope.read(context);
    setState(() => _addressBusy = true);
    try {
      final raw = await controller.setDefaultJavaAddress(addressId);
      if (!mounted) return;
      setState(() {
        _javaAddresses = raw.map(CustomerAddress.fromJson).toList();
        _addressBusy = false;
      });
      _showSnack('Đã đặt địa chỉ mặc định.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _addressBusy = false);
      _showSnack(dinPetErrorMessage(e), isError: true);
    }
  }

  Future<void> _openAddressSheet(
    Account customer, {
    required bool isLive,
    CustomerAddress? existing,
  }) async {
    final saved = await showModalBottomSheet<CustomerAddress>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: DinPetPalette.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AddressFormSheet(
        existing: existing,
        defaultName: customer.name,
        defaultPhone: customer.phone,
      ),
    );
    if (saved == null || !mounted) return;

    if (!isLive) {
      DinPetFeatureBridge.instance.saveAddress(customer.id, saved);
      setState(() {});
      _showSnack(
        existing == null ? 'Đã thêm địa chỉ mới.' : 'Đã cập nhật địa chỉ.',
      );
      return;
    }

    final controller = DinPetScope.read(context);
    setState(() => _addressBusy = true);
    try {
      final raw = existing == null
          ? await controller.createJavaAddress(
              recipientName: saved.recipientName,
              phone: saved.phone,
              province: saved.province,
              ward: saved.ward,
              streetAddress: saved.street,
              isDefault: saved.isDefault,
            )
          : await controller.updateJavaAddress(
              id: existing.id,
              recipientName: saved.recipientName,
              phone: saved.phone,
              province: saved.province,
              ward: saved.ward,
              streetAddress: saved.street,
              isDefault: saved.isDefault,
            );
      if (!mounted) return;
      setState(() {
        _javaAddresses = raw.map(CustomerAddress.fromJson).toList();
        _addressBusy = false;
      });
      _showSnack(
        existing == null ? 'Đã thêm địa chỉ mới.' : 'Đã cập nhật địa chỉ.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _addressBusy = false);
      _showSnack(dinPetErrorMessage(e), isError: true);
    }
  }

  Future<void> _confirmDeleteAddress(
    Account customer,
    CustomerAddress address, {
    required bool isLive,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa địa chỉ?'),
        content: Text(
          'Bạn có chắc muốn xóa "${address.formattedAddress}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: DinPetPalette.ctaRed,
              foregroundColor: Colors.white,
            ),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    if (!isLive) {
      DinPetFeatureBridge.instance.deleteAddress(customer.id, address.id);
      setState(() {});
      _showSnack('Đã xóa địa chỉ.');
      return;
    }

    final controller = DinPetScope.read(context);
    setState(() => _addressBusy = true);
    try {
      final raw = await controller.deleteJavaAddress(address.id);
      if (!mounted) return;
      setState(() {
        _javaAddresses = raw.map(CustomerAddress.fromJson).toList();
        _addressBusy = false;
      });
      _showSnack('Đã xóa địa chỉ.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _addressBusy = false);
      _showSnack(dinPetErrorMessage(e), isError: true);
    }
  }

  Widget _buildPasswordSection() {
    return _surface(
      child: Form(
        key: _passwordFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _currentPassCtrl,
              obscureText: _obscureCurrent,
              decoration: _fieldDecoration(
                label: 'Mật khẩu hiện tại *',
                icon: Icons.lock_outline_rounded,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureCurrent = !_obscureCurrent),
                  icon: Icon(
                    _obscureCurrent
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
                ),
              ),
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Vui lòng nhập mật khẩu hiện tại'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _newPassCtrl,
              obscureText: _obscureNew,
              decoration: _fieldDecoration(
                label: 'Mật khẩu mới *',
                icon: Icons.password_rounded,
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscureNew = !_obscureNew),
                  icon: Icon(
                    _obscureNew
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
                ),
              ),
              validator: (v) {
                if (v == null || v.length < 8) {
                  return 'Tối thiểu 8 ký tự';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _confirmPassCtrl,
              obscureText: _obscureConfirm,
              decoration: _fieldDecoration(
                label: 'Xác nhận mật khẩu mới *',
                icon: Icons.check_circle_outline_rounded,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
                ),
              ),
              validator: (v) =>
                  v != _newPassCtrl.text ? 'Mật khẩu xác nhận không khớp' : null,
            ),
            const SizedBox(height: 18),
            _primaryButton(
              label: 'Cập nhật mật khẩu',
              busy: _savingPassword,
              onPressed: _changePassword,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationsSection(
    AppController controller,
    Account customer,
    bool isLive,
  ) {
    final mockNotifs = isLive
        ? const <MockCustomerNotification>[]
        : DinPetFeatureBridge.instance.notificationsFor(customer.id);
    final totalCount = isLive ? _javaNotifications.length : mockNotifs.length;
    final unreadCount = isLive
        ? _javaNotifications.where((n) => n['read'] != true).length
        : mockNotifs.where((n) => !n.read).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeThumbColor: DinPetPalette.primary,
                title: const Text(
                  'Email cập nhật lịch spa',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                value: _bookingEmail,
                onChanged: (v) => setState(() => _bookingEmail = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeThumbColor: DinPetPalette.primary,
                title: const Text(
                  'Email cập nhật đơn hàng',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                value: _orderEmail,
                onChanged: (v) => setState(() => _orderEmail = v),
              ),
              if (!isLive)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeThumbColor: DinPetPalette.primary,
                  title: const Text(
                    'Ưu đãi & tin tức mới',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  value: _promoEmail,
                  onChanged: (v) => setState(() => _promoEmail = v),
                ),
              const SizedBox(height: 12),
              _primaryButton(
                label: 'Lưu cài đặt',
                busy: _savingNotifications,
                onPressed: _saveNotificationPrefs,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              unreadCount > 0 ? 'Thông báo ($unreadCount chưa đọc)' : 'Thông báo',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: DinPetPalette.ink,
              ),
            ),
            if (unreadCount > 0)
              TextButton(
                onPressed: _markAllRead,
                child: const Text('Đọc tất cả'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (totalCount == 0)
          _surface(
            child: const Text(
              'Chưa có thông báo nào.',
              style: TextStyle(fontSize: 13.5, color: DinPetPalette.muted),
            ),
          )
        else
          _surface(
            child: Column(
              children: [
                if (isLive)
                  for (var i = 0; i < _javaNotifications.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, color: DinPetPalette.softSurface),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => _openJavaNotification(_javaNotifications[i]),
                      leading: _javaNotifications[i]['read'] == true
                          ? const Icon(
                              Icons.notifications_none_rounded,
                              size: 20,
                              color: DinPetPalette.muted,
                            )
                          : const Icon(
                              Icons.circle,
                              size: 10,
                              color: DinPetPalette.ctaRed,
                            ),
                      title: Text(
                        (_javaNotifications[i]['title'] ?? 'Thông báo')
                            .toString(),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: _javaNotifications[i]['read'] == true
                              ? FontWeight.w500
                              : FontWeight.w700,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (_javaNotifications[i]['body'] ??
                                    _javaNotifications[i]['message'] ??
                                    '')
                                .toString(),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: DinPetPalette.muted,
                            ),
                          ),
                          if ((_javaNotifications[i]['createdAt'] ?? '')
                              .toString()
                              .isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              _javaNotifications[i]['createdAt'].toString(),
                              style: const TextStyle(
                                fontSize: 11,
                                color: DinPetPalette.muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: DinPetPalette.muted,
                      ),
                    ),
                  ]
                else
                  for (var i = 0; i < mockNotifs.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, color: DinPetPalette.softSurface),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () =>
                          _openMockNotification(customer, mockNotifs[i]),
                      leading: mockNotifs[i].read
                          ? const Icon(
                              Icons.notifications_none_rounded,
                              size: 20,
                              color: DinPetPalette.muted,
                            )
                          : const Icon(
                              Icons.circle,
                              size: 10,
                              color: DinPetPalette.ctaRed,
                            ),
                      title: Text(
                        mockNotifs[i].title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: mockNotifs[i].read
                              ? FontWeight.w500
                              : FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        mockNotifs[i].message,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: DinPetPalette.muted,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: DinPetPalette.muted,
                      ),
                    ),
                  ],
              ],
            ),
          ),
      ],
    );
  }
}

class _AddressFormSheet extends StatefulWidget {
  const _AddressFormSheet({
    this.existing,
    this.defaultName = '',
    this.defaultPhone = '',
  });

  final CustomerAddress? existing;
  final String defaultName;
  final String defaultPhone;

  @override
  State<_AddressFormSheet> createState() => _AddressFormSheetState();
}

class _AddressFormSheetState extends State<_AddressFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _provinceCtrl;
  late final TextEditingController _wardCtrl;
  late final TextEditingController _streetCtrl;
  late bool _isDefault;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.recipientName ?? widget.defaultName);
    _phoneCtrl = TextEditingController(text: e?.phone ?? widget.defaultPhone);
    _provinceCtrl = TextEditingController(text: e?.province ?? '');
    _wardCtrl = TextEditingController(text: e?.ward ?? '');
    _streetCtrl = TextEditingController(text: e?.street ?? '');
    _isDefault = e?.isDefault ?? false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _provinceCtrl.dispose();
    _wardCtrl.dispose();
    _streetCtrl.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, {String? hint}) => dinPetInputDecoration(
    labelText: label,
    hintText: hint,
    radius: 14,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
  );

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.existing == null ? 'Thêm địa chỉ mới' : 'Sửa địa chỉ',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: DinPetPalette.ink,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                decoration: _dec('Người nhận *'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Vui lòng nhập tên người nhận'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: _dec('Số điện thoại *', hint: 'VD: 0901234567'),
                validator: (v) {
                  final text = v?.trim() ?? '';
                  return RegExp(r'^\+?\d{7,15}$').hasMatch(text)
                      ? null
                      : 'SĐT gồm 7–15 chữ số';
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _provinceCtrl,
                decoration: _dec('Tỉnh / Thành phố *'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Vui lòng nhập tỉnh/thành'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _wardCtrl,
                decoration: _dec('Phường / Xã *'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Vui lòng nhập phường/xã'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _streetCtrl,
                decoration: _dec('Số nhà, tên đường *'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Vui lòng nhập số nhà, tên đường'
                    : null,
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeThumbColor: DinPetPalette.primary,
                title: const Text(
                  'Đặt làm địa chỉ mặc định',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                value: _isDefault,
                onChanged: (v) => setState(() => _isDefault = v),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () {
                    if (!_formKey.currentState!.validate()) return;
                    Navigator.pop(
                      context,
                      CustomerAddress(
                        id: widget.existing?.id ??
                            'addr-${DateTime.now().millisecondsSinceEpoch}',
                        recipientName: _nameCtrl.text.trim(),
                        phone: _phoneCtrl.text.trim(),
                        province: _provinceCtrl.text.trim(),
                        ward: _wardCtrl.text.trim(),
                        street: _streetCtrl.text.trim(),
                        isDefault: _isDefault,
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: DinPetPalette.ink,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Text(
                    'Lưu địa chỉ',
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
