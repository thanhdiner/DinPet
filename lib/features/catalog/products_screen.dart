import 'package:dinpet/dinpet.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_ui.dart';

enum _ProductSort { defaultOrder, priceAsc, priceDesc }

const _kPillFill = DinPetPalette.softSurface;
const _kActiveDark = DinPetPalette.ink;
const _kPastelCardColors = [
  DinPetPalette.skyTint,
  DinPetPalette.softSurface,
  DinPetPalette.softSurface,
  DinPetPalette.roseTint,
];

/// Màn hình danh mục sản phẩm DinPet với tìm kiếm, lọc nhóm hàng và sắp xếp giá.
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  static const int _pageSize = 12;

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  List<ProductCategory> _categories = const [];
  List<Product> _products = const [];
  String? _selectedCategoryId;
  _ProductSort _sort = _ProductSort.defaultOrder;
  int _visibleCount = _pageSize;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_handleScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _loadInitial();
    }
  }

  @override
  void dispose() {
    _scrollCtrl
      ..removeListener(_handleScroll)
      ..dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (_loading || _loadingMore || _visibleCount >= _products.length) return;
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 180) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _visibleCount >= _products.length) return;
    setState(() => _loadingMore = true);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;
    setState(() {
      _visibleCount = (_visibleCount + _pageSize).clamp(0, _products.length);
      _loadingMore = false;
    });
  }

  void _scrollToTop() {
    if (_scrollCtrl.hasClients && _scrollCtrl.offset > 0) {
      _scrollCtrl.jumpTo(0);
    }
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final controller = DinPetScope.read(context);
      final results = await Future.wait([
        controller.loadCategories(),
        controller.loadProducts(
          query: _searchCtrl.text.trim(),
          categoryId: _selectedCategoryId,
        ),
        if (controller.liveMode && controller.customer != null)
          controller.loadJavaWishlist(),
      ]);
      if (!mounted) return;
      if (results.length > 2) {
        DinPetFeatureBridge.instance
            .replaceFavoriteProducts(results[2] as List<String>);
      }
      setState(() {
        _categories = results[0] as List<ProductCategory>;
        _products = _applySort(results[1] as List<Product>);
        _visibleCount = _pageSize;
        _loadingMore = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = dinPetErrorMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _reloadProducts() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final controller = DinPetScope.read(context);
      final list = await controller.loadProducts(
        query: _searchCtrl.text.trim(),
        categoryId: _selectedCategoryId,
      );
      if (!mounted) return;
      setState(() {
        _products = _applySort(list);
        _visibleCount = _pageSize;
        _loadingMore = false;
        _loading = false;
      });
      _scrollToTop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = dinPetErrorMessage(e);
        _loading = false;
      });
    }
  }

  List<Product> _applySort(List<Product> source) {
    final copy = List<Product>.from(source);
    switch (_sort) {
      case _ProductSort.priceAsc:
        copy.sort((a, b) => a.price.compareTo(b.price));
      case _ProductSort.priceDesc:
        copy.sort((a, b) => b.price.compareTo(a.price));
      case _ProductSort.defaultOrder:
        break;
    }
    return copy;
  }

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.read(context);

    return DinPetShell(
      currentRoute: AppRoutes.products,
      title: 'Sản phẩm tại tiệm',
      body: Column(
        children: [
          Container(
            color: DinPetPalette.paper,
            padding: EdgeInsets.fromLTRB(
              AppTheme.spacing,
              12,
              AppTheme.spacing,
              14,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _reloadProducts(),
                        decoration: InputDecoration(
                          hintText: 'Tìm lược, dầu gội, đồ chơi...',
                          hintStyle: const TextStyle(
                            color: DinPetPalette.muted,
                            fontSize: 14,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: DinPetPalette.muted,
                          ),
                          suffixIcon: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _searchCtrl,
                            builder: (_, value, _) => value.text.isNotEmpty
                                ? IconButton(
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      _reloadProducts();
                                    },
                                    icon: const Icon(
                                      Icons.clear_rounded,
                                      color: DinPetPalette.muted,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          filled: true,
                          fillColor: _kPillFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    PopupMenuButton<_ProductSort>(
                      tooltip: 'Sắp xếp',
                      initialValue: _sort,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      color: DinPetPalette.paper,
                      onSelected: (value) {
                        setState(() {
                          _sort = value;
                          _products = _applySort(_products);
                          _visibleCount = _pageSize;
                        });
                        _scrollToTop();
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: _ProductSort.defaultOrder,
                          child: Text('Mặc định'),
                        ),
                        PopupMenuItem(
                          value: _ProductSort.priceAsc,
                          child: Text('Giá thấp đến cao'),
                        ),
                        PopupMenuItem(
                          value: _ProductSort.priceDesc,
                          child: Text('Giá cao đến thấp'),
                        ),
                      ],
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _kPillFill,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Icon(
                          Icons.swap_vert_rounded,
                          color: _kActiveDark,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_categories.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 38,
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(
                        dragDevices: const {
                          PointerDeviceKind.touch,
                          PointerDeviceKind.mouse,
                          PointerDeviceKind.trackpad,
                        },
                      ),
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _CategoryPill(
                              label: 'Tất cả',
                              selected: _selectedCategoryId == null,
                              onTap: () {
                                setState(() => _selectedCategoryId = null);
                                _reloadProducts();
                              },
                            ),
                          ),
                          ..._categories.map(
                            (cat) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _CategoryPill(
                                label: cat.name,
                                selected: _selectedCategoryId == cat.id,
                                onTap: () {
                                  setState(() => _selectedCategoryId = cat.id);
                                  _reloadProducts();
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _buildBody(context, controller),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppController controller) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return DinPetErrorState(message: _error!, onRetry: _loadInitial);
    }
    if (_products.isEmpty) {
      return DinPetEmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'Không tìm thấy sản phẩm phù hợp',
        subtitle: 'Thử từ khóa khác hoặc xóa bộ lọc để xem toàn bộ quầy hàng.',
        action: FilledButton(
          onPressed: () {
            _searchCtrl.clear();
            setState(() {
              _selectedCategoryId = null;
              _sort = _ProductSort.defaultOrder;
            });
            _reloadProducts();
          },
          style: FilledButton.styleFrom(
            backgroundColor: _kActiveDark,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          child: const Text(
            'Xóa bộ lọc',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _reloadProducts,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final crossAxisCount = constraints.maxWidth >= 900
              ? 4
              : constraints.maxWidth >= 600
              ? 3
              : 2;
          final displayedCount = _visibleCount.clamp(0, _products.length);
          final remaining = _products.length - displayedCount;
          final hasMore = remaining > 0;

          return CustomScrollView(
            controller: _scrollCtrl,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  AppTheme.spacing,
                  AppTheme.spacing,
                  AppTheme.spacing,
                  12,
                ),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final product = _products[index];
                      return DinPetProductCard(
                        product: product,
                        showStockBadge: true,
                        backgroundColor:
                            _kPastelCardColors[index % _kPastelCardColors.length],
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.product(product.id),
                        ),
                        onAdd: () {
                          controller.addToCart(product);
                          showDinPetToast(
                            context,
                            'Đã thêm "${product.name}" vào giỏ',
                          );
                        },
                      );
                    },
                    childCount: displayedCount,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.68,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  child: Column(
                    children: [
                      Text(
                        hasMore
                            ? 'Đang hiển thị $displayedCount / ${_products.length} sản phẩm'
                            : 'Đã hiển thị tất cả ${_products.length} sản phẩm',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: DinPetPalette.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (hasMore) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 44,
                          child: FilledButton(
                            onPressed: _loadingMore ? null : _loadMore,
                            style: FilledButton.styleFrom(
                              backgroundColor: _kActiveDark,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: _kPillFill,
                              disabledForegroundColor: _kActiveDark,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 26,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: _loadingMore
                                ? const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: _kActiveDark,
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Đang tải...',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  )
                                : Text(
                                    'Xem thêm ($remaining sản phẩm)',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _kActiveDark : _kPillFill,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : DinPetPalette.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
