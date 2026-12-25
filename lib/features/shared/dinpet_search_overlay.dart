import 'dart:async';

import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';

import 'dinpet_ui.dart';

/// Mở overlay tìm kiếm sản phẩm & dịch vụ ngay trên trang hiện tại.
/// - Tự focus ô nhập khi mở.
/// - Hỗ trợ tìm tiếng Việt không dấu.
/// - Chạm sản phẩm -> mở chi tiết sản phẩm; chạm dịch vụ -> mở form Đặt lịch mới.
Future<void> showDinPetSearchOverlay(
  BuildContext context, {
  List<Product> initialProducts = const [],
  List<CareService> initialServices = const [],
  void Function(Product product)? onOpenProduct,
  void Function(CareService service)? onOpenService,
}) {
  final parentContext = context;
  final controller = DinPetScope.read(context);
  final tabScope = DinPetTabScope.maybeOf(context);

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Đóng tìm kiếm',
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (dialogCtx, _, _) => _DinPetSearchOverlay(
      controller: controller,
      initialProducts: initialProducts,
      initialServices: initialServices,
      onClose: () => Navigator.of(dialogCtx).pop(),
      onSelectProduct: (product) {
        Navigator.of(dialogCtx).pop();
        if (onOpenProduct != null) {
          onOpenProduct(product);
          return;
        }
        if (parentContext.mounted) {
          Navigator.pushNamed(parentContext, AppRoutes.product(product.id));
        }
      },
      onSelectService: (service) {
        Navigator.of(dialogCtx).pop();
        if (onOpenService != null) {
          onOpenService(service);
          return;
        }
        if (tabScope != null) {
          tabScope.onSelectRoute(AppRoutes.bookingNew);
        } else if (parentContext.mounted) {
          dinPetNavigate(parentContext, AppRoutes.bookingNew);
        }
      },
    ),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _DinPetSearchOverlay extends StatefulWidget {
  const _DinPetSearchOverlay({
    required this.controller,
    required this.initialProducts,
    required this.initialServices,
    required this.onClose,
    required this.onSelectProduct,
    required this.onSelectService,
  });

  final AppController controller;
  final List<Product> initialProducts;
  final List<CareService> initialServices;
  final VoidCallback onClose;
  final ValueChanged<Product> onSelectProduct;
  final ValueChanged<CareService> onSelectService;

  @override
  State<_DinPetSearchOverlay> createState() => _DinPetSearchOverlayState();
}

class _DinPetSearchOverlayState extends State<_DinPetSearchOverlay> {
  static const _debounceDuration = Duration(milliseconds: 250);

  final _queryCtrl = TextEditingController();
  late List<Product> _products = widget.initialProducts;
  late List<CareService> _services = widget.initialServices;
  List<CareService> _matchedServices = const [];
  List<Product> _matchedProducts = const [];
  Timer? _debounceTimer;
  int _searchToken = 0;
  bool _loading = false;
  String? _loadError;
  String _query = '';
  bool _hasInput = false;

  static const _quickTags = [
    'Tắm spa',
    'Cắt tỉa',
    'Móng',
    'Dầu gội',
    'Đồ chơi',
  ];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = _products.isEmpty && _services.isEmpty;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        widget.controller.loadProducts(),
        widget.controller.loadServices(),
      ]);
      if (!mounted) return;
      setState(() {
        _products = results[0] as List<Product>;
        _services = results[1] as List<CareService>;
        _loading = false;
        if (_query.trim().isNotEmpty) {
          final folded = dinPetFoldVietnamese(_query);
          _matchedServices = _filterServices(folded);
          _matchedProducts = _filterProducts(folded);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_products.isEmpty && _services.isEmpty) {
          _loadError = dinPetErrorMessage(e);
        }
        _loading = false;
      });
    }
  }

  void _onQueryChanged(String value) {
    _debounceTimer?.cancel();
    final token = ++_searchToken;
    final hasInput = value.trim().isNotEmpty;
    if (!hasInput) {
      setState(() {
        _hasInput = false;
        _query = '';
        _matchedServices = const [];
        _matchedProducts = const [];
      });
      return;
    }
    if (_hasInput != hasInput) {
      setState(() => _hasInput = true);
    }
    _debounceTimer = Timer(_debounceDuration, () {
      if (!mounted || token != _searchToken) return;
      _applyQuery(value);
    });
  }

  void _applyQuery(String value) {
    final trimmed = value.trim();
    final folded = dinPetFoldVietnamese(trimmed);
    setState(() {
      _hasInput = trimmed.isNotEmpty;
      _query = trimmed;
      _matchedServices = _filterServices(folded);
      _matchedProducts = _filterProducts(folded);
    });
  }

  void _applyImmediate(String value) {
    _debounceTimer?.cancel();
    _searchToken++;
    _applyQuery(value);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _queryCtrl.dispose();
    super.dispose();
  }

  List<CareService> _filterServices(String foldedQuery) {
    if (foldedQuery.isEmpty) return const [];
    return _services
        .where((s) {
          final hay = dinPetFoldVietnamese('${s.name} ${s.description}');
          return hay.contains(foldedQuery);
        })
        .toList(growable: false);
  }

  List<Product> _filterProducts(String foldedQuery) {
    if (foldedQuery.isEmpty) return const [];
    return _products
        .where((p) {
          final hay = dinPetFoldVietnamese(
            '${p.name} ${p.description} ${p.sku}',
          );
          return hay.contains(foldedQuery);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _query;
    final matchedServices = _matchedServices;
    final matchedProducts = _matchedProducts;
    final hasResults = matchedServices.isNotEmpty || matchedProducts.isNotEmpty;
    final viewHeight = MediaQuery.sizeOf(context).height;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxPanelHeight = (viewHeight - keyboardInset - 24).clamp(240.0, 620.0);

    return Align(
      alignment: Alignment.topCenter,
      child: Material(
        color: DinPetPalette.paper,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.14),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          bottom: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 640,
              maxHeight: maxPanelHeight,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppTheme.spacing,
                    12,
                    8,
                    10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _queryCtrl,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          onChanged: _onQueryChanged,
                          decoration: dinPetInputDecoration(
                            hintText: 'Tìm sản phẩm hoặc dịch vụ spa...',
                            prefixIcon: Icons.search_rounded,
                            suffixIcon: _hasInput
                                ? IconButton(
                                    tooltip: 'Xoá từ khoá',
                                    onPressed: () {
                                      _queryCtrl.clear();
                                      _applyImmediate('');
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                  )
                                : null,
                            radius: 22,
                            fillColor: DinPetPalette.softSurface,
                            focusedColor: DinPetPalette.ink,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Đóng tìm kiếm',
                        onPressed: widget.onClose,
                        icon: const Icon(
                          Icons.close_rounded,
                          color: DinPetPalette.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: DinPetPalette.line),
                Flexible(
                  child: _buildBody(
                    trimmed: trimmed,
                    matchedServices: matchedServices,
                    matchedProducts: matchedProducts,
                    hasResults: hasResults,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody({
    required String trimmed,
    required List<CareService> matchedServices,
    required List<Product> matchedProducts,
    required bool hasResults,
  }) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_loadError != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: DinPetErrorState(message: _loadError!, onRetry: _loadAll),
      );
    }
    if (trimmed.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          AppTheme.spacing,
          16,
          AppTheme.spacing,
          20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Gợi ý nhanh',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: DinPetPalette.muted,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in _quickTags)
                  ActionChip(
                    label: Text(tag),
                    backgroundColor: DinPetPalette.softSurface,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    labelStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: DinPetPalette.ink,
                    ),
                    onPressed: () {
                      _queryCtrl.text = tag;
                      _queryCtrl.selection = TextSelection.collapsed(
                        offset: tag.length,
                      );
                      _applyImmediate(tag);
                    },
                  ),
              ],
            ),
          ],
        ),
      );
    }

    if (!hasResults) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 40,
              color: DinPetPalette.muted,
            ),
            const SizedBox(height: 10),
            const Text(
              'Không tìm thấy kết quả',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: DinPetPalette.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Không có sản phẩm hay dịch vụ khớp với "$trimmed".',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: DinPetPalette.muted,
              ),
            ),
          ],
        ),
      );
    }

    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(
        AppTheme.spacing,
        10,
        AppTheme.spacing,
        18,
      ),
      children: [
        if (matchedServices.isNotEmpty) ...[
          _sectionHeader('Dịch vụ (${matchedServices.length})'),
          ...matchedServices.map(_buildServiceRow),
        ],
        if (matchedServices.isNotEmpty && matchedProducts.isNotEmpty)
          const SizedBox(height: 10),
        if (matchedProducts.isNotEmpty) ...[
          _sectionHeader('Sản phẩm (${matchedProducts.length})'),
          ...matchedProducts.map(_buildProductRow),
        ],
      ],
    );
  }

  Widget _sectionHeader(String label) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 6),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: DinPetPalette.muted,
      ),
    ),
  );

  Widget _buildServiceRow(CareService service) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    leading: Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: DinPetPalette.skyTint,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: DinPetImage(
        imagePath: dinPetServiceImagePath(service),
        fallbackAssetPath: dinPetServiceFallbackAsset(service),
        width: 42,
        height: 42,
        cacheWidth: 120,
        borderRadius: BorderRadius.circular(14),
        fallbackIcon: Icons.spa_outlined,
      ),
    ),
    title: Text(
      service.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: DinPetPalette.ink,
      ),
    ),
    subtitle: Text(
      '${service.durationMinutes} phút • ${formatVnd(service.price)}',
      style: const TextStyle(
        fontSize: 12.5,
        color: DinPetPalette.primary,
        fontWeight: FontWeight.w700,
      ),
    ),
    trailing: const Icon(
      Icons.chevron_right_rounded,
      color: DinPetPalette.muted,
      size: 20,
    ),
    onTap: () => widget.onSelectService(service),
  );

  Widget _buildProductRow(Product product) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    leading: Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: DinPetPalette.softSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: product.imageUrl != null && product.imageUrl!.isNotEmpty
          ? DinPetImage(
              imagePath: product.imageUrl!,
              width: 42,
              height: 42,
              cacheWidth: 100,
              borderRadius: BorderRadius.circular(14),
            )
          : const Icon(
              Icons.shopping_bag_outlined,
              color: DinPetPalette.ink,
              size: 20,
            ),
    ),
    title: Text(
      product.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: DinPetPalette.ink,
      ),
    ),
    subtitle: Text(
      formatVnd(product.price),
      style: const TextStyle(
        fontSize: 12.5,
        color: DinPetPalette.primary,
        fontWeight: FontWeight.w700,
      ),
    ),
    trailing: const Icon(
      Icons.chevron_right_rounded,
      color: DinPetPalette.muted,
      size: 20,
    ),
    onTap: () => widget.onSelectProduct(product),
  );
}
