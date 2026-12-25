import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';

import 'dinpet_feature_bridge.dart';

/// Bảng màu và token nhận diện DinPet đồng bộ:
/// xanh trời nhạt làm màu nhấn chính, đen/xám đậm cho chữ & navbar,
/// hồng nhạt chỉ điểm xuyết nhẹ, giữ rõ màu lỗi/thành công.
class DinPetPalette {
  const DinPetPalette._();

  static const Color canvas = Color(0xFFF5FAFB);
  static const Color paper = Color(0xFFFFFFFF);
  static const Color softSurface = Color(0xFFEEF3F6);
  static const Color accent = Color(0xFFA6DEF2);
  static const Color skyTint = Color(0xFFE7F4FC);
  static const Color heroSky = Color(0xFFD9EEF9);
  static const Color roseTint = Color(0xFFF9EBF2);
  static const Color primary = Color(0xFF1F5C7A);
  static const Color primaryDark = Color(0xFF144057);
  static const Color ctaRed = Color(0xFFCD2542);
  static const Color ink = Color(0xFF1A2226);
  static const Color muted = Color(0xFF526772);
  static const Color line = Color(0xFFDCE7EB);
  static const Color success = Color(0xFF1F7A5A);
  static const Color successTint = Color(0xFFE8F6F1);
  static const Color warning = Color(0xFFB45309);
  static const Color starGold = Color(0xFFF5A623);
}

/// Hiển thị thông báo ngắn (toast/snackbar) đồng nhất toàn app:
/// - Tự xóa thông báo cũ trước khi hiện mới (không chồng/xếp hàng).
/// - Dạng floating, tự chừa khoảng dưới tránh bottom nav nổi & bàn phím.
void showDinPetToast(
  BuildContext context,
  String message, {
  bool isError = false,
  bool? avoidBottomNav,
  SnackBarAction? action,
  Duration? duration,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final bottomInset = MediaQuery.maybeViewInsetsOf(context)?.bottom ?? 0;
  final clearNav = avoidBottomNav ?? (DinPetTabScope.maybeOf(context) != null);
  final bottomMargin = (clearNav && bottomInset == 0) ? 92.0 : 16.0;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        action: action,
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? DinPetPalette.ctaRed : DinPetPalette.ink,
        dismissDirection: DismissDirection.horizontal,
        duration: duration ?? Duration(milliseconds: isError ? 3200 : 2200),
        margin: EdgeInsets.fromLTRB(16, 0, 16, bottomMargin),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
}

/// Logo dấu chân DinPet vẽ bằng CustomPainter khớp với `dinpet.svg`.
class DinPetLogoMark extends StatelessWidget {
  const DinPetLogoMark({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _DinPetPawPainter()),
    );
  }
}

