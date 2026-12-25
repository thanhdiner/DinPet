import 'package:flutter/material.dart';

import 'data/demo_catalog.dart';
import 'dinpet.dart';
import 'features/dinpet_features.dart';
import 'features/shared/dinpet_tab_shell.dart';
import 'features/shared/dinpet_ui.dart';
import 'url_strategy_stub.dart'
    if (dart.library.js_interop) 'url_strategy_web.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!DinPetApp.usesLiveApi) await DemoCatalog.load();
  configureDinPetUrlStrategy();
  runApp(createDinPetApp());
}

DinPetApp createDinPetApp({AppController? controller}) => DinPetApp(
  controller: controller,
  tabShellBuilder: (_, tabIndex, onTabChanged) =>
      DinPetTabShell(tabIndexListenable: tabIndex, onTabChanged: onTabChanged),
  screens: {
    AppRoutes.home: (_) => const DinPetTabShell(),
    AppRoutes.products: (_) => const ProductsScreen(),
    AppRoutes.productPattern: (_) => const ProductDetailScreen(),
    AppRoutes.cart: (_) => const CartScreen(),
    AppRoutes.orders: (_) => const OrdersScreen(),
    AppRoutes.booking: (_) => const BookingScreen(),
    AppRoutes.account: (_) => const AccountScreen(),
    AppRoutes.accountLogin: (_) => const AccountLoginScreen(),
    AppRoutes.accountProfile: (_) => const CustomerProfileScreen(),
    AppRoutes.accountAddresses: (_) => const CustomerProfileScreen(
      initialSection: CustomerProfileSection.addresses,
    ),
    AppRoutes.accountPassword: (_) => const CustomerProfileScreen(
      initialSection: CustomerProfileSection.password,
    ),
    AppRoutes.accountSettings: (_) => const CustomerProfileScreen(
      initialSection: CustomerProfileSection.notifications,
    ),
    AppRoutes.accountNotifications: (_) => const CustomerProfileScreen(
      initialSection: CustomerProfileSection.notifications,
    ),
    AppRoutes.staffLogin: (_) => const Scaffold(
      body: DinPetEmptyState(
        icon: Icons.admin_panel_settings_outlined,
        title: 'Ứng dụng dành riêng cho khách hàng',
        subtitle:
            'Nhân viên & Quản trị vui lòng sử dụng trang quản trị web DinPet.',
      ),
    ),
  },
);
