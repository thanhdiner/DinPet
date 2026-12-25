import 'package:dinpet/dinpet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../account/account_screen.dart';
import '../booking/booking_screen.dart';
import '../catalog/products_screen.dart';
import '../chat/chat_screen.dart';
import '../home/home_screen.dart';
import '../orders/orders_screen.dart';
import 'dinpet_feature_bridge.dart';
import 'dinpet_ui.dart';

/// Shell persistent cho 5 tab chính của DinPet.
/// - Dùng `IndexedStack` + lazy caching để chuyển tab tức thì (0ms),
///   không đẩy `MaterialPageRoute` và không rebuild/refetch lại trang cũ.
/// - Đồng bộ hai chiều với `DinPetApp` router (URL thật, reload, back/forward).
class DinPetTabShell extends StatefulWidget {
  const DinPetTabShell({
    super.key,
    this.initialIndex = 0,
    this.tabIndexListenable,
    this.onTabChanged,
  });

  final int initialIndex;
  final ValueListenable<int>? tabIndexListenable;
  final ValueChanged<int>? onTabChanged;

  static const List<String> tabRoutes = [
    AppRoutes.home,
    AppRoutes.products,
    AppRoutes.booking,
    AppRoutes.orders,
    AppRoutes.account,
  ];

  static int? indexForRoute(String route) {
    final uri = Uri.tryParse(route);
    final path = uri?.path ?? route;
    final normalized = switch (path) {
      AppRoutes.accountBookings => AppRoutes.booking,
      AppRoutes.orderHistory || AppRoutes.orderTracking => AppRoutes.orders,
      AppRoutes.accountLogin => AppRoutes.account,
      _ => path,
    };
    final idx = tabRoutes.indexOf(normalized);
    return idx >= 0 ? idx : null;
  }

  static int bookingTabForRoute(String route) {
    final uri = Uri.tryParse(route);
    if (uri?.queryParameters['tab'] == 'new') {
      return BookingScreen.newBookingTabIndex;
    }
    return BookingScreen.myBookingsTabIndex;
  }

  static String routeForIndex(int index) {
    if (index < 0 || index >= tabRoutes.length) return AppRoutes.home;
    return tabRoutes[index];
  }

  @override
  State<DinPetTabShell> createState() => _DinPetTabShellState();
}

class _DinPetTabShellState extends State<DinPetTabShell> {
  late int _currentIndex;
  late final List<bool> _visited;
  int _bookingTabRequest = BookingScreen.myBookingsTabIndex;
  int _bookingTabRequestSeq = 0;
  int _upcomingBookingCount = 0;
  String? _syncedWishlistCustomerId;
  String? _syncedBookingCustomerId;

