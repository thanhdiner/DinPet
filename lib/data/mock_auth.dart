import 'dart:math';

import 'package:flutter/foundation.dart' show protected;

import '../domain/access.dart';
import '../domain/models.dart';
import '../domain/repositories.dart';
import 'demo_credentials.dart';

class MockAuthRepository implements AuthRepository {
  MockAuthRepository() {
    _seed('customer', 'demo@dinpet.vn', 'Khách thử', AccountRole.customer);
    _seed('super', 'superadmin', 'Super Admin', AccountRole.superAdmin);
    _seed('admin', 'admin', 'Quản trị viên', AccountRole.admin);
    _seed(
      'staff',
      'nhanvien',
      'Nhân viên mặc định',
      AccountRole.staff,
      'DEFAULT_STAFF',
    );
    _seed('reception', 'letan', 'Lễ tân', AccountRole.staff, 'RECEPTION');
    _seed('care', 'chamsoc', 'Chăm sóc', AccountRole.staff, 'CARE');
  }

  @protected
  final Map<String, Account> demoAccounts = {};
  final Map<String, String> _passwords = {};
  final _random = Random.secure();
  final _links = <String, ({String id, DemoAuthMessage message})>{};
  final _outbox = <DemoAuthMessage>[];
  @protected
  void replaceDemoPassword(String id, String value) {
    _passwords[id] = value;
    invalidateDemoLinks(id);
  }

  @protected
  void invalidateDemoLinks(String id) =>
      _links.removeWhere((_, link) => link.id == id);

  List<DemoAuthMessage> get outbox => List.unmodifiable(_outbox);
  @protected
  final Map<String, StaffGroup> demoGroups = {
    'DEFAULT_STAFF': StaffGroup(
      id: 'DEFAULT_STAFF',
      name: 'Nhân viên mặc định',
      permissions: {
        for (final action in ['view', 'create', 'edit', 'complete', 'cancel'])
          'appointments.$action',
        for (final module in ['customers', 'pets', 'services'])
          for (final action in ['view', 'create', 'edit', 'delete'])
            '$module.$action',
      },
    ),
    'RECEPTION': StaffGroup(
      id: 'RECEPTION',
      name: 'Lễ tân',
      permissions: {
        for (final action in [
          'view',
          'create',
          'edit',
          'complete',
          'cancel',
          'collect',
        ])
          'appointments.$action',
        for (final module in ['customers', 'pets'])
          for (final action in ['view', 'create', 'edit']) '$module.$action',
        'services.view',
      },
    ),
    'CARE': StaffGroup(
      id: 'CARE',
      name: 'Chăm sóc',
      scope: AppointmentScope.assigned,
      permissions: {'appointments.view', 'appointments.complete'},
    ),
  };

  void _seed(
    String id,
    String email,
    String name,
    AccountRole role, [
    String? groupId,
  ]) {
    demoAccounts[id] = Account(
      id: id,
      email: role == AccountRole.customer ? email : '$email@dinpet.vn',
      username: role == AccountRole.customer ? null : email,
      name: name,
      role: role,
      groupId: groupId,
      verified: true,
    );
    _passwords[id] = demoPassword;
  }

  @override
  Account? current(String id) => demoAccounts[id];

  @override
  StaffGroup? group(String? id) => demoGroups[id];

  bool isCareWorker(String id) {
    final account = demoAccounts[id];
    return account != null &&
        account.active &&
        account.approved &&
        account.groupId == 'CARE' &&
        demoGroups['CARE']?.active == true;
  }

  @override
  Future<Account> signIn(
    String identifier,
    String password, {
    required bool staff,
  }) async {
    final key = identifier.trim().toLowerCase();
    for (final account in demoAccounts.values) {
      if ((staff ? account.username == key : account.email == key) &&
          account.isEmployee == staff &&
          _passwords[account.id] == password) {
        if (!account.active || !account.approved) {
          throw const AppException('Tài khoản đang bị khóa hoặc chờ duyệt.');
        }
        return account;
      }
    }
    throw const AppException('Thông tin đăng nhập không đúng.');
  }

