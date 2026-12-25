import 'package:dinpet/dinpet.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_ui.dart';

/// Màn hình chi tiết sản phẩm DinPet:
/// - Album ảnh vuốt (`PageView` + mouse drag + chấm chỉ số + xem phóng to).
/// - Phân loại ngắn gọn chỉ hiện dung lượng/kích cỡ.
/// - Nút `Thêm giỏ` + `Mua ngay` gọn gàng cạnh bộ chọn số lượng.
/// - Thông tin chi tiết, Yêu thích, Sản phẩm liên quan.
/// - Đánh giá có lọc sao/ảnh, ngày, phân loại đã mua, xác minh đã mua, phản hồi cửa hàng.
///   Form viết đánh giá được chuyển sang mục Đơn hàng đã hoàn thành.
class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({super.key});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  Future<_ProductDetailBundle>? _detailFuture;
  String? _loadedId;
  int _quantity = 1;
  int _selectedVariantIndex = 0;

  final PageController _galleryCtrl = PageController();
  int _galleryIndex = 0;

  /// `0`: Tất cả, `-1`: Có ảnh, `1..5`: Lọc theo số sao.
  int _reviewFilter = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = AppRoutes.productId(context);
    if (id != null && id != _loadedId) {
      _loadedId = id;
      _galleryIndex = 0;
      _selectedVariantIndex = 0;
      _quantity = 1;
      _reviewFilter = 0;
      _detailFuture = _loadBundle(id);
    }
  }

  @override
  void dispose() {
    _galleryCtrl.dispose();
    super.dispose();
  }

  Future<_ProductDetailBundle> _loadBundle(String id) async {
    final controller = DinPetScope.read(context);
    final product = await controller.loadProduct(id);
    if (product == null) {
      return const _ProductDetailBundle(product: null);
    }

    final results = await Future.wait([
      controller.loadVariants(id).catchError((_) => const <Product>[]),
      controller
          .loadProducts(categoryId: product.categoryId)
          .catchError((_) => const <Product>[]),
      controller.loadCategories().catchError((_) => const <ProductCategory>[]),
    ]);

    final variants = results[0] as List<Product>;
    final categoryProducts = results[1] as List<Product>;
    final categories = results[2] as List<ProductCategory>;

    final related = categoryProducts
        .where((p) => p.id != product.id)
        .take(8)
        .toList();
    String? categoryName;
    for (final c in categories) {
      if (c.id == product.categoryId) {
        categoryName = c.name;
        break;
      }
    }

    JavaObject? details;
    if (controller.liveMode) {
      try {
        details = await controller.loadJavaProductDetails(id);
      } catch (_) {}
    }

    return _ProductDetailBundle(
      product: product,
      variants: variants,
      related: related,
      categoryName: categoryName,
      javaDetails: details,
    );
  }

  void _retry() {
    final id = _loadedId ?? AppRoutes.productId(context);
    if (id == null) return;
    setState(() {
      _selectedVariantIndex = 0;
      _detailFuture = _loadBundle(id);
    });
  }

  void _addSelectedToCart(
    BuildContext context,
    AppController controller,
    Product selectedProduct, {
    required bool buyNow,
  }) {
    try {
      controller.addToCart(selectedProduct, quantity: _quantity);
      if (buyNow) {
        Navigator.pushNamed(context, AppRoutes.cart);
        return;
      }
      showDinPetToast(
        context,
        'Đã thêm $_quantity × ${dinPetShortVariant(selectedProduct)} vào giỏ',
        avoidBottomNav: true,
        action: SnackBarAction(
          label: 'Xem giỏ',
          textColor: DinPetPalette.accent,
          onPressed: () => Navigator.pushNamed(context, AppRoutes.cart),
        ),
      );
    } catch (e) {
      showDinPetToast(
        context,
        dinPetErrorMessage(e),
        isError: true,
        avoidBottomNav: true,
      );
    }
  }

  void _openImagePreview(String imagePath) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: ColoredBox(
                color: DinPetPalette.paper,
                child: InteractiveViewer(
                  child: DinPetImage(
                    imagePath: imagePath,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Material(
                color: DinPetPalette.ink.withValues(alpha: 0.72),
                shape: const CircleBorder(),
                child: IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.read(context);
    final productId = _loadedId ?? AppRoutes.productId(context);

    return Scaffold(
      backgroundColor: DinPetPalette.canvas,
      appBar: AppBar(
        backgroundColor: DinPetPalette.canvas,
        foregroundColor: DinPetPalette.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leadingWidth: 64,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Center(
            child: _CircleHeaderButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Quay lại',
              onTap: () => Navigator.maybePop(context),
            ),
          ),
        ),
        title: const Text(
          'Chi tiết sản phẩm',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: DinPetPalette.ink,
          ),
        ),
        actions: [
          if (productId != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(
                child: ValueListenableBuilder<Set<String>>(
                  valueListenable:
                      DinPetFeatureBridge.instance.favoritesNotifier,
                  builder: (context, favIds, _) {
                    final fav = favIds.contains(productId);
                    return _CircleHeaderButton(
                      icon: fav
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      iconColor: fav ? DinPetPalette.ctaRed : DinPetPalette.ink,
                      tooltip: fav ? 'Bỏ yêu thích' : 'Yêu thích',
                      onTap: () => toggleDinPetFavorite(
                        context,
                        productId,
                        showFeedback: true,
                      ),
                    );
                  },
                ),
              ),
            ),
          Builder(
            builder: (context) {
              final cartCount = DinPetScope.watch(context).cartCount;
              return Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: _CircleHeaderButton(
                    icon: Icons.shopping_bag_outlined,
                    badgeCount: cartCount,
                    tooltip: 'Giỏ hàng',
                    onTap: () => Navigator.pushNamed(context, AppRoutes.cart),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: _detailFuture == null
          ? const DinPetErrorState(message: 'Không xác định được mã sản phẩm.')
          : FutureBuilder<_ProductDetailBundle>(
              future: _detailFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return DinPetErrorState(
                    message: dinPetErrorMessage(snapshot.error!),
                    onRetry: _retry,
                  );
                }

                final bundle = snapshot.data;
                final product = bundle?.product;
                if (product == null) {
                  return const DinPetEmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Không tìm thấy sản phẩm',
                    subtitle: 'Sản phẩm có thể đã ngừng kinh doanh.',
                  );
                }

                final variants = bundle?.variants ?? const <Product>[];
                final hasVariants = variants.isNotEmpty;
                final safeIdx = hasVariants
                    ? _selectedVariantIndex.clamp(0, variants.length - 1)
                    : 0;
                final selectedProduct =
                    hasVariants ? variants[safeIdx] : product;

                final List<String> gallery;
                if (controller.liveMode) {
                  final rawImgs = bundle?.javaDetails?['images'];
                  final baseOrigin = controller.javaBaseUrl;
                  final resolved = <String>[];
                  if (rawImgs is List) {
                    for (final raw in rawImgs) {
                      final url = dinPetResolveUrl(raw, baseOrigin);
                      if (url != null) resolved.add(url);
                    }
                  }
                  if (resolved.isNotEmpty) {
                    gallery = resolved;
                  } else if (selectedProduct.imageUrl != null &&
                      selectedProduct.imageUrl!.trim().isNotEmpty) {
                    gallery = [selectedProduct.imageUrl!.trim()];
                  } else {
                    gallery = const [];
                  }
                } else {
                  gallery = DinPetFeatureBridge.instance.galleryFor(
                    selectedProduct,
                  );
                }
                final activePrice = selectedProduct.price;
                final activeStock = selectedProduct.stock;
                final inStock = activeStock > 0;
                final maxQty = inStock ? activeStock : 1;

                final reviews = controller.liveMode
                    ? _extractJavaReviews(bundle?.javaDetails)
                    : DinPetFeatureBridge.instance.reviewsFor(product.id);
                final avgRating = reviews.isEmpty
                    ? 0.0
                    : reviews.fold<int>(0, (s, r) => s + r.rating) /
                        reviews.length;

                final filteredReviews = switch (_reviewFilter) {
                  -1 => reviews.where((r) => r.images.isNotEmpty).toList(),
                  >= 1 && <= 5 =>
                    reviews.where((r) => r.rating == _reviewFilter).toList(),
                  _ => reviews,
                };

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      children: [
                        Expanded(
                          child: ListView(
                            padding: EdgeInsets.fromLTRB(
                              AppTheme.spacing,
                              8,
                              AppTheme.spacing,
                              AppTheme.spacing * 1.5,
                            ),
                            children: [
                              _buildGalleryStage(
                                gallery,
                                inStock: inStock,
                                stock: activeStock,
                              ),
                              const SizedBox(height: 16),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      product.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -0.4,
                                            color: DinPetPalette.ink,
                                          ),
                                    ),
                                  ),
                                  if (reviews.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: DinPetPalette.softSurface,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.star_rounded,
                                            color: DinPetPalette.starGold,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${avgRating.toStringAsFixed(1)} (${reviews.length})',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: DinPetPalette.ink,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                formatVnd(activePrice),
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      color: DinPetPalette.primary,
                                    ),
                              ),
                              if (hasVariants) ...[
                                const SizedBox(height: 16),
                                const Text(
                                  'Phân loại',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: DinPetPalette.ink,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: List.generate(variants.length, (i) {
                                    final v = variants[i];
                                    final selected = i == safeIdx;
                                    return Material(
                                      color: selected
                                          ? DinPetPalette.ink
                                          : DinPetPalette.softSurface,
                                      borderRadius: BorderRadius.circular(22),
                                      child: InkWell(
                                        onTap: () => setState(() {
                                          _selectedVariantIndex = i;
                                          _quantity = 1;
                                        }),
                                        borderRadius: BorderRadius.circular(22),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 10,
                                          ),
                                          child: Text(
                                            dinPetShortVariant(v),
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: selected
                                                  ? Colors.white
                                                  : DinPetPalette.ink,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              ],
                              const SizedBox(height: 16),
                              _buildDetailsCard(
                                product: product,
                                selectedProduct: selectedProduct,
                                categoryName: bundle?.categoryName,
                              ),
                              const SizedBox(height: 14),
                              _buildReviewsSection(
                                reviews: reviews,
                                filteredReviews: filteredReviews,
                                avgRating: avgRating,
                              ),
                              if ((bundle?.related ?? const []).isNotEmpty) ...[
                                const SizedBox(height: 18),
                                _buildRelatedProducts(
                                  context,
                                  controller,
                                  bundle!.related,
                                ),
                              ],
                            ],
                          ),
                        ),
                        _buildBottomBar(
                          context,
                          controller: controller,
                          selectedProduct: selectedProduct,
                          inStock: inStock,
                          maxQty: maxQty,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildGalleryStage(
    List<String> gallery, {
    required bool inStock,
    required int stock,
  }) {
    final safeGallery = gallery.isEmpty ? const <String>[''] : gallery;
    final activeIdx = _galleryIndex.clamp(0, safeGallery.length - 1);

    return Container(
      height: 272,
      decoration: BoxDecoration(
        color: DinPetPalette.skyTint,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 210,
            height: 210,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.85),
                width: 14,
              ),
            ),
          ),
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: const {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
                PointerDeviceKind.stylus,
              },
            ),
            child: PageView.builder(
              controller: _galleryCtrl,
              itemCount: safeGallery.length,
              onPageChanged: (i) => setState(() => _galleryIndex = i),
              itemBuilder: (_, i) {
                final path = safeGallery[i];
                return GestureDetector(
                  onTap: path.isNotEmpty ? () => _openImagePreview(path) : null,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 22, 28, 30),
                    child: DinPetImage(
                      imagePath: path.isEmpty ? null : path,
                      fit: BoxFit.contain,
                      cacheWidth: 640,
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(
            top: 14,
            left: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: inStock ? DinPetPalette.paper : DinPetPalette.roseTint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                inStock ? 'Còn $stock' : 'Tạm hết hàng',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: inStock ? DinPetPalette.success : DinPetPalette.ctaRed,
                ),
              ),
            ),
          ),
          if (safeGallery.length > 1) ...[
            Positioned(
              top: 14,
              right: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: DinPetPalette.ink.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${activeIdx + 1}/${safeGallery.length}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 12,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(safeGallery.length, (i) {
                  final active = i == activeIdx;
                  return GestureDetector(
                    onTap: () => _galleryCtrl.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      height: 6,
                      width: active ? 20 : 6,
                      decoration: BoxDecoration(
                        color: active
                            ? DinPetPalette.ink
                            : DinPetPalette.ink.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailsCard({
    required Product product,
    required Product selectedProduct,
    required String? categoryName,
  }) {
    final rows = <(String, String)>[
      if (categoryName != null && categoryName.isNotEmpty)
        ('Danh mục', categoryName),
      if (selectedProduct.sku.isNotEmpty) ('Mã SKU', selectedProduct.sku),
      ('Tồn kho', '${selectedProduct.stock} sản phẩm'),
      ('Đổi trả', 'Hỗ trợ tại tiệm trong 7 ngày'),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DinPetPalette.paper,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Thông tin chi tiết',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: DinPetPalette.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            product.description.isNotEmpty
                ? product.description
                : 'Sản phẩm chính hãng được sử dụng và phân phối trực tiếp tại quầy DinPet.',
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: DinPetPalette.muted,
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: DinPetPalette.softSurface),
          const SizedBox(height: 10),
          ...rows.map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(
                      r.$1,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: DinPetPalette.muted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      r.$2,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: DinPetPalette.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewsSection({
    required List<MockProductReview> reviews,
    required List<MockProductReview> filteredReviews,
    required double avgRating,
  }) {
    final photoCount = reviews.where((r) => r.images.isNotEmpty).length;
    final filters = <(int, String)>[
      (0, 'Tất cả (${reviews.length})'),
      if (photoCount > 0) (-1, 'Có ảnh ($photoCount)'),
      for (var star = 5; star >= 1; star--)
        (star, '$star★ (${reviews.where((r) => r.rating == star).length})'),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DinPetPalette.paper,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Đánh giá (${reviews.length})',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: DinPetPalette.ink,
                  ),
                ),
              ),
              if (reviews.isNotEmpty)
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 18,
                      color: DinPetPalette.starGold,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${avgRating.toStringAsFixed(1)}/5',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: DinPetPalette.ink,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 32,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: filters.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final (value, label) = filters[i];
                  final selected = _reviewFilter == value;
                  return Material(
                    color: selected
                        ? DinPetPalette.ink
                        : DinPetPalette.softSurface,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      onTap: () => setState(() => _reviewFilter = value),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        child: Center(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? Colors.white
                                  : DinPetPalette.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (filteredReviews.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Chưa có đánh giá phù hợp với bộ lọc này.',
                style: TextStyle(fontSize: 13, color: DinPetPalette.muted),
              ),
            )
          else
            ...filteredReviews.map(_buildReviewItem),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: DinPetPalette.skyTint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.rate_review_outlined,
                  size: 16,
                  color: DinPetPalette.primary,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Bạn có thể viết đánh giá trong mục Đơn hàng đã hoàn thành.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: DinPetPalette.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewItem(MockProductReview r) {
    final dt = r.createdAt;
    final dateStr = dt == null ? null : dinPetFormatDate(dt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      r.author,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: DinPetPalette.ink,
                      ),
                    ),
                    if (r.verifiedPurchase)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: DinPetPalette.successTint,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 12,
                              color: DinPetPalette.success,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'Đã mua',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: DinPetPalette.success,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (dateStr != null)
                Text(
                  dateStr,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: DinPetPalette.muted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              ...List.generate(
                5,
                (i) => Icon(
                  i < r.rating
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  size: 15,
                  color: const Color(0xFFF5A623),
                ),
              ),
              if (r.variantLabel != null && r.variantLabel!.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  'Phân loại: ${r.variantLabel}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: DinPetPalette.muted,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 5),
          if (r.title != null && r.title!.isNotEmpty) ...[
            Text(
              r.title!,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: DinPetPalette.ink,
              ),
            ),
            const SizedBox(height: 2),
          ],
          Text(
            r.comment,
            style: const TextStyle(
              fontSize: 13,
              height: 1.45,
              color: DinPetPalette.ink,
            ),
          ),
          if (r.images.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: r.images.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => _openImagePreview(r.images[i]),
                  child: DinPetImage(
                    imagePath: r.images[i],
                    width: 64,
                    height: 64,
                    cacheWidth: 160,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
          if (r.shopReply != null && r.shopReply!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DinPetPalette.softSurface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Phản hồi từ DinPet',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: DinPetPalette.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    r.shopReply!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: DinPetPalette.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1, color: DinPetPalette.softSurface),
        ],
      ),
    );
  }

  Widget _buildRelatedProducts(
    BuildContext context,
    AppController controller,
    List<Product> related,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Sản phẩm liên quan',
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: DinPetPalette.ink,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 218,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: const {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
              },
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: related.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final item = related[i];
                return SizedBox(
                  width: 156,
                  child: DinPetProductCard(
                    product: item,
                    backgroundColor: i.isEven
                        ? DinPetPalette.skyTint
                        : DinPetPalette.softSurface,
                    onTap: () => Navigator.pushNamed(
                      context,
                      AppRoutes.product(item.id),
                    ),
                    onAdd: () {
                      controller.addToCart(item);
                      showDinPetToast(
                        context,
                        'Đã thêm "${item.name}" vào giỏ',
                        avoidBottomNav: true,
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomBar(
    BuildContext context, {
    required AppController controller,
    required Product selectedProduct,
    required bool inStock,
    required int maxQty,
  }) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        10,
        12,
        10 + MediaQuery.of(context).padding.bottom,
      ),
      color: DinPetPalette.canvas,
      child: Row(
        children: [
          Container(
            height: 46,
            decoration: BoxDecoration(
              color: DinPetPalette.softSurface,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: _quantity > 1
                      ? () => setState(() => _quantity--)
                      : null,
                  icon: const Icon(Icons.remove_rounded, size: 17),
                ),
                SizedBox(
                  width: 22,
                  child: Text(
                    '$_quantity',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: DinPetPalette.ink,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: inStock && _quantity < maxQty
                      ? () => setState(() => _quantity++)
                      : null,
                  icon: const Icon(Icons.add_rounded, size: 17),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: inStock
                  ? () => _addSelectedToCart(
                        context,
                        controller,
                        selectedProduct,
                        buyNow: false,
                      )
                  : null,
              style: FilledButton.styleFrom(
                backgroundColor: DinPetPalette.skyTint,
                foregroundColor: DinPetPalette.primary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: const Text(
                'Thêm giỏ',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: inStock
                  ? () => _addSelectedToCart(
                        context,
                        controller,
                        selectedProduct,
                        buyNow: true,
                      )
                  : null,
              style: FilledButton.styleFrom(
                backgroundColor: DinPetPalette.ink,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: const Text(
                'Mua ngay',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<MockProductReview> _extractJavaReviews(JavaObject? details) {
    final raw = details?['reviews'];
    if (raw is! List) return const [];
    final controller = DinPetScope.read(context);
    return raw.whereType<Map>().map((m) {
      final rating = (m['rating'] as num?)?.toInt() ?? 5;
      final author = (m['reviewerName'] ?? m['author'] ?? m['customerName'] ?? 'Khách hàng')
          .toString()
          .trim();
      final title = (m['title'] ?? '').toString().trim();
      final comment = (m['comment'] ?? m['content'] ?? '').toString();
      final variant = (m['variantLabel'] ?? m['variantName'] ?? '')
          .toString()
          .trim();
      final reply = (m['shopReply'] ?? m['adminReply'] ?? m['reply'] ?? '')
          .toString()
          .trim();
      final createdRaw = (m['createdAt'] ?? '').toString().trim();
      final created = createdRaw.isEmpty ? null : DateTime.tryParse(createdRaw);
      final rawIds = m['imageIds'];
      final images = <String>[];
      if (rawIds is List) {
        for (final id in rawIds) {
          final idStr = id?.toString().trim() ?? '';
          if (idStr.isNotEmpty) {
            images.add(controller.javaReviewImageUrl(idStr));
          }
        }
      }
      return MockProductReview(
        id: (m['id'] ?? '').toString(),
        author: author.isEmpty ? 'Khách hàng' : author,
        rating: rating,
        title: title.isEmpty ? null : title,
        comment: comment,
        createdAt: created,
        variantLabel: variant.isEmpty ? null : variant,
        verifiedPurchase: m['verifiedPurchase'] == true,
        images: images,
        shopReply: reply.isEmpty ? null : reply,
      );
    }).toList();
  }
}

class _CircleHeaderButton extends StatelessWidget {
  const _CircleHeaderButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconColor,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? iconColor;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DinPetPalette.softSurface,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Center(
              child: badgeCount > 0
                  ? Badge(
                      backgroundColor: DinPetPalette.ctaRed,
                      label: Text('$badgeCount'),
                      child: Icon(
                        icon,
                        size: 20,
                        color: iconColor ?? DinPetPalette.ink,
                      ),
                    )
                  : Icon(
                      icon,
                      size: 20,
                      color: iconColor ?? DinPetPalette.ink,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductDetailBundle {
  const _ProductDetailBundle({
    required this.product,
    this.variants = const [],
    this.related = const [],
    this.categoryName,
    this.javaDetails,
  });

  final Product? product;
  final List<Product> variants;
  final List<Product> related;
  final String? categoryName;
  final JavaObject? javaDetails;
}