class _DinPetPawPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 32.0;
    final bgRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Radius.circular(10.4 * scale),
    );
    canvas.drawRRect(bgRect, Paint()..color = DinPetPalette.accent);

    canvas.save();
    canvas.translate(16 * scale, 16 * scale);
    canvas.rotate(-14 * 3.14159265 / 180);
    canvas.translate(-16 * scale, -16 * scale);

    final pawPaint = Paint()..color = DinPetPalette.ink;

    void drawToe(double cx, double cy) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx * scale, cy * scale),
          width: 3.36 * scale,
          height: 4.0 * scale,
        ),
        pawPaint,
      );
    }

    drawToe(10.48, 14.8);
    drawToe(14.0, 10.64);
    drawToe(18.16, 10.64);
    drawToe(21.68, 14.8);

    final padRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(11.04 * scale, 16.0 * scale, 10.4 * scale, 8.48 * scale),
      Radius.circular(4.2 * scale),
    );
    canvas.drawRRect(padRect, pawPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Phạm vi host giúp `DinPetShell` biết đang nằm trong `DinPetTabShell`
/// để ẩn navbar con (tránh trùng lặp) và chuyển 5 tab chính tức thì (0ms).
class DinPetTabScope extends InheritedWidget {
  const DinPetTabScope({
    super.key,
    required this.onSelectRoute,
    required super.child,
  });

  final bool Function(String route) onSelectRoute;

  static DinPetTabScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DinPetTabScope>();

  /// Nếu đang trong `DinPetTabShell` và [route] thuộc 5 tab chính thì chuyển
  /// trực tiếp trên `IndexedStack`; nếu không trả `false` để caller push route.
  static bool trySelect(BuildContext context, String route) =>
      maybeOf(context)?.onSelectRoute(route) ?? false;

  @override
  bool updateShouldNotify(covariant DinPetTabScope oldWidget) =>
      oldWidget.onSelectRoute != onSelectRoute;
}

/// Thanh bottom navigation persistent dùng chung ở `DinPetTabShell`.
class DinPetPersistentNavBar extends StatelessWidget {
  const DinPetPersistentNavBar({
    super.key,
    required this.currentRoute,
    required this.onSelected,
    this.bookingBadgeCount = 0,
    this.accountBadgeCount = 0,
  });

  final String currentRoute;
  final ValueChanged<int> onSelected;
  final int bookingBadgeCount;
  final int accountBadgeCount;

  int get _selectedIndex {
    final idx = DinPetShell.navItems.indexWhere(
      (item) => item.route == currentRoute,
    );
    return idx >= 0 ? idx : 0;
  }

  @override
  Widget build(BuildContext context) {
    final orderBadgeCount = DinPetScope.watch(context).activeOrderCount;
    return _DinPetFloatingNavBar(
      items: DinPetShell.navItems,
      selectedIndex: _selectedIndex,
      orderBadgeCount: orderBadgeCount,
      bookingBadgeCount: bookingBadgeCount,
      accountBadgeCount: accountBadgeCount,
      onSelected: onSelected,
    );
  }
}

/// Khung điều hướng mobile-first dùng chung cho các màn hình chính của DinPet.
class DinPetShell extends StatelessWidget {
  const DinPetShell({
    super.key,
    required this.currentRoute,
    required this.body,
    this.title,
    this.actions,
    this.floatingActionButton,
    this.showBottomNav = true,
  });

  final String currentRoute;
  final Widget body;
  final String? title;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final bool showBottomNav;

  static const List<({String route, String label, IconData icon, IconData activeIcon})>
  navItems = [
    (
      route: AppRoutes.home,
      label: 'Trang chủ',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    (
      route: AppRoutes.products,
      label: 'Sản phẩm',
      icon: Icons.storefront_outlined,
      activeIcon: Icons.storefront_rounded,
    ),
    (
      route: AppRoutes.booking,
      label: 'Lịch hẹn',
      icon: Icons.spa_outlined,
      activeIcon: Icons.spa_rounded,
    ),
    (
      route: AppRoutes.orders,
      label: 'Đơn hàng',
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long_rounded,
    ),
    (
      route: AppRoutes.account,
      label: 'Tài khoản',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  int get _selectedIndex {
    final idx = navItems.indexWhere((item) => item.route == currentRoute);
    return idx >= 0 ? idx : 0;
  }

  void _navigateTo(BuildContext context, String route) {
    if (route == currentRoute) return;
    if (DinPetTabScope.trySelect(context, route)) return;
    if (route == AppRoutes.home) {
      Navigator.pushNamedAndRemoveUntil(context, route, (r) => false);
    } else {
      Navigator.pushNamed(context, route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);
    final cartCount = controller.cartCount;
    final inTabHost = DinPetTabScope.maybeOf(context) != null;
    final shouldShowBottomNav = showBottomNav && !inTabHost;
    final compactHeader = MediaQuery.sizeOf(context).width < 380;
    final actionIconStyle = compactHeader
        ? IconButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(36, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            iconSize: 21,
          )
        : null;

    return Scaffold(
      backgroundColor: DinPetPalette.canvas,
      appBar: AppBar(
        backgroundColor: DinPetPalette.paper,
        foregroundColor: DinPetPalette.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        titleSpacing: compactHeader ? 12 : AppTheme.spacing,
        title: title != null
            ? Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: DinPetPalette.ink,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DinPetLogoMark(size: compactHeader ? 28 : 32),
                  SizedBox(width: compactHeader ? 6 : 10),
                  Flexible(
                    child: Text(
                      'DinPet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontSize: compactHeader ? 18 : null,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: DinPetPalette.ink,
                      ),
                    ),
                  ),
                ],
              ),
        actions: [
          if (actions != null)
            for (final action in actions!)
              actionIconStyle != null
                  ? IconButtonTheme(
                      data: IconButtonThemeData(style: actionIconStyle),
                      child: action,
                    )
                  : action,
          IconButton(
            style: actionIconStyle,
            tooltip: 'Giỏ hàng',
            onPressed: () => _navigateTo(context, AppRoutes.cart),
            icon: Badge(
              isLabelVisible: cartCount > 0,
              backgroundColor: DinPetPalette.ctaRed,
              label: Text('$cartCount'),
              child: const Icon(Icons.shopping_bag_outlined),
            ),
          ),
          SizedBox(width: compactHeader ? 6 : 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: DinPetPalette.line),
        ),
      ),
      body: SafeArea(bottom: !shouldShowBottomNav, child: body),
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: shouldShowBottomNav
          ? _DinPetFloatingNavBar(
              items: navItems,
              selectedIndex: _selectedIndex,
              orderBadgeCount: controller.activeOrderCount,
              onSelected: (index) =>
                  _navigateTo(context, navItems[index].route),
            )
          : null,
    );
  }
}

/// Floating dark capsule navbar đồng bộ phong cách PawCare:
/// nền `#1A2226` bo tròn hoàn toàn, vòng tròn active `#A6DEF2` trượt mượt
/// giữa 5 tab (không CustomPainter/blur -> 60fps trên mọi màn hình).
class _DinPetFloatingNavBar extends StatefulWidget {
  const _DinPetFloatingNavBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.orderBadgeCount = 0,
    this.bookingBadgeCount = 0,
    this.accountBadgeCount = 0,
  });

  final List<({String route, String label, IconData icon, IconData activeIcon})>
  items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final int orderBadgeCount;
  final int bookingBadgeCount;
  final int accountBadgeCount;

  @override
  State<_DinPetFloatingNavBar> createState() => _DinPetFloatingNavBarState();
}

