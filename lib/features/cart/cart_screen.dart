import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';

import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_ui.dart';
import '../shared/sepay_qr_dialog.dart';

/// Màn hình giỏ hàng: chọn từng món/tất cả, xóa hàng loạt, kiểm tra tồn kho,
/// đồng bộ tài khoản, phân biệt rõ live API Java và chế độ Mock.
class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _couponCtrl = TextEditingController();

  Fulfillment _fulfillment = Fulfillment.pickup;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  String _shippingZone = 'INNER';
  List<CustomerAddress> _javaAddresses = const [];
  CustomerAddress? _selectedJavaAddress;
  bool _loadingAddresses = false;
  int _couponDiscount = 0;
  int? _couponSubtotal;
  String? _couponNotice;
  bool _submitting = false;
  String? _lastCustomerId;
  bool _initializedCustomerSync = false;

  final Set<String> _selectedKeys = <String>{};
  final Set<String> _knownCartKeys = <String>{};

  void _syncCartSelection(List<CartLine> items) {
    final currentKeys = items.map((e) => e.key).toSet();
    _selectedKeys.removeWhere((k) => !currentKeys.contains(k));
    _knownCartKeys.removeWhere((k) => !currentKeys.contains(k));
    for (final key in currentKeys) {
      if (_knownCartKeys.add(key)) {
        _selectedKeys.add(key);
      }
    }
  }

  Future<void> _loadLiveAddresses() async {
    final controller = DinPetScope.read(context);
    if (!controller.liveMode || controller.customer == null) return;
    setState(() => _loadingAddresses = true);
    try {
      final raw = await controller.loadJavaAddresses();
      if (!mounted) return;
      final mapped = raw.map(CustomerAddress.fromJson).toList();
      CustomerAddress? def;
      if (mapped.isNotEmpty) {
        def = mapped.firstWhere(
          (a) => a.id == _selectedJavaAddress?.id,
          orElse: () =>
              mapped.firstWhere((a) => a.isDefault, orElse: () => mapped.first),
        );
      }
      setState(() {
        _javaAddresses = mapped;
        _selectedJavaAddress = def;
        if (def != null) {
          _nameCtrl.text = def.recipientName;
          _phoneCtrl.text = def.phone;
          _addressCtrl.text = def.formattedAddress;
        }
        _loadingAddresses = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingAddresses = false);
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
  }

  void _syncCustomerState(AppController controller) {
    final customer = controller.customer;
    final customerId = customer?.id;
    if (_initializedCustomerSync && customerId == _lastCustomerId) return;
    _initializedCustomerSync = true;
    _lastCustomerId = customerId;

    _javaAddresses = const [];
    _selectedJavaAddress = null;
    _couponDiscount = 0;
    _couponSubtotal = null;
    _couponNotice = null;

    if (customer == null) {
      _nameCtrl.clear();
      _phoneCtrl.clear();
      _addressCtrl.clear();
      return;
    }

    _nameCtrl.text = customer.name;
    if (controller.liveMode) {
      _phoneCtrl.text = customer.phone;
      _addressCtrl.clear();
      _loadLiveAddresses();
    } else {
      final def = DinPetFeatureBridge.instance.defaultAddressFor(customer.id);
      if (def != null) {
        _nameCtrl.text = def.recipientName;
        _phoneCtrl.text = def.phone;
        _addressCtrl.text = def.formattedAddress;
      } else {
        _phoneCtrl.text = customer.phone;
        _addressCtrl.clear();
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DinPetScope.read(context);
    _syncCustomerState(controller);
    _syncCartSelection(controller.cart);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _noteCtrl.dispose();
    _couponCtrl.dispose();
    super.dispose();
  }

  void _setQuantity(AppController controller, CartLine item, int nextQty) {
    try {
      controller.setCartQuantity(item.key, nextQty);
    } catch (e) {
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
  }

  Future<void> _confirmBulkDelete(AppController controller) async {
    final count = _selectedKeys.length;
    if (count == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa sản phẩm đã chọn?'),
        content: Text('Xóa $count sản phẩm khỏi giỏ hàng?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: DinPetPalette.ctaRed),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final toRemove = _selectedKeys.toList(growable: false);
      controller.removeCartLines(toRemove);
      setState(() {
        _selectedKeys.clear();
        _couponDiscount = 0;
        _couponSubtotal = null;
        _couponNotice = null;
      });
      showDinPetToast(context, 'Đã xóa $count sản phẩm khỏi giỏ.');
    } catch (e) {
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
  }

  Future<void> _applyCoupon(int selectedSubtotal) async {
    final code = _couponCtrl.text.trim();
    if (code.isEmpty) {
      setState(() {
        _couponDiscount = 0;
        _couponSubtotal = null;
        _couponNotice = null;
      });
      return;
    }
    if (selectedSubtotal <= 0) {
      showDinPetToast(
        context,
        'Vui lòng chọn ít nhất 1 sản phẩm trước khi áp dụng mã.',
        isError: true,
      );
      return;
    }
    try {
      final discount = await DinPetScope.read(context).previewCoupon(code);
      if (!mounted) return;
      final capped = discount.clamp(0, selectedSubtotal);
      setState(() {
        _couponDiscount = capped;
        _couponSubtotal = selectedSubtotal;
        _couponNotice = capped > 0
            ? 'Áp dụng mã ${code.toUpperCase()}: giảm ${formatVnd(capped)}'
            : 'Mã không có giá trị giảm cho đơn này.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _couponDiscount = 0;
        _couponSubtotal = null;
        _couponNotice = dinPetErrorMessage(e);
      });
    }
  }

  Future<void> _submitOrder(List<CartLine> selectedItems) async {
    if (selectedItems.isEmpty) {
      showDinPetToast(
        context,
        'Vui lòng chọn ít nhất 1 sản phẩm để đặt đơn.',
        isError: true,
      );
      return;
    }
    final controller = DinPetScope.read(context);
    final isLive = controller.liveMode;
    final fulfillment = _fulfillment;
    final isDelivery = fulfillment == Fulfillment.delivery;

    if (isLive && isDelivery && controller.customer == null) {
      showDinPetToast(
        context,
        'Vui lòng đăng nhập để giao hàng từ sổ địa chỉ.',
        isError: true,
      );
      return;
    }
    if (isLive && isDelivery && _selectedJavaAddress == null) {
      showDinPetToast(
        context,
        'Vui lòng chọn địa chỉ giao hàng từ sổ địa chỉ.',
        isError: true,
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    try {
      final sandboxSepay =
          isLive &&
          !isDelivery &&
          controller.sepaySandboxEnabled &&
          _paymentMethod == PaymentMethod.sepay;
      final paymentMethod = isLive
          ? (isDelivery || sandboxSepay
                ? PaymentMethod.sepay
                : PaymentMethod.cash)
          : _paymentMethod;

      final order = await controller.checkout(
        CheckoutDetails(
          name: (isLive && isDelivery)
              ? _selectedJavaAddress!.recipientName
              : _nameCtrl.text.trim(),
          phone: (isLive && isDelivery)
              ? _selectedJavaAddress!.phone
              : _phoneCtrl.text.trim(),
          address: fulfillment == Fulfillment.pickup
              ? 'Nhận trực tiếp tại tiệm DinPet'
              : (isLive
                    ? _selectedJavaAddress!.formattedAddress
                    : _addressCtrl.text.trim()),
          notes: _noteCtrl.text.trim(),
          fulfillment: fulfillment,
          paymentMethod: paymentMethod,
          couponCode: (_couponDiscount > 0 && _couponCtrl.text.trim().isNotEmpty)
              ? _couponCtrl.text.trim().toUpperCase()
              : null,
          addressId: (isLive && isDelivery) ? _selectedJavaAddress!.id : null,
          shippingZone: (isLive && isDelivery) ? _shippingZone : null,
        ),
        sandbox: sandboxSepay,
        lineKeys: selectedItems.map((e) => e.key),
      );
      if (!mounted) return;
      setState(() {
        _couponDiscount = 0;
        _couponSubtotal = null;
        _couponNotice = null;
        _couponCtrl.clear();
      });

      var paidViaSepay = false;
      if (sandboxSepay) {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('SePay Sandbox (Backend Test)'),
            content: Text(
              'Đơn hàng ${order.code} • ${formatVnd(order.total)}.\nXác nhận thanh toán mô phỏng trên backend test (không gọi ngân hàng thật)?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Để sau'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(
                  backgroundColor: DinPetPalette.success,
                ),
                child: const Text('Xác nhận SePay Sandbox'),
              ),
            ],
          ),
        );
        if (confirm == true) {
          await controller.confirmJavaSandboxOrder(order.code);
          paidViaSepay = true;
        }
      } else if (!controller.liveMode && paymentMethod == PaymentMethod.sepay) {
        paidViaSepay = await SepayQrDialog.show(
          context,
          referenceCode: order.code,
          amount: order.total,
          description: 'Thanh toán đơn hàng ${order.code}',
        );
        if (paidViaSepay) {
          controller.simulateOnlinePayment(order.code);
        }
      }

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Đặt đơn thành công'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Mã đơn hàng: ${order.code}'),
              const SizedBox(height: 6),
              Text('Tổng tiền: ${formatVnd(order.total)}'),
              const SizedBox(height: 4),
              Text(
                'Thanh toán: ${paidViaSepay ? "Đã xác nhận SePay QR (mock)" : _paymentLabel(paymentMethod)}',
              ),
              const SizedBox(height: 8),
              Text(
                controller.liveMode
                    ? (isDelivery
                          ? 'Đơn đã được tạo trên máy chủ Java (SEPAY chờ thanh toán).'
                          : 'Đơn đã được tạo trên máy chủ Java (nhận & thanh toán tại tiệm).')
                    : 'Đơn thử nghiệm (mock) đã lưu cục bộ.',
                style: const TextStyle(fontSize: 13, color: DinPetPalette.muted),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pushReplacementNamed(context, AppRoutes.orders);
              },
              style: FilledButton.styleFrom(
                backgroundColor: DinPetPalette.primary,
              ),
              child: const Text('Xem đơn hàng'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _pickSavedAddress(Account customer) async {
    final isLive = DinPetScope.read(context).liveMode;
    final list = isLive
        ? _javaAddresses
        : DinPetFeatureBridge.instance.addressesFor(customer.id);
    if (list.isEmpty) {
      showDinPetToast(context, 'Chưa có địa chỉ nào trong sổ địa chỉ.');
      return;
    }
    final picked = await showModalBottomSheet<CustomerAddress>(
      context: context,
      showDragHandle: true,
      backgroundColor: DinPetPalette.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Chọn địa chỉ giao hàng',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: DinPetPalette.ink,
              ),
            ),
            const SizedBox(height: 10),
            for (final addr in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.location_on_outlined,
                  color: DinPetPalette.primary,
                ),
                title: Text(
                  '${addr.recipientName} • ${addr.phone}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  addr.formattedAddress,
                  style: const TextStyle(fontSize: 12.5),
                ),
                trailing: (isLive
                        ? _selectedJavaAddress?.id == addr.id
                        : addr.isDefault)
                    ? const Icon(
                        Icons.check_circle_rounded,
                        color: DinPetPalette.primary,
                        size: 18,
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, addr),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isLive) _selectedJavaAddress = picked;
        _nameCtrl.text = picked.recipientName;
        _phoneCtrl.text = picked.phone;
        _addressCtrl.text = picked.formattedAddress;
      });
    }
  }

  String _paymentLabel(PaymentMethod m) => switch (m) {
    PaymentMethod.cash => 'Tiền mặt tại tiệm',
    PaymentMethod.transfer => 'Chuyển khoản ngân hàng',
    PaymentMethod.sepay => 'SePay VietQR (mock)',
    PaymentMethod.cod => 'Thanh toán khi nhận (COD)',
  };

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);
    final items = controller.cart;
    _syncCartSelection(items);

    final selectedItems = items
        .where((line) => _selectedKeys.contains(line.key))
        .toList(growable: false);
    final allSelected =
        items.isNotEmpty && selectedItems.length == items.length;
    final subtotal = selectedItems.fold<int>(0, (sum, line) => sum + line.total);
    final isLive = controller.liveMode;
    final isNarrow = MediaQuery.sizeOf(context).width < 370;

    final couponActive =
        _couponDiscount > 0 && _couponSubtotal == subtotal && subtotal > 0;
    final effectiveDiscount = couponActive ? _couponDiscount.clamp(0, subtotal) : 0;
    final staleCoupon =
        _couponDiscount > 0 && _couponSubtotal != null && _couponSubtotal != subtotal;

    final shipping = (subtotal > 0 && _fulfillment == Fulfillment.delivery)
        ? (subtotal >= 500000
              ? 0
              : isLive
                    ? (_shippingZone == 'OUTER' ? 35000 : 20000)
                    : 25000)
        : 0;
    final finalTotal = (subtotal - effectiveDiscount + shipping).clamp(0, 1 << 30);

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
            child: Material(
              color: DinPetPalette.softSurface,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: () => Navigator.maybePop(context),
                customBorder: const CircleBorder(),
                child: const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 20,
                    color: DinPetPalette.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
        title: Text(
          'Giỏ hàng (${controller.cartCount})',
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: DinPetPalette.ink,
          ),
        ),
      ),
      body: items.isEmpty
          ? DinPetEmptyState(
              icon: Icons.shopping_bag_outlined,
              title: 'Giỏ hàng đang trống',
              subtitle:
                  'Khám phá các sản phẩm chăm sóc, phụ kiện và đồ chơi chính hãng tại DinPet.',
              action: FilledButton(
                onPressed: () =>
                    Navigator.pushReplacementNamed(context, AppRoutes.products),
                style: FilledButton.styleFrom(
                  backgroundColor: DinPetPalette.ink,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: const Text(
                  'Xem sản phẩm',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 12 : AppTheme.spacing,
                isNarrow ? 10 : AppTheme.spacing,
                isNarrow ? 12 : AppTheme.spacing,
                28,
              ),
              children: [
                // Thanh chọn tất cả & xóa hàng loạt
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: DinPetPalette.paper,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Checkbox(
                        value: allSelected,
                        visualDensity: VisualDensity.compact,
                        activeColor: DinPetPalette.primary,
                        onChanged: (checked) {
                          setState(() {
                            if (checked == true) {
                              _selectedKeys.addAll(items.map((e) => e.key));
                            } else {
                              _selectedKeys.clear();
                            }
                          });
                        },
                      ),
                      Expanded(
                        child: Text(
                          'Chọn tất cả (${selectedItems.length}/${items.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: DinPetPalette.ink,
                          ),
                        ),
                      ),
                      if (selectedItems.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => _confirmBulkDelete(controller),
                          style: TextButton.styleFrom(
                            foregroundColor: DinPetPalette.ctaRed,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.delete_outline_rounded, size: 16),
                          label: const Text(
                            'Xóa',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                ...items.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final item = entry.value;
                  final product = item.product;
                  final isSelected = _selectedKeys.contains(item.key);
                  final thumbSize = isNarrow ? 54.0 : 68.0;
                  final thumbBg = idx.isEven
                      ? DinPetPalette.skyTint
                      : DinPetPalette.softSurface;
                  final variantLabel = product.variantLabel?.trim() ?? '';
                  final lowStock = product.stock > 0 && product.stock <= 5;
                  final overStock =
                      item.quantity > product.stock ||
                      !product.enabled ||
                      product.archived;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: EdgeInsets.all(isNarrow ? 8 : 12),
                    decoration: BoxDecoration(
                      color: DinPetPalette.paper,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(top: isNarrow ? 8 : 14),
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: Checkbox(
                              value: isSelected,
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              activeColor: DinPetPalette.primary,
                              onChanged: (checked) {
                                setState(() {
                                  if (checked == true) {
                                    _selectedKeys.add(item.key);
                                  } else {
                                    _selectedKeys.remove(item.key);
                                  }
                                });
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: thumbSize,
                          height: thumbSize,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: thumbBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: DinPetImage(
                            imagePath: product.imageUrl,
                            fit: BoxFit.contain,
                            cacheWidth: 180,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        SizedBox(width: isNarrow ? 8 : 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      product.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        color: DinPetPalette.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Material(
                                    color: DinPetPalette.softSurface,
                                    shape: const CircleBorder(),
                                    child: InkWell(
                                      onTap: () =>
                                          _setQuantity(controller, item, 0),
                                      customBorder: const CircleBorder(),
                                      child: const Tooltip(
                                        message: 'Xóa khỏi giỏ',
                                        child: SizedBox(
                                          width: 28,
                                          height: 28,
                                          child: Icon(
                                            Icons.delete_outline_rounded,
                                            size: 16,
                                            color: DinPetPalette.muted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (variantLabel.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  variantLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: DinPetPalette.primary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 2),
                              Text(
                                'Đơn giá: ${formatVnd(item.unitPrice)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: DinPetPalette.muted,
                                ),
                              ),
                              if (overStock || lowStock) ...[
                                const SizedBox(height: 2),
                                Text(
                                  overStock
                                      ? 'Vượt tồn kho (còn ${product.stock})'
                                      : 'Chỉ còn ${product.stock} sản phẩm',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: overStock
                                        ? DinPetPalette.ctaRed
                                        : DinPetPalette.warning,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Text(
                                    formatVnd(item.total),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: DinPetPalette.primary,
                                    ),
                                  ),
                                  Container(
                                    height: 30,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: DinPetPalette.softSurface,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 26,
                                            minHeight: 26,
                                          ),
                                          onPressed: () => _setQuantity(
                                            controller,
                                            item,
                                            item.quantity - 1,
                                          ),
                                          icon: const Icon(
                                            Icons.remove_rounded,
                                            size: 15,
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          child: Text(
                                            '${item.quantity}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              color: DinPetPalette.ink,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 26,
                                            minHeight: 26,
                                          ),
                                          onPressed: () => _setQuantity(
                                            controller,
                                            item,
                                            item.quantity + 1,
                                          ),
                                          icon: const Icon(
                                            Icons.add_rounded,
                                            size: 15,
                                          ),
                                        ),
                                      ],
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
                }),
                const SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.all(isNarrow ? 14 : 18),
                  decoration: BoxDecoration(
                    color: DinPetPalette.paper,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Thông tin đặt đơn',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: DinPetPalette.ink,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: DinPetPalette.softSurface,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(
                            children: [
                              for (final seg in const [
                                (Fulfillment.pickup, Icons.store_outlined, 'Nhận tại tiệm'),
                                (Fulfillment.delivery, Icons.local_shipping_outlined, 'Giao tận nơi'),
                              ])
                                Expanded(
                                  child: Material(
                                    color: _fulfillment == seg.$1
                                        ? DinPetPalette.ink
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(20),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(20),
                                      onTap: () {
                                        setState(() {
                                          _fulfillment = seg.$1;
                                          if (_fulfillment == Fulfillment.pickup &&
                                              _paymentMethod == PaymentMethod.cod) {
                                            _paymentMethod = PaymentMethod.cash;
                                          }
                                        });
                                        if (isLive &&
                                            _fulfillment == Fulfillment.delivery &&
                                            _javaAddresses.isEmpty) {
                                          _loadLiveAddresses();
                                        }
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 10,
                                        ),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            if (!isNarrow) ...[
                                              Icon(
                                                seg.$2,
                                                size: 16,
                                                color: _fulfillment == seg.$1
                                                    ? Colors.white
                                                    : DinPetPalette.muted,
                                              ),
                                              const SizedBox(width: 5),
                                            ],
                                            Flexible(
                                              child: Text(
                                                seg.$3,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: _fulfillment == seg.$1
                                                      ? Colors.white
                                                      : DinPetPalette.muted,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (isLive &&
                            _fulfillment == Fulfillment.pickup &&
                            controller.sepaySandboxEnabled) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('Tiền mặt tại tiệm'),
                                selected: _paymentMethod != PaymentMethod.sepay,
                                selectedColor: DinPetPalette.skyTint,
                                onSelected: (_) => setState(
                                  () => _paymentMethod = PaymentMethod.cash,
                                ),
                              ),
                              ChoiceChip(
                                label: const Text('SePay Sandbox (Test)'),
                                selected: _paymentMethod == PaymentMethod.sepay,
                                selectedColor: DinPetPalette.skyTint,
                                onSelected: (_) => setState(
                                  () => _paymentMethod = PaymentMethod.sepay,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (isLive && _fulfillment == Fulfillment.delivery) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: DinPetPalette.softSurface,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: _loadingAddresses
                                ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(8),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : controller.customer == null
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Đăng nhập để chọn địa chỉ giao hàng từ sổ.',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: DinPetPalette.muted,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          FilledButton.tonal(
                                            onPressed: () =>
                                                dinPetNavigate(
                                                  context,
                                                  AppRoutes.account,
                                                ),
                                            child: const Text('Đăng nhập'),
                                          ),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              const Icon(
                                                Icons.location_on_outlined,
                                                size: 18,
                                                color: DinPetPalette.primary,
                                              ),
                                              const SizedBox(width: 6),
                                              const Expanded(
                                                child: Text(
                                                  'Địa chỉ giao hàng',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                    color: DinPetPalette.ink,
                                                  ),
                                                ),
                                              ),
                                              TextButton(
                                                onPressed: () =>
                                                    _javaAddresses.isEmpty
                                                        ? Navigator.pushNamed(
                                                            context,
                                                            AppRoutes
                                                                .accountAddresses,
                                                          ).then(
                                                            (_) =>
                                                                _loadLiveAddresses(),
                                                          )
                                                        : _pickSavedAddress(
                                                            controller.customer!,
                                                          ),
                                                style: TextButton.styleFrom(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                      ),
                                                  minimumSize: Size.zero,
                                                  tapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                ),
                                                child: Text(
                                                  _javaAddresses.isEmpty
                                                      ? 'Thêm địa chỉ'
                                                      : 'Đổi',
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (_selectedJavaAddress != null) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              '${_selectedJavaAddress!.recipientName} • ${_selectedJavaAddress!.phone}',
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              _selectedJavaAddress!
                                                  .formattedAddress,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                color: DinPetPalette.muted,
                                              ),
                                            ),
                                          ] else
                                            const Text(
                                              'Chưa có địa chỉ giao hàng.',
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: DinPetPalette.muted,
                                              ),
                                            ),
                                        ],
                                      ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              ChoiceChip(
                                label: const Text('Nội thành (20.000 đ)'),
                                selected: _shippingZone == 'INNER',
                                selectedColor: DinPetPalette.skyTint,
                                onSelected: (_) =>
                                    setState(() => _shippingZone = 'INNER'),
                              ),
                              ChoiceChip(
                                label: const Text('Ngoại thành (35.000 đ)'),
                                selected: _shippingZone == 'OUTER',
                                selectedColor: DinPetPalette.skyTint,
                                onSelected: (_) =>
                                    setState(() => _shippingZone = 'OUTER'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Đơn giao hàng dùng SEPAY (trạng thái PENDING, chưa bật thanh toán thật). Miễn phí ship từ 500.000 đ.',
                            style: TextStyle(
                              fontSize: 12,
                              color: DinPetPalette.muted,
                            ),
                          ),
                        ] else ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _nameCtrl,
                            decoration: dinPetInputDecoration(
                              labelText: 'Họ và tên *',
                              prefixIcon: Icons.person_outline_rounded,
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Vui lòng nhập họ tên'
                                : null,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: dinPetInputDecoration(
                              labelText: 'Số điện thoại *',
                              prefixIcon: Icons.phone_outlined,
                            ),
                            validator: (v) =>
                                (v == null || v.trim().length < 7)
                                    ? 'Vui lòng nhập số điện thoại hợp lệ'
                                    : null,
                          ),
                        ],
                        if (!isLive && _fulfillment == Fulfillment.delivery) ...[
                          const SizedBox(height: 12),
                          if (controller.customer != null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () =>
                                    _pickSavedAddress(controller.customer!),
                                icon: const Icon(
                                  Icons.bookmarks_outlined,
                                  size: 16,
                                ),
                                label: const Text('Chọn từ sổ địa chỉ'),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                            ),
                          const SizedBox(height: 4),
                          TextFormField(
                            controller: _addressCtrl,
                            decoration: dinPetInputDecoration(
                              labelText: 'Địa chỉ nhận hàng *',
                              prefixIcon: Icons.location_on_outlined,
                            ),
                            validator: (v) =>
                                (_fulfillment == Fulfillment.delivery &&
                                        (v == null || v.trim().isEmpty))
                                    ? 'Vui lòng nhập địa chỉ'
                                    : null,
                          ),
                        ],
                        if (!isLive) ...[
                          const SizedBox(height: 12),
                          const Text(
                            'Phương thức thanh toán (Mock)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: DinPetPalette.ink,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: PaymentMethod.values
                                .where(
                                  (m) =>
                                      _fulfillment == Fulfillment.delivery ||
                                      m != PaymentMethod.cod,
                                )
                                .map(
                                  (m) => ChoiceChip(
                                    label: Text(_paymentLabel(m)),
                                    selected: _paymentMethod == m,
                                    selectedColor: DinPetPalette.skyTint,
                                    onSelected: (_) =>
                                        setState(() => _paymentMethod = m),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _couponCtrl,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: dinPetInputDecoration(
                                  labelText: 'Mã giảm giá',
                                  hintText: 'VD: DINPET10',
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: () => _applyCoupon(subtotal),
                              child: const Text('Áp dụng'),
                            ),
                          ],
                        ),
                        if (staleCoupon) ...[
                          const SizedBox(height: 6),
                          const Text(
                            'Tạm tính đã thay đổi. Vui lòng bấm Áp dụng lại mã giảm giá.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: DinPetPalette.warning,
                            ),
                          ),
                        ] else if (_couponNotice != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _couponNotice!,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: effectiveDiscount > 0
                                  ? DinPetPalette.success
                                  : DinPetPalette.ctaRed,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _noteCtrl,
                          maxLines: 2,
                          decoration: dinPetInputDecoration(
                            labelText: 'Ghi chú (tùy chọn)',
                          ),
                        ),
                        const SizedBox(height: 16),
                        _PriceRow(
                          'Tạm tính (${selectedItems.length} món)',
                          formatVnd(subtotal),
                        ),
                        if (effectiveDiscount > 0)
                          _PriceRow(
                            'Giảm giá',
                            '-${formatVnd(effectiveDiscount)}',
                            color: DinPetPalette.success,
                          ),
                        if (shipping > 0 ||
                            (_fulfillment == Fulfillment.delivery &&
                                subtotal > 0))
                          _PriceRow(
                            'Phí giao hàng',
                            shipping == 0 ? 'Miễn phí' : formatVnd(shipping),
                            color: shipping == 0 ? DinPetPalette.success : null,
                          ),
                        const Divider(height: 16, color: DinPetPalette.line),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Flexible(
                              child: Text(
                                'Tổng cộng',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatVnd(finalTotal),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: DinPetPalette.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _submitting || selectedItems.isEmpty
                                ? null
                                : () => _submitOrder(selectedItems),
                            style: FilledButton.styleFrom(
                              backgroundColor: DinPetPalette.ink,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    selectedItems.isEmpty
                                        ? 'Chọn sản phẩm để đặt'
                                        : !isLive &&
                                                _paymentMethod ==
                                                    PaymentMethod.sepay
                                            ? 'Đặt đơn & Mở SePay QR'
                                            : 'Đặt đơn ngay',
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
}

class _PriceRow extends StatelessWidget {
  const _PriceRow(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, color: DinPetPalette.muted),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: color ?? DinPetPalette.ink,
            ),
          ),
        ],
      ),
    );
  }
}
