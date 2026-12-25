import 'package:dinpet/dinpet.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../catalog/favorite_products_screen.dart';
import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_search_overlay.dart';
import '../shared/dinpet_ui.dart';

/// Trang chủ DinPet: Hero Spa, nhóm dịch vụ nhanh, cam kết, dịch vụ nổi bật và sản phẩm tại tiệm.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<void> _loadFuture;
  List<CareService> _services = const [];
  List<ProductCategory> _categories = const [];
  List<Product> _products = const [];
  Booking? _upcomingBooking;
  Order? _latestOrder;
  String? _selectedCategoryId;
  String? _lastCustomerId;
  bool _initialized = false;

  static const List<({String title, String image, String query})> _quickCategories = [
    (
      title: 'Tắm spa',
      image: 'assets/images/dinpet/categories/cat-bath.jpg',
      query: 'tắm',
    ),
    (
      title: 'Cắt tỉa lông',
      image: 'assets/images/dinpet/categories/cat-trim.jpg',
      query: 'cắt',
    ),
    (
      title: 'Chăm sóc móng',
      image: 'assets/images/dinpet/categories/cat-nails.jpg',
      query: 'móng',
    ),
    (
      title: 'Spa cho mèo',
      image: 'assets/images/dinpet/categories/cat-cat.jpg',
      query: 'mèo',
    ),
    (
      title: 'Chải lông rụng',
      image: 'assets/images/dinpet/categories/cat-deshed.jpg',
      query: 'chải',
    ),
    (
      title: 'Combo trọn gói',
      image: 'assets/images/dinpet/spa-combo.webp',
      query: 'combo',
    ),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DinPetScope.read(context);
    final customerId = controller.customer?.id;
    if (!_initialized) {
      _initialized = true;
      _lastCustomerId = customerId;
      _loadFuture = _fetchData();
      return;
    }
    if (customerId != _lastCustomerId) {
      _lastCustomerId = customerId;
      _fetchActivitySummary(controller);
    }
  }

  Future<void> _fetchData() async {
    final controller = DinPetScope.read(context);
    final results = await Future.wait([
      controller.loadServices(),
      controller.loadCategories(),
      controller.loadProducts(categoryId: _selectedCategoryId),
    ]);
    if (!mounted) return;
    setState(() {
      _services = results[0] as List<CareService>;
      _categories = results[1] as List<ProductCategory>;
      _products = results[2] as List<Product>;
    });
    await _fetchActivitySummary(controller);
  }

  Future<void> _fetchActivitySummary(AppController controller) async {
    if (controller.customer == null) {
      if (!mounted) return;
      setState(() {
        _upcomingBooking = null;
        _latestOrder = null;
      });
      return;
    }
    final bookingsFuture = controller
        .loadBookings()
        .catchError((_) => const <Booking>[]);
    final ordersFuture = controller
        .loadOrders()
        .catchError((_) => const <Order>[]);
    final results = await Future.wait([bookingsFuture, ordersFuture]);
    if (!mounted) return;

    final now = DateTime.now();
    final upcoming = (results[0] as List<Booking>)
        .where((b) {
          final active = b.status == BookingStatus.held ||
              b.status == BookingStatus.waitlist ||
              b.status == BookingStatus.approved;
          return active && b.request.time.isAfter(now);
        })
        .toList()
      ..sort((a, b) => a.request.time.compareTo(b.request.time));

    final orders = (results[1] as List<Order>).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    setState(() {
      _upcomingBooking = upcoming.isNotEmpty ? upcoming.first : null;
      _latestOrder = orders.isNotEmpty ? orders.first : null;
    });
  }

  Future<void> _filterProducts(String? categoryId) async {
    setState(() => _selectedCategoryId = categoryId);
    try {
      final controller = DinPetScope.read(context);
      final products = await controller.loadProducts(categoryId: categoryId);
      if (!mounted) return;
      setState(() => _products = products);
    } catch (e) {
      if (!mounted) return;
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);
    final unreadCount = controller.unreadNotificationCount;

    return DinPetShell(
      currentRoute: AppRoutes.home,
      actions: [
        IconButton(
          tooltip: 'Tìm kiếm',
          onPressed: () => showDinPetSearchOverlay(
            context,
            initialProducts: _selectedCategoryId == null ? _products : const [],
            initialServices: _services,
          ),
          icon: const Icon(Icons.search_rounded),
        ),
        ValueListenableBuilder<Set<String>>(
          valueListenable: DinPetFeatureBridge.instance.favoritesNotifier,
          builder: (context, favIds, _) => IconButton(
            tooltip: 'Sản phẩm yêu thích',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const FavoriteProductsScreen(),
              ),
            ),
            icon: Badge(
              isLabelVisible: favIds.isNotEmpty,
              backgroundColor: DinPetPalette.ctaRed,
              label: Text('${favIds.length}'),
              child: const Icon(Icons.favorite_border_rounded),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Thông báo',
          onPressed: () => Navigator.pushNamed(
            context,
            AppRoutes.accountNotifications,
          ).then((_) {
            if (!mounted) return;
            controller.refreshUnreadNotifications();
          }),
          icon: Badge(
            isLabelVisible: unreadCount > 0,
            backgroundColor: DinPetPalette.ctaRed,
            label: Text(unreadCount > 99 ? '99+' : '$unreadCount'),
            child: const Icon(Icons.notifications_none_rounded),
          ),
        ),
      ],
      body: RefreshIndicator(
        onRefresh: _fetchData,
        child: FutureBuilder<void>(
          future: _loadFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                _services.isEmpty &&
                _products.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError && _services.isEmpty && _products.isEmpty) {
              return DinPetErrorState(
                message: dinPetErrorMessage(snapshot.error!),
                onRetry: () => setState(() => _loadFuture = _fetchData()),
              );
            }

            return ListView(
              padding: EdgeInsets.only(bottom: AppTheme.spacing * 2),
              children: [
                _buildHero(context),
                const SizedBox(height: 18),
                _buildQuickCategories(context),
                const SizedBox(height: 22),
                _buildFeaturedServices(context),
                const SizedBox(height: 22),
                _buildProductsSection(context, controller),
                if (_upcomingBooking != null || _latestOrder != null) ...[
                  const SizedBox(height: 22),
                  _buildActivityFooter(context),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) {
    return const _PawCareHeroCarousel();
  }

  Widget _buildQuickCategories(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Danh mục',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: DinPetPalette.ink,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => dinPetNavigate(context, AppRoutes.bookingNew),
                child: const Text('Xem tất cả ›'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 46,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: const {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
                PointerDeviceKind.stylus,
              },
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
              itemCount: _quickCategories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final item = _quickCategories[index];
                final isFirst = index == 0;
                return Material(
                  color: isFirst
                      ? DinPetPalette.ink
                      : DinPetPalette.softSurface,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    onTap: () => dinPetNavigate(context, AppRoutes.bookingNew),
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 6, 15, 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DinPetImage(
                            imagePath: item.image,
                            width: 34,
                            height: 34,
                            cacheWidth: 100,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.title,
                            style: TextStyle(
                              color: isFirst ? Colors.white : DinPetPalette.ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFeaturedServices(BuildContext context) {
    final preview = _services.take(4).toList();
    const cardColors = [
      DinPetPalette.skyTint,
      DinPetPalette.softSurface,
      DinPetPalette.skyTint,
      DinPetPalette.roseTint,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Dịch vụ nổi bật',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: DinPetPalette.ink,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => dinPetNavigate(context, AppRoutes.bookingNew),
                style: TextButton.styleFrom(
                  foregroundColor: DinPetPalette.primary,
                ),
                child: const Text('Đặt lịch ›'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (preview.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
            child: const Text(
              'Chưa có dịch vụ khả dụng.',
              style: TextStyle(color: DinPetPalette.muted),
            ),
          )
        else
          SizedBox(
            height: 148,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                  PointerDeviceKind.stylus,
                },
              ),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
                itemCount: preview.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final service = preview[index];
                  final bg = cardColors[index % cardColors.length];
                  final img = dinPetServiceImagePath(service);

                  return Material(
                    color: bg,
                    borderRadius: BorderRadius.circular(22),
                    child: InkWell(
                      onTap: () => dinPetNavigate(context, AppRoutes.bookingNew),
                      borderRadius: BorderRadius.circular(22),
                      child: SizedBox(
                        width: 214,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2.5,
                                      ),
                                    ),
                                    child: DinPetImage(
                                      imagePath: img,
                                      fallbackAssetPath:
                                          dinPetServiceFallbackAsset(service),
                                      cacheWidth: 140,
                                      borderRadius: BorderRadius.circular(24),
                                      fallbackIcon: Icons.spa_outlined,
                                    ),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: DinPetPalette.paper,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      '${service.durationMinutes} phút',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: DinPetPalette.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              Text(
                                service.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                  color: DinPetPalette.ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      formatVnd(service.price),
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: DinPetPalette.primary,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: DinPetPalette.ink,
                                    ),
                                    child: const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildProductsSection(
    BuildContext context,
    AppController controller,
  ) {
    final preview = _products.take(6).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Sản phẩm tại tiệm',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: DinPetPalette.ink,
                  ),
                ),
              ),
              TextButton(
                onPressed: () =>
                    dinPetNavigate(context, AppRoutes.products),
                style: TextButton.styleFrom(
                  foregroundColor: DinPetPalette.primary,
                ),
                child: const Text('Xem tất cả ›'),
              ),
            ],
          ),
        ),
        if (_categories.isNotEmpty) ...[
          const SizedBox(height: 6),
          SizedBox(
            height: 36,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                  PointerDeviceKind.stylus,
                },
              ),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
                children: [
                  _buildFilterPill(
                    label: 'Tất cả',
                    selected: _selectedCategoryId == null,
                    onTap: () => _filterProducts(null),
                  ),
                  ..._categories.map(
                    (cat) => _buildFilterPill(
                      label: cat.name,
                      selected: _selectedCategoryId == cat.id,
                      onTap: () => _filterProducts(cat.id),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (preview.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
            child: const Text(
              'Không có sản phẩm trong nhóm này.',
              style: TextStyle(color: DinPetPalette.muted),
            ),
          )
        else
          Padding(
            padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
            child: Column(
              children: [
                for (var i = 0; i < preview.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 0.72,
                          child: DinPetProductCard(
                            product: preview[i],
                            backgroundColor: (i ~/ 2).isEven
                                ? DinPetPalette.skyTint
                                : DinPetPalette.softSurface,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.product(preview[i].id),
                            ),
                            onAdd: () {
                              controller.addToCart(preview[i]);
                              showDinPetToast(
                                context,
                                'Đã thêm "${preview[i].name}" vào giỏ',
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: i + 1 < preview.length
                            ? AspectRatio(
                                aspectRatio: 0.72,
                                child: DinPetProductCard(
                                  product: preview[i + 1],
                                  backgroundColor: (i ~/ 2).isEven
                                      ? DinPetPalette.softSurface
                                      : DinPetPalette.roseTint,
                                  onTap: () => Navigator.pushNamed(
                                    context,
                                    AppRoutes.product(preview[i + 1].id),
                                  ),
                                  onAdd: () {
                                    controller.addToCart(preview[i + 1]);
                                    showDinPetToast(
                                      context,
                                      'Đã thêm "${preview[i + 1].name}" vào giỏ',
                                    );
                                  },
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildFilterPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? DinPetPalette.ink : DinPetPalette.softSurface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : DinPetPalette.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _bookingServiceText(Booking booking) {
    if (booking.serviceName.isNotEmpty) return booking.serviceName;
    final matched = _services
        .where((s) => booking.request.serviceIds.contains(s.id))
        .map((s) => s.name)
        .toList(growable: false);
    if (matched.isNotEmpty) return matched.join(', ');
    return 'Dịch vụ spa';
  }

  String _bookingStatusLabel(BookingStatus status) => switch (status) {
    BookingStatus.held => 'Đang giữ chỗ',
    BookingStatus.waitlist => 'Danh sách chờ',
    BookingStatus.approved => 'Đã xác nhận',
    BookingStatus.completed => 'Đã xong',
    BookingStatus.rejected => 'Đã huỷ',
    BookingStatus.expired => 'Hết hạn',
  };

  String _orderStatusLabel(OrderStatus status) => switch (status) {
    OrderStatus.pending => 'Chờ xác nhận',
    OrderStatus.confirmed => 'Đã xác nhận',
    OrderStatus.packing => 'Đang chuẩn bị',
    OrderStatus.readyPickup => 'Chờ nhận tại tiệm',
    OrderStatus.shipping => 'Đang giao',
    OrderStatus.completed => 'Hoàn thành',
    OrderStatus.cancelled => 'Đã huỷ',
  };

  Widget _buildActivityCard({
    required IconData icon,
    required Color iconBg,
    required String sectionLabel,
    required String statusLabel,
    required Color statusBg,
    required Color statusFg,
    required String title,
    required String subtitle,
    String? trailingAmount,
    required VoidCallback onTap,
  }) {
    return Material(
      color: DinPetPalette.paper,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: iconBg,
                ),
                child: Icon(icon, size: 21, color: DinPetPalette.ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          sectionLabel,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: DinPetPalette.muted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              statusLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: statusFg,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: DinPetPalette.ink,
                            ),
                          ),
                        ),
                        if (trailingAmount != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            trailingAmount,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: DinPetPalette.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: DinPetPalette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right_rounded,
                color: DinPetPalette.muted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActivityFooter(BuildContext context) {
    final booking = _upcomingBooking;
    final order = _latestOrder;
    if (booking == null && order == null) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppTheme.spacing),
      child: Column(
        children: [
          if (booking != null)
            _buildActivityCard(
              icon: Icons.spa_outlined,
              iconBg: DinPetPalette.skyTint,
              sectionLabel: 'Lịch hẹn sắp tới',
              statusLabel: _bookingStatusLabel(booking.status),
              statusBg: booking.status == BookingStatus.approved
                  ? DinPetPalette.successTint
                  : DinPetPalette.skyTint,
              statusFg: booking.status == BookingStatus.approved
                  ? DinPetPalette.success
                  : DinPetPalette.primary,
              title: '${booking.request.petName} (${booking.request.species})',
              subtitle:
                  '${_bookingServiceText(booking)} • ${dinPetFormatTime(booking.request.time)} ${dinPetFormatDate(booking.request.time)}',
              onTap: () => dinPetNavigate(context, AppRoutes.booking),
            ),
          if (booking != null && order != null) const SizedBox(height: 10),
          if (order != null)
            _buildActivityCard(
              icon: Icons.receipt_long_outlined,
              iconBg: DinPetPalette.softSurface,
              sectionLabel: 'Đơn gần nhất',
              statusLabel: _orderStatusLabel(order.status),
              statusBg: order.status == OrderStatus.completed
                  ? DinPetPalette.successTint
                  : order.status == OrderStatus.cancelled
                      ? DinPetPalette.roseTint
                      : DinPetPalette.skyTint,
              statusFg: order.status == OrderStatus.completed
                  ? DinPetPalette.success
                  : order.status == OrderStatus.cancelled
                      ? DinPetPalette.ctaRed
                      : DinPetPalette.primary,
              title: '#${order.code}',
              trailingAmount: formatVnd(order.total),
              subtitle: order.lines.isEmpty
                  ? dinPetFormatDate(order.createdAt)
                  : '${order.lines.first.product.name}${order.lines.length > 1 ? ' +${order.lines.length - 1} món' : ''} • ${dinPetFormatDate(order.createdAt)}',
              onTap: () => dinPetNavigate(context, AppRoutes.orders),
            ),
        ],
      ),
    );
  }
}

/// Hero kiểu PawCare: nền trời mây gợn sóng, badge tròn nổi quanh thú cưng,
/// 3 slide có dot indicator và nút pill đen kèm vòng tròn pastel bên trái.
class _PawCareHeroCarousel extends StatefulWidget {
  const _PawCareHeroCarousel();

  @override
  State<_PawCareHeroCarousel> createState() => _PawCareHeroCarouselState();
}

class _PawCareHeroCarouselState extends State<_PawCareHeroCarousel> {
  final PageController _pageCtrl = PageController();
  int _index = 0;

  static const _slides = <({
    String title,
    String cta,
    String route,
    String image,
    Color bgTop,
    Color bgBottom,
    Alignment alignment,
  })>[
    (
      title: 'Spa & Chăm Sóc\nThông Minh',
      cta: 'Đặt lịch ngay',
      route: AppRoutes.bookingNew,
      image: 'assets/images/dinpet/categories/cat-cat.jpg',
      bgTop: Color(0xFF93D4EE),
      bgBottom: Color(0xFFBDE6F7),
      alignment: Alignment(0, -0.35),
    ),
    (
      title: 'Cá Nhân Hóa\nTheo Hồ Sơ Bé',
      cta: 'Xem dịch vụ',
      route: AppRoutes.bookingNew,
      image: 'assets/images/dinpet/categories/cat-bath.jpg',
      bgTop: Color(0xFFF6CBB3),
      bgBottom: Color(0xFFFBE1D2),
      alignment: Alignment(0, -0.25),
    ),
    (
      title: 'Đủ Phụ Kiện &\nThức Ăn Chính Hãng',
      cta: 'Khám phá ngay',
      route: AppRoutes.products,
      image: 'assets/images/dinpet/categories/cat-nails.jpg',
      bgTop: Color(0xFFC8BFF2),
      bgBottom: Color(0xFFE5E0FA),
      alignment: Alignment(0, -0.32),
    ),
  ];

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_index];

    return Container(
      margin: EdgeInsets.fromLTRB(
        AppTheme.spacing,
        AppTheme.spacing,
        AppTheme.spacing,
        0,
      ),
      decoration: BoxDecoration(
        color: DinPetPalette.paper,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: DinPetPalette.line),
      ),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 222,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                  PointerDeviceKind.stylus,
                },
              ),
              child: PageView.builder(
                controller: _pageCtrl,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                final s = _slides[i];
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [s.bgTop, s.bgBottom],
                        ),
                      ),
                    ),
                    // Họa tiết đám mây cắt sóng trắng ở đáy đúng phong cách PawCare.
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: -1,
                      height: 44,
                      child: CustomPaint(painter: _CloudWavePainter()),
                    ),
                    // Dấu chân viền trắng mờ phía trên phải.
                    Positioned(
                      top: 12,
                      right: 16,
                      child: Transform.rotate(
                        angle: 0.25,
                        child: const Icon(
                          Icons.pets_rounded,
                          size: 62,
                          color: Color(0x40FFFFFF),
                        ),
                      ),
                    ),
                    // Nhãn DinPet nổi góc trên trái.
                    Positioned(
                      top: 14,
                      left: 16,
                      child: Row(
                        children: [
                          const Text(
                            'Din',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: DinPetPalette.ink,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x99FFFFFF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Pet',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: DinPetPalette.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Ảnh thú cưng bo tròn mềm ở trung tâm.
                    Align(
                      alignment: const Alignment(0, 0.22),
                      child: Container(
                        width: 158,
                        height: 158,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        child: DinPetImage(
                          imagePath: s.image,
                          fit: BoxFit.cover,
                          alignment: s.alignment,
                          cacheWidth: 420,
                          borderRadius: BorderRadius.circular(79),
                        ),
                      ),
                    ),
                    // 3 icon tròn bay quanh ảnh: đều bấm được và có hiệu ứng hover.
                    Positioned(
                      left: 26,
                      top: 66,
                      child: _FloatingIconDot(
                        icon: Icons.spa_outlined,
                        tooltip: 'Đặt lịch spa',
                        onTap: () =>
                            dinPetNavigate(context, AppRoutes.bookingNew),
                      ),
                    ),
                    Positioned(
                      right: 26,
                      top: 84,
                      child: ValueListenableBuilder<Set<String>>(
                        valueListenable:
                            DinPetFeatureBridge.instance.favoritesNotifier,
                        builder: (context, favIds, _) {
                          final count = favIds.length;
                          final hasFav = count > 0;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              _FloatingIconDot(
                                icon: hasFav
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                iconColor: hasFav ? DinPetPalette.ctaRed : null,
                                tooltip: 'Sản phẩm yêu thích ($count)',
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const FavoriteProductsScreen(),
                                  ),
                                ),
                              ),
                              if (hasFav)
                                Positioned(
                                  right: -3,
                                  top: -3,
                                  child: IgnorePointer(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: DinPetPalette.ctaRed,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '$count',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                    Positioned(
                      left: 42,
                      bottom: 42,
                      child: _FloatingIconDot(
                        icon: Icons.inventory_2_outlined,
                        tooltip: 'Xem sản phẩm',
                        onTap: () =>
                            dinPetNavigate(context, AppRoutes.products),
                      ),
                    ),
                  ],
                );
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Dot indicator hình pill (bấm trực tiếp để chuyển slide).
                Row(
                  children: List.generate(_slides.length, (i) {
                    final active = i == _index;
                    return GestureDetector(
                      onTap: () => _pageCtrl.animateToPage(
                        i,
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          height: 6,
                          width: active ? 22 : 6,
                          decoration: BoxDecoration(
                            color: active
                                ? DinPetPalette.ink
                                : DinPetPalette.line,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                Text(
                  slide.title,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                    height: 1.12,
                    letterSpacing: -0.6,
                    color: DinPetPalette.ink,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    // Nút pill tối + animation nút tròn pastel & mũi tên khi hover/tap.
                    Expanded(
                      child: _HeroActionPill(
                        label: slide.cta,
                        onTap: () => dinPetNavigate(context, slide.route),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Material(
                      color: DinPetPalette.canvas,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: () {
                          final next = (_index + 1) % _slides.length;
                          _pageCtrl.animateToPage(
                            next,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                          );
                        },
                        customBorder: const CircleBorder(),
                        child: const SizedBox(
                          width: 48,
                          height: 48,
                          child: Tooltip(
                            message: 'Slide tiếp theo',
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              color: DinPetPalette.ink,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroActionPill extends StatefulWidget {
  const _HeroActionPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_HeroActionPill> createState() => _HeroActionPillState();
}

class _HeroActionPillState extends State<_HeroActionPill>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  late final AnimationController _ambientCtrl;

  @override
  void initState() {
    super.initState();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            scale: _pressed ? 0.97 : 1.0,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  color: _hovered
                      ? const Color(0xFF253137)
                      : DinPetPalette.ink,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Hiệu ứng ánh sáng lướt (shimmer gleam) lặp lại tự động.
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: _ambientCtrl,
                        builder: (_, _) {
                          final slide = (_ambientCtrl.value * 2.4) - 1.2;
                          return FractionalTranslation(
                            translation: Offset(slide, 0),
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                    stops: const [0.35, 0.5, 0.65],
                                    colors: [
                                      Colors.white.withValues(alpha: 0),
                                      Colors.white.withValues(alpha: 0.14),
                                      Colors.white.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Row(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          width: 42,
                          height: 42,
                          margin: EdgeInsets.only(left: _hovered ? 8 : 4),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFFB5E8F7),
                                Color(0xFFF7D6E4),
                              ],
                            ),
                          ),
                          child: const Icon(
                            Icons.pets_rounded,
                            size: 19,
                            color: DinPetPalette.ink,
                          ),
                        ),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: Text(
                              widget.label,
                              key: ValueKey(widget.label),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        // Mũi tên » nhích nhịp nhàng sang phải theo chu kỳ.
                        AnimatedBuilder(
                          animation: _ambientCtrl,
                          builder: (_, child) {
                            final dx = (1 -
                                    ((_ambientCtrl.value - 0.5).abs() * 2)) *
                                4.0;
                            return Padding(
                              padding: EdgeInsets.only(
                                right: (_hovered ? 10 : 14),
                              ),
                              child: Transform.translate(
                                offset: Offset(dx, 0),
                                child: child,
                              ),
                            );
                          },
                          child: Icon(
                            Icons.double_arrow_rounded,
                            size: 18,
                            color: _hovered
                                ? Colors.white
                                : const Color(0xD9FFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingIconDot extends StatefulWidget {
  const _FloatingIconDot({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  State<_FloatingIconDot> createState() => _FloatingIconDotState();
}

class _FloatingIconDotState extends State<_FloatingIconDot> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            scale: _hovered ? 1.12 : 1.0,
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: DinPetPalette.paper,
              ),
              child: Icon(
                widget.icon,
                size: 18,
                color: widget.iconColor ??
                    (_hovered ? DinPetPalette.primary : DinPetPalette.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CloudWavePainter extends CustomPainter {
  const _CloudWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.42)
      ..quadraticBezierTo(w * 0.08, h * 0.92, w * 0.18, h * 0.48)
      ..quadraticBezierTo(w * 0.28, h * 0.08, w * 0.40, h * 0.52)
      ..quadraticBezierTo(w * 0.52, h * 0.95, w * 0.64, h * 0.46)
      ..quadraticBezierTo(w * 0.76, h * 0.04, w * 0.88, h * 0.50)
      ..quadraticBezierTo(w * 0.95, h * 0.80, w, h * 0.36)
      ..lineTo(w, h)
      ..close();

    canvas.drawPath(
      path,
      Paint()..color = DinPetPalette.paper,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