class _DinPetFloatingNavBarState extends State<_DinPetFloatingNavBar>
    with SingleTickerProviderStateMixin {
  static const double _barHeight = 56;
  static const double _pillSize = 44;
  static const double _innerPadding = 8;
  static const double _maxBarWidth = 608;
  static const Color _barColor = Color(0xFF1A2226);
  static const Color _activePillColor = Color(0xFFA6DEF2);
  static const Color _inactiveIconColor = Color(0xFFC2CFD6);

  late final AnimationController _controller;
  late final Animation<double> _position;
  late double _fromIndex;
  late double _toIndex;

  @override
  void initState() {
    super.initState();
    _fromIndex = widget.selectedIndex.toDouble();
    _toIndex = widget.selectedIndex.toDouble();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..value = 1;
    _position = CurvedAnimation(
      parent: _controller,
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
    );
  }

  @override
  void didUpdateWidget(covariant _DinPetFloatingNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _fromIndex = _currentIndex();
      _toIndex = widget.selectedIndex.toDouble();
      final steps = (_toIndex - _fromIndex).abs().round().clamp(1, 4);
      _controller.duration = Duration(milliseconds: 240 + (steps - 1) * 40);
      _controller.forward(from: 0);
    }
  }

  double _currentIndex() =>
      _fromIndex + (_toIndex - _fromIndex) * _position.value;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final selectedIndex = widget.selectedIndex;

    return RepaintBoundary(
      child: ColoredBox(
        color: DinPetPalette.canvas,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              heightFactor: 1,
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxBarWidth),
                child: Container(
                  height: _barHeight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: _innerPadding,
                  ),
                  decoration: BoxDecoration(
                    color: _barColor,
                    borderRadius: BorderRadius.circular(_barHeight / 2),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final slotWidth = constraints.maxWidth / items.length;
                      final pillTop = (_barHeight - _pillSize) / 2;

                      return Stack(
                        children: [
                          AnimatedBuilder(
                            animation: _position,
                            builder: (_, child) {
                              final x =
                                  slotWidth * (_currentIndex() + 0.5) -
                                  (_pillSize / 2);
                              return Transform.translate(
                                offset: Offset(x, pillTop),
                                child: child,
                              );
                            },
                            child: const SizedBox(
                              width: _pillSize,
                              height: _pillSize,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _activePillColor,
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: List.generate(items.length, (index) {
                              final item = items[index];
                              final selected = index == selectedIndex;
                              final badge = switch (item.route) {
                                AppRoutes.orders => widget.orderBadgeCount,
                                AppRoutes.booking => widget.bookingBadgeCount,
                                AppRoutes.account => widget.accountBadgeCount,
                                _ => 0,
                              };
                              return Expanded(
                                child: _DarkNavTabButton(
                                  icon: selected ? item.activeIcon : item.icon,
                                  label: item.label,
                                  selected: selected,
                                  badgeCount: badge,
                                  activeIconColor: _barColor,
                                  inactiveIconColor: _inactiveIconColor,
                                  onTap: () => widget.onSelected(index),
                                ),
                              );
                            }),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DarkNavTabButton extends StatefulWidget {
  const _DarkNavTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.activeIconColor,
    required this.inactiveIconColor,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color activeIconColor;
  final Color inactiveIconColor;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  State<_DarkNavTabButton> createState() => _DarkNavTabButtonState();
}

class _DarkNavTabButtonState extends State<_DarkNavTabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.selected
        ? widget.activeIconColor
        : (_hovered ? Colors.white : widget.inactiveIconColor);

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: Tooltip(
        message: widget.label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Center(
              child: AnimatedScale(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                scale: _hovered && !widget.selected ? 1.12 : 1.0,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(widget.icon, size: 22, color: color),
                    if (widget.badgeCount > 0)
                      Positioned(
                        top: -5,
                        right: -9,
                        child: Container(
                          constraints: const BoxConstraints(
                            minWidth: 16,
                            minHeight: 16,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: DinPetPalette.ctaRed,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _DinPetFloatingNavBarState._barColor,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            widget.badgeCount > 99
                                ? '99+'
                                : '${widget.badgeCount}',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.0,
                            ),
                          ),
                        ),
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
/// Hiển thị ảnh từ asset hoặc URL với fallback an toàn.
class DinPetImage extends StatelessWidget {
  const DinPetImage({
    super.key,
    this.imagePath,
    this.fallbackAssetPath,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.borderRadius,
    this.fallbackIcon = Icons.pets_rounded,
    this.cacheWidth,
    this.cacheHeight,
  });

  final String? imagePath;
  final String? fallbackAssetPath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final BorderRadius? borderRadius;
  final IconData fallbackIcon;
  final int? cacheWidth;
  final int? cacheHeight;

  @override
  Widget build(BuildContext context) {
    final path = imagePath?.trim();
    Widget child;

    if (path == null || path.isEmpty) {
      child = _buildFallback();
    } else if (path.startsWith('http://') || path.startsWith('https://')) {
      child = Image.network(
        path,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : _buildPlaceholder(),
        errorBuilder: (_, _, _) => _buildFallback(),
      );
    } else {
      child = Image.asset(
        path,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        errorBuilder: (_, _, _) => _buildFallback(),
      );
    }

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: child);
    }
    return child;
  }

  Widget _buildPlaceholder() {
    return Container(
      width: width,
      height: height,
      color: DinPetPalette.skyTint,
    );
  }

  Widget _buildFallback() {
    final fallbackAsset = fallbackAssetPath?.trim();
    if (fallbackAsset != null &&
        fallbackAsset.isNotEmpty &&
        fallbackAsset != imagePath?.trim()) {
      return Image.asset(
        fallbackAsset,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        errorBuilder: (_, _, _) => _buildIconFallback(),
      );
    }
    return _buildIconFallback();
  }

  Widget _buildIconFallback() {
    return Container(
      width: width,
      height: height,
      color: DinPetPalette.skyTint,
      alignment: Alignment.center,
      child: Icon(fallbackIcon, color: DinPetPalette.primary, size: 32),
    );
  }
}

/// Trạng thái lỗi chuẩn với nút thử lại.
class DinPetErrorState extends StatelessWidget {
  const DinPetErrorState({
    super.key,
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(AppTheme.spacing * 1.5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 28,
              backgroundColor: DinPetPalette.roseTint,
              child: Icon(
                Icons.error_outline_rounded,
                color: DinPetPalette.ctaRed,
                size: 30,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: DinPetPalette.ink,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: DinPetPalette.primary,
                ),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Thử lại'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Trạng thái trống chuẩn.
class DinPetEmptyState extends StatelessWidget {
  const DinPetEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(AppTheme.spacing * 1.5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: DinPetPalette.skyTint,
              child: Icon(icon, color: DinPetPalette.primary, size: 32),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: DinPetPalette.ink,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: DinPetPalette.muted,
                ),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Thẻ sản phẩm dùng chung cho Trang chủ và Danh mục sản phẩm.
class DinPetProductCard extends StatelessWidget {
  const DinPetProductCard({
    super.key,
    required this.product,
    required this.onTap,
    required this.onAdd,
    this.showStockBadge = false,
    this.backgroundColor,
  });

  final Product product;
  final VoidCallback onTap;
  final VoidCallback onAdd;
  final bool showStockBadge;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final inStock = product.stock > 0;
    final hasPastelBg = backgroundColor != null;
    final isCutout = product.imageUrl?.contains('-cutout.') == true;
    final image = Padding(
      padding: EdgeInsets.all(isCutout ? 8 : 0),
      child: DinPetImage(
        imagePath: product.imageUrl,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.contain,
        cacheWidth: 420,
        borderRadius: BorderRadius.circular(16),
      ),
    );

    return Material(
      color: backgroundColor ?? DinPetPalette.paper,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: hasPastelBg ? null : Border.all(color: DinPetPalette.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: DinPetPalette.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatVnd(product.price),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: DinPetPalette.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Material(
                    color: DinPetPalette.paper,
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: inStock ? onAdd : null,
                      customBorder: const CircleBorder(),
                      child: Tooltip(
                        message: inStock ? 'Thêm vào giỏ' : 'Hết hàng',
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: Icon(
                            Icons.add_rounded,
                            size: 19,
                            color: inStock
                                ? DinPetPalette.ink
                                : DinPetPalette.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    image,
                    if (showStockBadge)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: inStock
                                ? DinPetPalette.paper
                                : DinPetPalette.roseTint,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            inStock ? 'Còn ${product.stock}' : 'Hết hàng',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: inStock
                                  ? DinPetPalette.ink
                                  : DinPetPalette.ctaRed,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: ValueListenableBuilder<Set<String>>(
                        valueListenable:
                            DinPetFeatureBridge.instance.favoritesNotifier,
                        builder: (context, favIds, _) {
                          final isFav = favIds.contains(product.id);
                          return Material(
                            color: DinPetPalette.paper.withValues(alpha: 0.92),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => toggleDinPetFavorite(
                                context,
                                product.id,
                              ),
                              child: Tooltip(
                                message: isFav ? 'Bỏ yêu thích' : 'Yêu thích',
                                child: SizedBox(
                                  width: 30,
                                  height: 30,
                                  child: Icon(
                                    isFav
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    size: 16,
                                    color: isFav
                                        ? DinPetPalette.ctaRed
                                        : DinPetPalette.muted,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Đồng bộ thêm/bỏ yêu thích: gọi API thật khi `liveMode = true`, hoặc lưu cục bộ khi mock.
Future<void> toggleDinPetFavorite(
  BuildContext context,
  String productId, {
  bool showFeedback = false,
}) async {
  final controller = DinPetScope.read(context);
  final bridge = DinPetFeatureBridge.instance;
  final currentlyFav = bridge.isFavoriteProduct(productId);

  if (controller.liveMode) {
    if (controller.customer == null) {
      showDinPetToast(
        context,
        'Vui lòng đăng nhập để lưu sản phẩm yêu thích.',
      );
      return;
    }
    try {
      final updated = currentlyFav
          ? await controller.removeJavaWishlist(productId)
          : await controller.addJavaWishlist(productId);
      bridge.replaceFavoriteProducts(updated);
      if (showFeedback && context.mounted) {
        showDinPetToast(
          context,
          currentlyFav
              ? 'Đã bỏ khỏi mục yêu thích.'
              : 'Đã thêm sản phẩm vào mục yêu thích.',
          duration: const Duration(seconds: 1),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
    return;
  }

  final added = bridge.toggleFavoriteProduct(productId);
  if (showFeedback && context.mounted) {
    showDinPetToast(
      context,
      added
          ? 'Đã thêm sản phẩm vào mục yêu thích.'
          : 'Đã bỏ khỏi mục yêu thích.',
      duration: const Duration(seconds: 1),
    );
  }
}

/// Chuyển giữa 5 tab chính tức thì khi nằm trong `DinPetTabShell`,
/// hoặc đẩy route bình thường đối với luồng con / deep link độc lập.
void dinPetNavigate(BuildContext context, String route) {
  if (DinPetTabScope.trySelect(context, route)) return;
  if (route == AppRoutes.home) {
    Navigator.pushNamedAndRemoveUntil(context, route, (r) => false);
  } else {
    Navigator.pushNamed(context, route);
  }
}

/// Định dạng ngày `dd/MM/yyyy`.
String dinPetFormatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Định dạng giờ `HH:mm`.
String dinPetFormatTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Định dạng ngày giờ `dd/MM/yyyy • HH:mm`.
String dinPetFormatDateTime(DateTime d) =>
    '${dinPetFormatDate(d)} • ${dinPetFormatTime(d)}';

/// Rút gọn nhãn phân loại sản phẩm (chỉ lấy phần sau dấu `•` / `·` / `-`).
String? dinPetShortVariantLabel(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final parts = trimmed.split(RegExp(r'\s*[•·-]\s*'));
  final last = parts.last.trim();
  return last.isEmpty ? trimmed : last;
}

/// Rút gọn nhãn biến thể hiển thị từ `Product`.
String dinPetShortVariant(Product variant) {
  final label = variant.variantLabel?.trim();
  if (label != null && label.isNotEmpty) {
    return dinPetShortVariantLabel(label) ?? label;
  }
  return dinPetShortVariantLabel(variant.name) ?? variant.name;
}

/// Chuẩn hóa đường dẫn ảnh/resource từ API Java về URL đầy đủ.
String? dinPetResolveUrl(Object? raw, Uri? baseUrl) {
  final s = raw?.toString().trim() ?? '';
  if (s.isEmpty) return null;
  if (s.startsWith('http://') || s.startsWith('https://')) return s;
  return baseUrl?.resolve(s).toString();
}

/// Input decoration đồng nhất kiểu filled bo góc cho các form DinPet.
InputDecoration dinPetInputDecoration({
  String? labelText,
  String? hintText,
  IconData? prefixIcon,
  Widget? suffixIcon,
  double radius = 16,
  Color fillColor = DinPetPalette.softSurface,
  Color focusedColor = DinPetPalette.primary,
  EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 14,
  ),
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(radius),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    counterText: '',
    prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 20),
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: fillColor,
    contentPadding: contentPadding,
    border: border,
    enabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: focusedColor, width: 1.3),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: const BorderSide(color: DinPetPalette.ctaRed, width: 1.1),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: const BorderSide(color: DinPetPalette.ctaRed, width: 1.2),
    ),
  );
}

/// Bỏ dấu tiếng Việt và chuyển chữ thường để tìm kiếm không dấu.
String dinPetFoldVietnamese(String input) {
  var out = input.trim().toLowerCase();
  const replacements = <String, String>{
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  replacements.forEach((ascii, chars) {
    for (var i = 0; i < chars.length; i++) {
      out = out.replaceAll(chars[i], ascii);
    }
  });
  return out;
}

/// Ảnh minh hoạ dự phòng đồng bộ DinPet theo tên dịch vụ.
String dinPetServiceFallbackAsset(CareService service) {
  final name = dinPetFoldVietnamese(service.name);
  if (name.contains('combo')) {
    return 'assets/images/dinpet/spa-combo.webp';
  }
  if (name.contains('mong') || name.contains('ban chan')) {
    return 'assets/images/dinpet/categories/cat-nails.jpg';
  }
  if (name.contains('chai long') || name.contains('go roi')) {
    return 'assets/images/dinpet/categories/cat-deshed.jpg';
  }
  if (name.contains('cat tia') || name.contains('tia long')) {
    return 'assets/images/dinpet/categories/cat-trim.jpg';
  }
  if (name.contains('meo')) {
    return 'assets/images/dinpet/categories/cat-cat.jpg';
  }
  if (name.contains('tam') || name.contains('say')) {
    return 'assets/images/dinpet/categories/cat-bath.jpg';
  }
  return 'assets/images/dinpet/services/featured-1.jpg';
}

/// Chọn ảnh thumbnail cho dịch vụ spa: ưu tiên URL từ backend,
/// nếu chưa có thì dùng ảnh minh hoạ DinPet sẵn có theo loại dịch vụ.
String dinPetServiceImagePath(CareService service) {
  final raw = service.imageUrl?.trim();
  if (raw != null && raw.isNotEmpty) return raw;
  return dinPetServiceFallbackAsset(service);
}

/// Chuyển đổi thông báo lỗi sang tiếng Việt thân thiện.
String dinPetErrorMessage(Object error) {
  if (error is AppException) return error.message;
  return 'Đã xảy ra lỗi, vui lòng thử lại.';
}
