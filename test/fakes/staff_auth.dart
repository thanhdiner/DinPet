import 'dart:math';

import 'package:dinpet/dinpet.dart';
import 'package:dinpet/data/mock_auth.dart';

import 'staff_contracts.dart';

class StaffAuthFake extends MockAuthRepository implements StaffAccounts {
  final _random = Random.secure();
  final _audit = <PermissionAudit>[];
  static const _system = {'DEFAULT_STAFF', 'RECEPTION', 'CARE'};
  @override
  List<Account> accounts(Access actor, {required bool staff}) {
    if (!actor.administrator) {
      throw const AppException('Bạn không có quyền quản lý tài khoản.');
    }
    return List.unmodifiable(
      demoAccounts.values.where(
        (account) =>
            account.isEmployee == staff &&
            (!staff || account.role == AccountRole.staff || actor.superAdmin),
      ),
    );
  }

  @override
  List<StaffGroup> groups(Access actor) {
    if (!actor.administrator) {
      throw const AppException('Bạn không có quyền quản lý nhóm.');
    }
    return List.unmodifiable(demoGroups.values);
  }

  @override
  List<PermissionAudit> permissionAudit(Access actor) {
    if (!actor.administrator) {
      throw const AppException('Bạn không có quyền xem nhật ký.');
    }
    return List.unmodifiable(_audit.reversed);
  }

  @override
  List<Account> careWorkers(Access actor) {
    if (!actor.allows('appointments.create') &&
        !actor.allows('appointments.edit')) {
      throw const AppException('Bạn không có quyền phân công lịch.');
    }
    return List.unmodifiable(
      demoAccounts.values.where((account) => isCareWorker(account.id)),
    );
  }

  @override
  TemporaryStaffPassword provisionStaff(
    Access actor, {
    required String username,
    required String name,
    required AccountRole role,
    String? groupId,
  }) {
    _requireManager(actor, role);
    final key = username.trim().toLowerCase();
    final assigned = role == AccountRole.staff
        ? groupId ?? 'DEFAULT_STAFF'
        : null;
    if (!RegExp(r'^[a-z0-9._-]{3,100}$').hasMatch(key) ||
        name.trim().isEmpty ||
        demoAccounts.values.any((account) => account.username == key) ||
        (assigned != null && demoGroups[assigned]?.active != true)) {
      throw const AppException(
        'Tên đăng nhập, họ tên hoặc nhóm quyền không hợp lệ.',
      );
    }
    final account = Account(
      id: 'account-${demoAccounts.length + 1}',
      email: '',
      username: key,
      name: name.trim(),
      role: role,
      groupId: assigned,
      mustChangePassword: true,
    );
    return _issueTemporary(actor, account, 'create');
  }

  @override
  TemporaryStaffPassword resetStaffPassword(Access actor, String accountId) {
    final target = demoAccounts[accountId];
    if (target == null || target.id == actor.account?.id || !target.approved) {
      throw const AppException('Không thể đặt lại mật khẩu cho tài khoản này.');
    }
    _requireManager(actor, target.role);
    return _issueTemporary(
      actor,
      target.copyWith(mustChangePassword: true),
      'reset',
    );
  }

  void _requireManager(Access actor, AccountRole role) {
    if (!actor.administrator ||
        !(role == AccountRole.staff ||
            role == AccountRole.admin && actor.superAdmin)) {
      throw const AppException(
        'Bạn không có quyền quản lý vai trò tài khoản này.',
      );
    }
  }

  TemporaryStaffPassword _issueTemporary(
    Access actor,
    Account account,
    String action,
  ) {
    final password = List.generate(
      16,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    demoAccounts[account.id] = account;
    replaceDemoPassword(account.id, password);
    _log(actor, action, account.id);
    return TemporaryStaffPassword(account, password);
  }

  void _log(Access actor, String action, String targetId) {
    _audit.add(
      PermissionAudit(actor.account!.id, action, targetId, DateTime.now()),
    );
  }

  @override
  void setAccount(
    Access actor,
    String id, {
    bool? active,
    bool? approved,
    String? groupId,
  }) {
    final target = demoAccounts[id];
    if (!actor.administrator ||
        target == null ||
        target.id == actor.account?.id ||
        target.role == AccountRole.superAdmin ||
        (target.isAdmin && !actor.superAdmin)) {
      throw const AppException('Bạn không có quyền thay đổi tài khoản này.');
    }
    if (approved == true && target.isEmployee && !target.verified) {
      throw const AppException(
        'Nhân viên cần xác minh email trước khi được duyệt.',
      );
    }
    if (groupId != null &&
        (target.role != AccountRole.staff ||
            demoGroups[groupId]?.active != true)) {
      throw const AppException('Nhóm quyền không hợp lệ.');
    }
    demoAccounts[id] = target.copyWith(
      active: active,
      approved: approved,
      groupId: groupId,
    );
    if (active == false) invalidateDemoLinks(id);
    if (target.isEmployee) {
      if (active != null) _log(actor, active ? 'unlock' : 'lock', id);
      if (approved != null) _log(actor, approved ? 'approve' : 'reject', id);
      if (groupId != null) _log(actor, 'assign', id);
    }
  }

  @override
  void saveGroup(Access actor, StaffGroup group) {
    if (!actor.administrator ||
        (_system.contains(group.id) && !actor.superAdmin)) {
      throw const AppException('Bạn không có quyền chỉnh sửa nhóm này.');
    }
    if (group.id.trim().isEmpty ||
        group.name.trim().isEmpty ||
        group.permissions.any(
          (code) => !permissionActions.entries.any(
            (entry) =>
                entry.value.any((action) => code == '${entry.key}.$action'),
          ),
        )) {
      throw const AppException('Tên hoặc quyền của nhóm không hợp lệ.');
    }
    if (!group.active &&
        (group.id == 'DEFAULT_STAFF' ||
            demoAccounts.values.any(
              (account) => account.groupId == group.id,
            ))) {
      throw const AppException(
        'Hãy chuyển các tài khoản sang nhóm khác trước.',
      );
    }
    demoGroups[group.id] = group;
    _log(actor, 'save-group', group.id);
  }

  @override
  void deleteGroup(Access actor, String groupId) {
    if (!actor.administrator ||
        _system.contains(groupId) ||
        demoAccounts.values.any((account) => account.groupId == groupId)) {
      throw const AppException(
        'Không thể xóa nhóm hệ thống hoặc nhóm còn tài khoản.',
      );
    }
    if (demoGroups.remove(groupId) != null) {
      _log(actor, 'delete-group', groupId);
    }
  }
}
