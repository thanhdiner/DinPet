import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';

import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_ui.dart';

/// Màn hình Sản phẩm yêu thích:
/// - Đồng bộ tức thì với nút trái tim trên danh sách và trang chi tiết.
/// - Cho bỏ yêu thích và thêm giỏ hàng trực tiếp (tự mở sheet chọn biến thể nếu có).
/// - Dữ liệu lưu cục bộ trong phiên (backend Java hiện chưa có API wishlist).
class FavoriteProductsScreen extends StatefulWidget {
  const FavoriteProductsScreen({super.key});

  @override
  State<FavoriteProductsScreen> createState() => _FavoriteProductsScreenState();
}

class _FavoriteProductsScreenState extends State<FavoriteProductsScreen> {
  List<Product> _allProducts = const [];
  bool _loading = true;
  String? _error;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _loadProducts();
    }
  }

  Future<void> _loadProducts() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final controller = DinPetScope.read(context);
      if (controller.liveMode && controller.customer == null) {
        await controller.restoreJavaSession();
      }
      if (!mounted) return;
      final results = await Future.wait([
        controller.loadProducts(),
        if (controller.liveMode && controller.customer != null)
          controller.loadJavaWishlist(),
      ]);
      if (!mounted) return;
      if (results.length > 1) {
        DinPetFeatureBridge.instance
            .replaceFavoriteProducts(results[1] as List<String>);
      }
      setState(() {
        _allProducts = results[0] as List<Product>;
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

  Future<void> _addToCart(Product product) async {
    final controller = DinPetScope.read(context);
    try {
      final variants = await controller.loadVariants(product.id);
      if (!mounted) return;

      if (variants.isEmpty) {
        if (product.stock <= 0) {
          showDinPetToast(context, 'Sản phẩm tạm hết hàng.', isError: true);
          return;
        }
        controller.addToCart(product);
        showDinPetToast(context, 'Đã thêm "${product.name}" vào giỏ.');
        return;
      }

      final chosen = await showModalBottomSheet<Product>(
        context: context,
        showDragHandle: true,
        backgroundColor: DinPetPalette.paper,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chọn phân loại • ${product.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: DinPetPalette.ink,
                ),
              ),
              const SizedBox(height: 12),
              for (final v in variants) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  enabled: v.stock > 0,
                  title: Text(
                    dinPetShortVariant(v),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    v.stock > 0 ? 'Còn ${v.stock}' : 'Hết hàng',
                    style: TextStyle(
                      fontSize: 12,
                      color: v.stock > 0
                          ? DinPetPalette.muted
                          : DinPetPalette.ctaRed,
                    ),
                  ),
                  trailing: Text(
                    formatVnd(v.price),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: DinPetPalette.primary,
                    ),
                  ),
                  onTap: v.stock > 0 ? () => Navigator.pop(ctx, v) : null,
                ),
                const Divider(height: 1, color: DinPetPalette.softSurface),
              ],
            ],
          ),
        ),
      );
      if (chosen != null && mounted) {
        controller.addToCart(chosen);
        showDinPetToast(
          context,
          'Đã thêm "${product.name} (${dinPetShortVariant(chosen)})" vào giỏ.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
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
        leading: Center(
          child: Material(
            color: DinPetPalette.softSurface,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.maybePop(context),
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 18,
                  color: DinPetPalette.ink,
                ),
              ),
            ),
          ),
        ),
        title: const Text(
          'Sản phẩm yêu thích',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? DinPetErrorState(message: _error!, onRetry: _loadProducts)
                : ValueListenableBuilder<Set<String>>(
                    valueListenable:
                        DinPetFeatureBridge.instance.favoritesNotifier,
                    builder: (context, favIds, _) {
                      final items = _allProducts
                          .where((p) => favIds.contains(p.id))
                          .toList(growable: false);

                      if (items.isEmpty) {
                        final controller = DinPetScope.watch(context);
                        final needsLogin =
                            controller.liveMode && controller.customer == null;
                        return DinPetEmptyState(
                          icon: Icons.favorite_border_rounded,
                          title: needsLogin
                              ? 'Đăng nhập để xem sản phẩm yêu thích'
                              : 'Chưa có sản phẩm yêu thích',
                          subtitle: needsLogin
                              ? 'Danh sách yêu thích được lưu đồng bộ theo tài khoản của bạn.'
                              : 'Chạm biểu tượng trái tim trên sản phẩm để lưu lại mua sau.',
                          action: FilledButton(
                            onPressed: () {
                              Navigator.maybePop(context);
                              dinPetNavigate(
                                context,
                                needsLogin
                                    ? AppRoutes.accountLogin
                                    : AppRoutes.products,
                              );
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: DinPetPalette.ink,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: Text(
                              needsLogin ? 'Đăng nhập ngay' : 'Khám phá sản phẩm',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        );
                      }

                      return RefreshIndicator(
                        onRefresh: _loadProducts,
                        child: ListView.separated(
                          padding: EdgeInsets.all(AppTheme.spacing),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final product = items[index];
                            final inStock = product.stock > 0;
                            return Material(
                              color: DinPetPalette.paper,
                              borderRadius: BorderRadius.circular(20),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => Navigator.pushNamed(
                                  context,
                                  AppRoutes.product(product.id),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(14),
                                        child: Container(
                                          color: DinPetPalette.softSurface,
                                          width: 72,
                                          height: 72,
                                          child: DinPetImage(
                                            imagePath: product.imageUrl,
                                            fit: BoxFit.contain,
                                            cacheWidth: 220,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              product.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w800,
                                                color: DinPetPalette.ink,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              formatVnd(product.price),
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w800,
                                                color: DinPetPalette.primary,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                FilledButton.tonalIcon(
                                                  onPressed: inStock
                                                      ? () =>
                                                          _addToCart(product)
                                                      : null,
                                                  style: FilledButton.styleFrom(
                                                    backgroundColor:
                                                        DinPetPalette.skyTint,
                                                    foregroundColor:
                                                        DinPetPalette.primary,
                                                    elevation: 0,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 12,
                                                      vertical: 6,
                                                    ),
                                                    minimumSize: Size.zero,
                                                    tapTargetSize:
                                                        MaterialTapTargetSize
                                                            .shrinkWrap,
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        18,
                                                      ),
                                                    ),
                                                  ),
                                                  icon: const Icon(
                                                    Icons
                                                        .add_shopping_cart_rounded,
                                                    size: 15,
                                                  ),
                                                  label: Text(
                                                    inStock
                                                        ? 'Thêm giỏ'
                                                        : 'Hết hàng',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                const Spacer(),
                                                IconButton(
                                                  tooltip: 'Bỏ yêu thích',
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  onPressed: () =>
                                                      toggleDinPetFavorite(
                                                        context,
                                                        product.id,
                                                      ),
                                                  icon: const Icon(
                                                    Icons.favorite_rounded,
                                                    color: DinPetPalette.ctaRed,
                                                    size: 20,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
