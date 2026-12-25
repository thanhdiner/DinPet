import 'package:flutter/material.dart';

import '../domain/access.dart';
import 'app_controller.dart';

class AppRoutes {
  static const home = '/';
  static const services = '/dich-vu';
  static const products = '/san-pham';
  static const productPattern = '/san-pham/:id';
  static const cart = '/gio-hang';
  static const orders = '/don-hang';
  static const orderHistory = '/tai-khoan/don-hang';
  static const orderTracking = '/tra-cuu-don';
  static const booking = '/dat-lich';
  static const bookingNew = '/dat-lich?tab=new';
  static const contact = '/lien-he';
  static const chat = '/tro-chuyen';
  static const account = '/tai-khoan';
  static const accountLogin = '/tai-khoan/dang-nhap';
  static const accountRegister = '/tai-khoan/dang-ky';
  static const accountVerify = '/tai-khoan/xac-minh-email';
  static const accountForgot = '/tai-khoan/quen-mat-khau';
  static const accountReset = '/tai-khoan/dat-lai-mat-khau';
  static const accountPassword = '/tai-khoan/doi-mat-khau';
  static const accountProfile = '/tai-khoan/ho-so';
  static const accountAddresses = '/tai-khoan/dia-chi';
  static const accountBookings = '/tai-khoan/lich';
  static const accountSettings = '/tai-khoan/cai-dat';
  static const accountNotifications = '/tai-khoan/thong-bao';
  static const admin = '/admin';
  static const staffLogin = '/admin/login';
  static const staffRegister = '/admin/register';
  static const staffVerify = '/admin/verify-email';
  static const staffForgot = '/admin/forgot-password';
  static const staffReset = '/admin/reset-password';
  static const staffEmail = '/admin/account/email';
  static const staffProfile = '/admin/account/profile';
  static const staffPassword = '/admin/account/password';
  static const staffAccounts = '/admin/accounts';
  static const staffRoles = '/admin/roles';
  static const customerAccounts = '/admin/customer-accounts';
  static const shopSettings = '/admin/settings';
  static const bookingRequests = '/admin/booking-requests';
  static const appointments = '/admin/appointments';
  static const prepayments = '/admin/appointments/prepayments';
  static const customers = '/admin/customers';
  static const pets = '/admin/pets';
  static const adminServices = '/admin/services';
  static const adminProducts = '/admin/products';
  static const productGroups = '/admin/products/groups';
  static const inventory = '/admin/products/inventory';
  static const purchases = '/admin/purchases';
  static const suppliers = '/admin/purchases/suppliers';
  static const sales = '/admin/sales';
  static const onlineOrders = '/admin/online-orders';
  static const coupons = '/admin/coupons';
  static const finance = '/admin/finance';
  static const reviews = '/admin/reviews';
  static const adminContacts = '/admin/contacts';
  static const adminChat = '/admin/chat';
  static const adminNotifications = '/admin/notifications';

  static String product(String id) => '$products/${Uri.encodeComponent(id)}';
  static Uri uri(BuildContext context) =>
      Uri.parse(ModalRoute.of(context)?.settings.name ?? home);

  static String? productId(BuildContext context) {
    final route = uri(context);
    if (route.path == '/san-pham/chi-tiet') return route.queryParameters['id'];
    return route.pathSegments.length == 2 ? route.pathSegments.last : null;
  }

