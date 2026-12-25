enum AccountRole { customer, staff, admin, superAdmin }

enum AppointmentScope { all, assigned }

const catalogActions = ['view', 'create', 'edit', 'delete', 'export'];
const permissionActions = {
  'appointments': [
    'view',
    'create',
    'edit',
    'complete',
    'cancel',
    'collect',
    'export',
    'reconcile-export',
  ],
  'customers': catalogActions,
  'pets': catalogActions,
  'services': catalogActions,
  'products': [
    'view',
    'create',
    'edit',
    'stock',
    'cost',
    'archive',
    'export',
    'inventory-export',
  ],
  'purchases': ['view', 'edit', 'confirm', 'export'],
  'sales': ['view', 'create', 'cancel', 'discount', 'return', 'export'],
  'finance': ['view', 'cost', 'export'],
};

class Account {
  const Account({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    this.groupId,
    this.verified = false,
    this.active = true,
    this.approved = true,
    this.mustChangePassword = false,
    this.phone = '',
    this.username,
  });

  final String id;
  final String email;
  final String phone;
  final String name;
  final AccountRole role;
  final String? groupId;
  final String? username;
  final bool verified, active, approved, mustChangePassword;

  bool get isEmployee => role != AccountRole.customer;
  bool get isAdmin =>
      role == AccountRole.admin || role == AccountRole.superAdmin;

  Account copyWith({
    String? name,
    String? groupId,
    bool? verified,
    bool? active,
    bool? approved,
    bool? mustChangePassword,
  }) => Account(
    id: id,
    email: email,
    name: name ?? this.name,
    role: role,
    phone: phone,
    username: username,
    groupId: groupId ?? this.groupId,
    verified: verified ?? this.verified,
    active: active ?? this.active,
    approved: approved ?? this.approved,
    mustChangePassword: mustChangePassword ?? this.mustChangePassword,
  );
}

enum AuthLinkPurpose { verifyEmail, resetPassword }

class DemoAuthMessage {
  const DemoAuthMessage(this.email, this.purpose, this.token, this.expiresAt);
  final String email, token;
  final AuthLinkPurpose purpose;
  final DateTime expiresAt;
}

class TemporaryStaffPassword {
  const TemporaryStaffPassword(this.account, this.password);
  final Account account;
  final String password;
}

class PermissionAudit {
  const PermissionAudit(this.actorId, this.action, this.targetId, this.at);
  final String actorId, action, targetId;
  final DateTime at;
}

class StaffGroup {
  StaffGroup({
    required this.id,
    required this.name,
    required Set<String> permissions,
    this.scope = AppointmentScope.all,
    this.active = true,
  }) : permissions = Set.unmodifiable(permissions);

  final String id, name;
  final Set<String> permissions;
  final AppointmentScope scope;
  final bool active;
}

class Access {
  const Access(this.account, [this.group]);
  final Account? account;
  final StaffGroup? group;

  bool get employee =>
      account?.isEmployee == true &&
      account?.active == true &&
      account?.approved == true &&
      account?.mustChangePassword == false;
  bool get administrator => employee && account!.isAdmin;
  bool get superAdmin =>
      administrator && account!.role == AccountRole.superAdmin;
  bool get assignedOnly =>
      !administrator && group?.scope == AppointmentScope.assigned;

  bool allows(String code) {
    final parts = code.split('.');
    if (!employee ||
        parts.length != 2 ||
        !(permissionActions[parts.first]?.contains(parts.last) ?? false)) {
      return false;
    }
    if (administrator) return true;
    if (assignedOnly &&
        parts.first == 'appointments' &&
        !['view', 'complete', 'export'].contains(parts.last)) {
      return false;
    }
    return group?.active == true &&
        group!.permissions.contains('${parts.first}.view') &&
        group!.permissions.contains(code);
  }

  bool seesAppointment(String? assigneeId) =>
      allows('appointments.view') &&
      (!assignedOnly || account?.id == assigneeId);
}