  @override
  void initState() {
    super.initState();
    final start = widget.tabIndexListenable?.value ?? widget.initialIndex;
    _currentIndex = start.clamp(0, DinPetTabShell.tabRoutes.length - 1);
    _visited = List<bool>.generate(
      DinPetTabShell.tabRoutes.length,
      (i) => i == _currentIndex,
    );
    widget.tabIndexListenable?.addListener(_handleExternalTabChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DinPetScope.watch(context);
    final customerId = controller.customer?.id;

    if (customerId != _syncedBookingCustomerId) {
      _syncedBookingCustomerId = customerId;
      if (customerId == null) {
        _upcomingBookingCount = 0;
        controller.setUnreadNotificationCount(0);
      } else {
        _refreshUpcomingBookings(controller, customerId);
        controller.refreshUnreadNotifications();
      }
    }

    if (!controller.liveMode) return;
    if (customerId == _syncedWishlistCustomerId) return;
    _syncedWishlistCustomerId = customerId;
    if (customerId == null) {
      DinPetFeatureBridge.instance.clearFavoriteProducts();
    } else {
      controller.loadJavaWishlist().then((ids) {
        if (!mounted || _syncedWishlistCustomerId != customerId) return;
        DinPetFeatureBridge.instance.replaceFavoriteProducts(ids);
      }).catchError((_) {});
    }
  }

  Future<void> _refreshUpcomingBookings(
    AppController controller,
    String customerId,
  ) async {
    try {
      final list = await controller.loadBookings();
      if (!mounted || _syncedBookingCustomerId != customerId) return;
      final now = DateTime.now();
      final count = list.where((b) {
        final active = b.status == BookingStatus.held ||
            b.status == BookingStatus.waitlist ||
            b.status == BookingStatus.approved;
        return active && b.request.time.isAfter(now);
      }).length;
      if (count != _upcomingBookingCount) {
        setState(() => _upcomingBookingCount = count);
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant DinPetTabShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabIndexListenable != widget.tabIndexListenable) {
      oldWidget.tabIndexListenable?.removeListener(_handleExternalTabChange);
      widget.tabIndexListenable?.addListener(_handleExternalTabChange);
      _handleExternalTabChange();
    }
  }

  @override
  void dispose() {
    widget.tabIndexListenable?.removeListener(_handleExternalTabChange);
    super.dispose();
  }

  void _handleExternalTabChange() {
    final next = widget.tabIndexListenable?.value;
    if (next == null || next == _currentIndex) return;
    if (next < 0 || next >= DinPetTabShell.tabRoutes.length) return;
    setState(() {
      _visited[next] = true;
      _currentIndex = next;
    });
  }

  void _switchToTab(int index, {int? bookingTab}) {
    if (index < 0 || index >= DinPetTabShell.tabRoutes.length) return;
    final tabChanged = index != _currentIndex;
    if (!tabChanged && bookingTab == null) return;
    setState(() {
      if (bookingTab != null) {
        _bookingTabRequest = bookingTab;
        _bookingTabRequestSeq++;
      }
      _visited[index] = true;
      _currentIndex = index;
    });
    if (tabChanged) {
      widget.onTabChanged?.call(index);
    }
  }

  void _selectTab(int index) {
    _switchToTab(
      index,
      bookingTab: index == 2 ? BookingScreen.myBookingsTabIndex : null,
    );
  }

  bool _selectRoute(String route) {
    final idx = DinPetTabShell.indexForRoute(route);
    if (idx == null) return false;
    _switchToTab(
      idx,
      bookingTab: idx == 2 ? DinPetTabShell.bookingTabForRoute(route) : null,
    );
    return true;
  }

  Widget _buildTab(int index) => switch (index) {
    0 => const HomeScreen(),
    1 => const ProductsScreen(),
    2 => BookingScreen(
      requestedTab: _bookingTabRequest,
      tabRequestId: _bookingTabRequestSeq,
    ),
    3 => const OrdersScreen(),
    4 => const AccountScreen(),
    _ => const SizedBox.shrink(),
  };

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);
    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _currentIndex != 0) {
          _selectTab(0);
        }
      },
      child: DinPetTabScope(
        onSelectRoute: _selectRoute,
        child: Scaffold(
          backgroundColor: DinPetPalette.canvas,
          body: IndexedStack(
            index: _currentIndex,
            children: List.generate(
              DinPetTabShell.tabRoutes.length,
              (i) => _visited[i] ? _buildTab(i) : const SizedBox.shrink(),
            ),
          ),
          floatingActionButton: FloatingActionButton(
            heroTag: 'dinpet-chat-fab',
            mini: true,
            tooltip: 'Chat hỗ trợ',
            backgroundColor: DinPetPalette.ink,
            foregroundColor: Colors.white,
            elevation: 3,
            shape: const CircleBorder(),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const ChatScreen()),
            ),
            child: const Icon(Icons.support_agent_rounded, size: 22),
          ),
          bottomNavigationBar: DinPetPersistentNavBar(
            currentRoute: DinPetTabShell.tabRoutes[_currentIndex],
            bookingBadgeCount: _upcomingBookingCount,
            accountBadgeCount: controller.unreadNotificationCount,
            onSelected: _selectTab,
          ),
        ),
      ),
    );
  }
}