  static const pages = <String, String>{
    home: 'Trang chủ',
    services: 'Dịch vụ',
    products: 'Sản phẩm',
    productPattern: 'Chi tiết sản phẩm',
    cart: 'Giỏ hàng',
    orders: 'Đơn hàng',
    orderHistory: 'Đơn hàng của tôi',
    orderTracking: 'Tra cứu đơn',
    booking: 'Đặt lịch',
    contact: 'Liên hệ',
    chat: 'Trò chuyện',
    account: 'Tài khoản',
    accountLogin: 'Đăng nhập',
    accountRegister: 'Đăng ký',
    accountVerify: 'Xác minh email',
    accountForgot: 'Quên mật khẩu',
    accountReset: 'Đặt lại mật khẩu',
    accountPassword: 'Đổi mật khẩu',
    accountProfile: 'Hồ sơ',
    accountAddresses: 'Sổ địa chỉ',
    accountBookings: 'Lịch của tôi',
    accountSettings: 'Cài đặt tài khoản',
    accountNotifications: 'Thông báo',
    admin: 'Quản lý DinPet',
    staffLogin: 'Đăng nhập nhân viên',
    staffRegister: 'Đăng ký nhân viên',
    staffVerify: 'Xác minh email nhân viên',
    staffForgot: 'Quên mật khẩu',
    staffReset: 'Đặt lại mật khẩu',
    staffEmail: 'Email tài khoản',
    staffProfile: 'Hồ sơ nhân viên',
    staffPassword: 'Đổi mật khẩu nhân viên',
    staffAccounts: 'Tài khoản nhân viên',
    staffRoles: 'Nhóm quyền',
    customerAccounts: 'Tài khoản khách',
    shopSettings: 'Cài đặt tiệm',
    bookingRequests: 'Yêu cầu đặt lịch',
    appointments: 'Lịch hẹn',
    prepayments: 'Đối soát đặt cọc',
    customers: 'Khách hàng',
    pets: 'Thú cưng',
    adminServices: 'Dịch vụ',
    adminProducts: 'Sản phẩm',
    productGroups: 'Nhóm hàng',
    inventory: 'Kho hàng',
    purchases: 'Phiếu nhập',
    suppliers: 'Nhà cung cấp',
    sales: 'Đơn bán',
    onlineOrders: 'Đơn hàng online',
    coupons: 'Mã giảm giá',
    finance: 'Thu tiền',
    reviews: 'Đánh giá',
    adminContacts: 'Liên hệ',
    adminChat: 'Trò chuyện',
    adminNotifications: 'Thông báo nhân viên',
  };

  static String match(Uri uri) {
    if (uri.path == '/admin/' || uri.path == '/admin/home') return admin;
    if (uri.pathSegments.length == 2 && uri.pathSegments.first == 'san-pham') {
      return productPattern;
    }
    return uri.path;
  }

  static const _publicStaff = {
    staffLogin,
    staffRegister,
    staffVerify,
    staffForgot,
    staffReset,
  };
  static const _publicCustomer = {
    accountLogin,
    accountRegister,
    accountForgot,
    accountReset,
    accountVerify,
  };
  static const _adminOnly = {
    staffAccounts,
    staffRoles,
    customerAccounts,
    shopSettings,
  };
  static const _permissions = {
    bookingRequests: 'appointments.create',
    appointments: 'appointments.view',
    prepayments: 'appointments.collect',
    customers: 'customers.view',
    pets: 'pets.view',
    adminServices: 'services.view',
    adminProducts: 'products.view',
    productGroups: 'products.view',
    inventory: 'products.view',
    purchases: 'purchases.view',
    suppliers: 'purchases.view',
    sales: 'sales.view',
    finance: 'finance.view',
    reviews: 'products.view',
    adminContacts: 'customers.view',
    adminChat: 'customers.view',
  };

  static bool isPublicCustomerRoute(String route) =>
      _publicCustomer.contains(route);

  static String? gate(String route, AppController controller) {
    if (!route.startsWith('/admin')) {
      if (!_publicCustomer.contains(route) && controller.customer == null) {
        return accountLogin;
      }
      return null;
    }
    if (_publicStaff.contains(route)) {
      return null;
    }
    if (controller.employee == null) return staffLogin;
    if (controller.employee!.mustChangePassword && route != staffPassword) {
      return staffPassword;
    }
    if (route == staffPassword) return null;
    final access = controller.access;
    final permission = _permissions[route];
    if ((_adminOnly.contains(route) && !access.administrator) ||
        (permission != null && !access.allows(permission))) {
      return '';
    }
    return null;
  }

  static List<String> employeePages(Access access) => [
    if (access.employee)
      for (final path in pages.keys)
        if (path.startsWith('/admin') &&
            !_publicStaff.contains(path) &&
            (!_adminOnly.contains(path) || access.administrator) &&
            (!_permissions.containsKey(path) ||
                access.allows(_permissions[path]!)))
          path,
  ];
}