  @override
  Future<Account> register(
    String name,
    String email,
    String password, {
    required bool staff,
    String? username,
  }) async {
    final key = email.trim().toLowerCase();
    final staffName = username?.trim().toLowerCase() ?? '';
    final minimum = staff ? 12 : 8;
    if (name.trim().isEmpty ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(key) ||
        password.length < minimum ||
        (staff && !RegExp(r'^[a-z0-9._-]{3,100}$').hasMatch(staffName))) {
      throw const AppException(
        'Kiểm tra họ tên, email, tên đăng nhập và độ dài mật khẩu.',
      );
    }
    if (demoAccounts.values.any(
      (a) =>
          a.isEmployee == staff &&
          (a.email == key || staff && a.username == staffName),
    )) {
      throw const AppException('Email hoặc tên đăng nhập đã được sử dụng.');
    }
    final id = 'account-${demoAccounts.length + 1}';
    final account = Account(
      id: id,
      email: key,
      name: name.trim(),
      username: staff ? staffName : null,
      role: staff ? AccountRole.staff : AccountRole.customer,
      approved: !staff,
      groupId: staff ? 'DEFAULT_STAFF' : null,
    );
    demoAccounts[id] = account;
    _passwords[id] = password;
    if (staff) _queue(account, AuthLinkPurpose.verifyEmail);
    return account;
  }

  void _queue(Account account, AuthLinkPurpose purpose) {
    _links.removeWhere(
      (_, link) => link.id == account.id && link.message.purpose == purpose,
    );
    final token = List.generate(
      24,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final message = DemoAuthMessage(
      account.email,
      purpose,
      token,
      DateTime.now().add(const Duration(minutes: 30)),
    );
    _links[token] = (id: account.id, message: message);
    _outbox.add(message);
  }

  @override
  Future<void> requestAuthLink(
    String email,
    AuthLinkPurpose purpose, {
    required bool staff,
  }) async {
    final key = email.trim().toLowerCase();
    for (final account in demoAccounts.values) {
      if (account.email == key &&
          account.isEmployee == staff &&
          account.active &&
          (purpose == AuthLinkPurpose.verifyEmail
              ? !account.verified
              : account.verified && account.approved)) {
        _queue(account, purpose);
        return;
      }
    }
  }

  @override
  Future<void> redeemAuthLink(
    String token,
    AuthLinkPurpose purpose, {
    String? password,
  }) async {
    final link = _links[token];
    final account = link == null ? null : demoAccounts[link.id];
    if (link == null ||
        account == null ||
        !account.active ||
        link.message.purpose != purpose ||
        !link.message.expiresAt.isAfter(DateTime.now())) {
      throw const AppException(
        'Liên kết đã hết hạn, đã dùng hoặc không hợp lệ.',
      );
    }
    if (purpose == AuthLinkPurpose.resetPassword) {
      if (password == null || password.length < (account.isEmployee ? 12 : 8)) {
        throw const AppException('Mật khẩu mới quá ngắn.');
      }
      _passwords[account.id] = password;
      demoAccounts[account.id] = account.copyWith(mustChangePassword: false);
    } else {
      demoAccounts[account.id] = account.copyWith(verified: true);
    }
    _links.remove(token);
  }

  @override
  Future<Account> changePassword(
    Account account,
    String current,
    String password,
  ) async {
    final saved = demoAccounts[account.id];
    if (saved?.active != true ||
        _passwords[account.id] != current ||
        password.length < (account.isEmployee ? 12 : 8) ||
        password == current) {
      throw const AppException(
        'Kiểm tra mật khẩu hiện tại và độ dài mật khẩu mới.',
      );
    }
    _passwords[account.id] = password;
    return demoAccounts[account.id] = saved!.copyWith(
      mustChangePassword: false,
    );
  }

  @override
  Future<Account> updateName(Account account, String name) async {
    final saved = demoAccounts[account.id];
    if (saved?.active != true || name.trim().isEmpty) {
      throw const AppException('Họ tên không hợp lệ.');
    }
    return demoAccounts[account.id] = saved!.copyWith(name: name.trim());
  }

  @override
  Future<void> signOut(Account account) async {}
}
