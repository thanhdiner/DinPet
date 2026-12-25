import 'package:dinpet/dinpet.dart';
import 'package:flutter/material.dart';

import '../shared/dinpet_ui.dart';
import '../shared/sepay_qr_dialog.dart';
import 'review_order_sheet.dart';

enum _OrderFilter { all, processing, completed, cancelled }

/// Màn hình đơn hàng của tài khoản (`Order`) và tra cứu đơn theo mã + SĐT (`OrderTracking`).
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _codeCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  List<Order> _myOrders = const [];
  _OrderFilter _filter = _OrderFilter.all;
  bool _loadingMyOrders = false;
  String? _myOrdersError;

  OrderTracking? _lookupResult;
  bool _lookingUp = false;
  String? _lookupError;
  bool _didInitialSync = false;
  String? _syncedCustomerId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DinPetScope.watch(context);
    final customerId = controller.customer?.id;

    if (!_didInitialSync) {
      _didInitialSync = true;
      _syncedCustomerId = customerId;
      if (customerId != null) {
        _tabController.index = 0;
        _loadMyOrders();
      } else {
        _tabController.index = 1;
      }
      return;
    }

    if (customerId != _syncedCustomerId) {
      _syncedCustomerId = customerId;
      if (customerId != null) {
        _myOrdersError = null;
        if (_tabController.index != 0) {
          _tabController.index = 0;
        }
        _loadMyOrders();
      } else {
        _myOrders = const [];
        _myOrdersError = null;
        _loadingMyOrders = false;
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _codeCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMyOrders() async {
    final controller = DinPetScope.read(context);
    setState(() {
      _loadingMyOrders = true;
      _myOrdersError = null;
    });
    try {
      if (controller.liveMode && controller.customer == null) {
        await controller.restoreJavaSession();
        if (!mounted) return;
      }
      if (controller.customer == null) {
        setState(() {
          _myOrders = const [];
          _myOrdersError = null;
          _loadingMyOrders = false;
        });
        return;
      }
      final orders = await controller.loadOrders();
      if (!mounted) return;
      setState(() {
        _myOrders = orders;
        _loadingMyOrders = false;
      });
    } catch (e) {
      if (controller.liveMode) {
        await controller.restoreJavaSession();
      }
      if (!mounted) return;
      if (controller.customer == null) {
        setState(() {
          _myOrders = const [];
          _myOrdersError = null;
          _loadingMyOrders = false;
        });
        return;
      }
      setState(() {
        _myOrdersError = dinPetErrorMessage(e);
        _loadingMyOrders = false;
      });
    }
  }

  Future<void> _lookup() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    final phone = _phoneCtrl.text.trim();
    if (code.isEmpty || phone.isEmpty) {
      setState(
        () => _lookupError = 'Vui lòng nhập đầy đủ mã đơn và số điện thoại.',
      );
      return;
    }
    setState(() {
      _lookingUp = true;
      _lookupError = null;
      _lookupResult = null;
    });
    try {
      final tracking = await DinPetScope.read(context).lookupOrder(
        code: code,
        phone: phone,
      );
      if (!mounted) return;
      setState(() {
        _lookupResult = tracking;
        _lookingUp = false;
        if (tracking == null) {
          _lookupError = 'Không tìm thấy đơn hàng khớp mã và số điện thoại.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lookupError = dinPetErrorMessage(e);
        _lookingUp = false;
      });
    }
  }

  static const Color _darkPill = DinPetPalette.ink;
  static const Color _softSurface = DinPetPalette.softSurface;

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);

    return DinPetShell(
      currentRoute: AppRoutes.orders,
      title: 'Đơn hàng',
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppTheme.spacing,
              12,
              AppTheme.spacing,
              4,
            ),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: _softSurface,
                borderRadius: BorderRadius.circular(24),
              ),
              child: TabBar(
                controller: _tabController,
                labelColor: Colors.white,
                unselectedLabelColor: DinPetPalette.muted,
                labelStyle: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                indicator: BoxDecoration(
                  color: _darkPill,
                  borderRadius: BorderRadius.circular(22),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                splashBorderRadius: BorderRadius.circular(22),
                tabs: const [
                  Tab(height: 40, text: 'Đơn của tôi'),
                  Tab(height: 40, text: 'Tra cứu đơn'),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildMyOrdersTab(context, controller),
                _buildLookupTab(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyOrdersTab(BuildContext context, AppController controller) {
    if (controller.customer == null) {
      return DinPetEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Đăng nhập để xem đơn hàng của bạn',
        subtitle:
            'Hoặc chuyển sang mục "Tra cứu đơn" để kiểm tra theo mã đơn và số điện thoại.',
        action: FilledButton(
          onPressed: () => dinPetNavigate(context, AppRoutes.account),
          style: FilledButton.styleFrom(
            backgroundColor: _darkPill,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          child: const Text(
            'Đăng nhập ngay',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    if (_loadingMyOrders) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_myOrdersError != null) {
      return DinPetErrorState(
        message: _myOrdersError!,
        onRetry: _loadMyOrders,
      );
    }
    if (_myOrders.isEmpty) {
      return DinPetEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Bạn chưa có đơn hàng nào',
        subtitle: 'Các đơn đặt hàng khi đăng nhập sẽ hiển thị tại đây.',
        action: FilledButton(
          onPressed: () => dinPetNavigate(context, AppRoutes.products),
          style: FilledButton.styleFrom(
            backgroundColor: _softSurface,
            foregroundColor: _darkPill,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          child: const Text(
            'Mua sắm ngay',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    final filtered = _myOrders.where((o) => switch (_filter) {
      _OrderFilter.all => true,
      _OrderFilter.processing => AppController.isTrackableOrderStatus(o.status),
      _OrderFilter.completed => o.status == OrderStatus.completed,
      _OrderFilter.cancelled => o.status == OrderStatus.cancelled,
    }).toList(growable: false);

    return Column(
      children: [
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(
              horizontal: AppTheme.spacing,
              vertical: 6,
            ),
            children: [
              for (final entry in const [
                (_OrderFilter.all, 'Tất cả'),
                (_OrderFilter.processing, 'Đang xử lý'),
                (_OrderFilter.completed, 'Hoàn thành'),
                (_OrderFilter.cancelled, 'Đã hủy'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(entry.$2),
                    selected: _filter == entry.$1,
                    showCheckmark: false,
                    selectedColor: _darkPill,
                    backgroundColor: _softSurface,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color:
                          _filter == entry.$1 ? Colors.white : DinPetPalette.ink,
                    ),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onSelected: (_) => setState(() => _filter = entry.$1),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const DinPetEmptyState(
                  icon: Icons.filter_list_off_rounded,
                  title: 'Không có đơn hàng phù hợp',
                  subtitle: 'Thử chọn nhóm trạng thái khác.',
                )
              : RefreshIndicator(
                  onRefresh: _loadMyOrders,
                  child: ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.spacing,
                      8,
                      AppTheme.spacing,
                      96,
                    ),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final order = filtered[index];
                      return _OrderCard(
                        order: order,
                        previewLines: order.lines,
                        onOrderChanged: _loadMyOrders,
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildLookupTab(BuildContext context) {
    return ListView(
      padding: EdgeInsets.all(AppTheme.spacing),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: DinPetPalette.paper,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tra cứu tiến trình đơn hàng',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: DinPetPalette.ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Nhập mã đơn hàng (VD: DP...) và số điện thoại đặt hàng.',
                style: TextStyle(fontSize: 13, color: DinPetPalette.muted),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: dinPetInputDecoration(
                  labelText: 'Mã đơn hàng',
                  hintText: 'VD: DP2611266676',
                  fillColor: _softSurface,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: dinPetInputDecoration(
                  labelText: 'Số điện thoại đặt hàng',
                  hintText: 'VD: 0988777666',
                  fillColor: _softSurface,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _lookingUp ? null : _lookup,
                  style: FilledButton.styleFrom(
                    backgroundColor: _darkPill,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  icon: const Icon(Icons.search_rounded, size: 19),
                  label: Text(
                    _lookingUp ? 'Đang tra cứu...' : 'Tra cứu đơn',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_lookupError != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: DinPetPalette.roseTint,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              _lookupError!,
              style: const TextStyle(
                color: DinPetPalette.ctaRed,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (_lookupResult != null) ...[
          const SizedBox(height: 16),
          _TrackingCard(tracking: _lookupResult!),
        ],
      ],
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    this.previewLines = const [],
    this.onOrderChanged,
  });

  final Order order;
  final List<CartLine> previewLines;
  final Future<void> Function()? onOrderChanged;

  String _paymentMethodLabel(String raw) => switch (raw.toUpperCase()) {
    'PAY_AT_STORE' || 'CASH' => 'Tiền mặt tại tiệm',
    'SEPAY' => 'SePay QR',
    'TRANSFER' => 'Chuyển khoản',
    'COD' => 'Thanh toán khi nhận',
    _ => raw,
  };

  String _paymentStatusLabel(String raw) => switch (raw.toUpperCase()) {
    'PAID' => 'Đã thanh toán',
    'CANCELED' || 'CANCELLED' => 'Đã hủy',
    'PENDING' => 'Chờ thanh toán',
    _ => raw,
  };

  String _fulfillmentLabel(String raw) => switch (raw.toUpperCase()) {
    'PICKUP' => 'Nhận tại cửa hàng',
    'DELIVERY' => 'Giao tận nơi',
    _ => raw,
  };

  String _statusLabel(OrderStatus s) => switch (s) {
    OrderStatus.pending => 'Chờ xác nhận',
    OrderStatus.confirmed => 'Đã xác nhận',
    OrderStatus.packing => 'Đang soạn hàng',
    OrderStatus.readyPickup => 'Sẵn sàng nhận tại tiệm',
    OrderStatus.shipping => 'Đang giao hàng',
    OrderStatus.completed => 'Hoàn tất',
    OrderStatus.cancelled => 'Đã hủy',
  };

  int _stepIndex(OrderStatus s) => switch (s) {
    OrderStatus.pending => 0,
    OrderStatus.confirmed => 1,
    OrderStatus.packing => 1,
    OrderStatus.readyPickup => 2,
    OrderStatus.shipping => 2,
    OrderStatus.completed => 3,
    OrderStatus.cancelled => -1,
  };

  (Color bg, Color fg) _statusStyle(OrderStatus s) => switch (s) {
    OrderStatus.cancelled => (DinPetPalette.roseTint, DinPetPalette.ctaRed),
    OrderStatus.completed => (DinPetPalette.successTint, DinPetPalette.success),
    OrderStatus.packing ||
    OrderStatus.shipping ||
    OrderStatus.readyPickup => (DinPetPalette.skyTint, DinPetPalette.primary),
    _ => (DinPetPalette.softSurface, DinPetPalette.ink),
  };

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.read(context);
    final canPaySepay = !controller.liveMode &&
        order.details.paymentMethod == PaymentMethod.sepay &&
        order.payment == PaymentStatus.pending &&
        order.status != OrderStatus.cancelled;
    final canDemoPay = controller.liveMode &&
        controller.demoPaymentEnabled &&
        order.payment == PaymentStatus.pending &&
        order.status != OrderStatus.cancelled;
    final (badgeBg, badgeFg) = _statusStyle(order.status);

    return Container(
      padding: const EdgeInsets.all(18),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '#${order.code}',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: DinPetPalette.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dinPetFormatDateTime(order.createdAt),
                      style: const TextStyle(
                        fontSize: 12,
                        color: DinPetPalette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _statusLabel(order.status),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          if (previewLines.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 48,
                    height: 48,
                    color: DinPetPalette.softSurface,
                    child: DinPetImage(
                      imagePath: previewLines.first.product.imageUrl,
                      fit: BoxFit.contain,
                      cacheWidth: 160,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        previewLines.first.product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: DinPetPalette.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        previewLines.length > 1
                            ? '× ${previewLines.first.quantity} • +${previewLines.length - 1} sản phẩm khác'
                            : '× ${previewLines.first.quantity}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: DinPetPalette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _OrderStepper(activeStep: _stepIndex(order.status)),
          if (canDemoPay) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _showDemoPaymentDialog(context, order),
                style: FilledButton.styleFrom(
                  backgroundColor: DinPetPalette.skyTint,
                  foregroundColor: DinPetPalette.primary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: const Text(
                  'Thanh toán Demo (không chuyển tiền thật)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
          if (canPaySepay) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final ok = await SepayQrDialog.show(
                    context,
                    referenceCode: order.code,
                    amount: order.total,
                    description: 'Thanh toán đơn hàng ${order.code}',
                  );
                  if (ok && context.mounted) {
                    showDinPetToast(
                      context,
                      'Đã ghi nhận mô phỏng thanh toán SePay.',
                    );
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: DinPetPalette.softSurface,
                  foregroundColor: DinPetPalette.ink,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: const Text(
                  'Mở mã SePay QR thanh toán',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
          const Divider(height: 22, color: DinPetPalette.softSurface),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Tổng thanh toán',
                style: TextStyle(fontSize: 13.5, color: DinPetPalette.muted),
              ),
              Text(
                formatVnd(order.total),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: DinPetPalette.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (controller.liveMode)
                FilledButton(
                  onPressed: () => _showOrderDetailsSheet(context, order.code),
                  style: FilledButton.styleFrom(
                    backgroundColor: DinPetPalette.softSurface,
                    foregroundColor: DinPetPalette.ink,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: const Text(
                    'Chi tiết',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              if (previewLines.isNotEmpty)
                FilledButton(
                  onPressed: () => _reorder(context, previewLines),
                  style: FilledButton.styleFrom(
                    backgroundColor: DinPetPalette.skyTint,
                    foregroundColor: DinPetPalette.primary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: const Text(
                    'Mua lại',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              if (order.status == OrderStatus.completed &&
                  previewLines.isNotEmpty)
                FilledButton(
                  onPressed: () => _showReviewSheet(
                    context,
                    order.lines.isNotEmpty
                        ? order
                        : Order(
                            code: order.code,
                            details: order.details,
                            lines: previewLines,
                            createdAt: order.createdAt,
                            status: order.status,
                            payment: order.payment,
                            discount: order.discount,
                            shipping: order.shipping,
                            serverTotal: order.total,
                          ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: DinPetPalette.ink,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: const Text(
                    'Đánh giá',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              if (controller.liveMode &&
                  order.payment == PaymentStatus.pending &&
                  (order.status == OrderStatus.pending ||
                      order.status == OrderStatus.confirmed))
                FilledButton(
                  onPressed: () => _confirmCancelOrder(context, order.code),
                  style: FilledButton.styleFrom(
                    backgroundColor: DinPetPalette.roseTint,
                    foregroundColor: DinPetPalette.ctaRed,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: const Text(
                    'Hủy đơn',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showReviewSheet(BuildContext context, Order order) async {
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: DinPetPalette.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ReviewOrderSheet(order: order),
    );
    if (submitted == true && context.mounted) {
      showDinPetToast(
        context,
        'Cảm ơn bạn đã gửi đánh giá sản phẩm!',
      );
    }
  }

  Future<void> _reorder(BuildContext context, List<CartLine> lines) async {
    final controller = DinPetScope.read(context);
    var added = 0;
    for (final line in lines) {
      try {
        final product = await controller.loadProduct(line.productId);
        if (product == null || product.stock <= 0) continue;
        if (line.variantId != null) {
          await controller.addVariantToCart(
            line.productId,
            line.variantId!,
            quantity: line.quantity,
          );
        } else {
          controller.addToCart(product, quantity: line.quantity);
        }
        added++;
      } catch (_) {}
    }
    if (!context.mounted) return;
    if (added == 0) {
      showDinPetToast(
        context,
        'Sản phẩm trong đơn hiện không còn khả dụng.',
        isError: true,
      );
      return;
    }
    Navigator.pushNamed(context, AppRoutes.cart);
  }

  Future<void> _showOrderDetailsSheet(BuildContext context, String code) async {
    final controller = DinPetScope.read(context);
    try {
      final detail = await controller.loadJavaOrderDetails(code);
      if (!context.mounted) return;
      final orderMap = (detail?['order'] is Map)
          ? Map<String, dynamic>.from(detail!['order'] as Map)
          : detail;
      final snapshotMap = (detail?['addressSnapshot'] is Map)
          ? Map<String, dynamic>.from(detail!['addressSnapshot'] as Map)
          : null;
      final rawItems = (detail?['items'] is List)
          ? (detail!['items'] as List).whereType<Map>().toList()
          : const <Map>[];
      final statusHistory = (detail?['statusHistory'] is List)
          ? (detail!['statusHistory'] as List).whereType<Map>().toList()
          : const <Map>[];
      final baseOrigin = controller.javaBaseUrl;
      String? resolveItemImage(Map it, String pid) {
        final resolved = dinPetResolveUrl(it['image'], baseOrigin);
        if (resolved != null) return resolved;
        for (final line in order.lines) {
          if (line.productId == pid &&
              line.product.imageUrl != null &&
              line.product.imageUrl!.isNotEmpty) {
            return line.product.imageUrl;
          }
        }
        return null;
      }

      final createdAt = DateTime.tryParse(
        (orderMap?['createdAt'] ?? '').toString(),
      );
      final subtotal = rawItems.fold<int>(
        0,
        (sum, it) =>
            sum +
            (((it['unitPrice'] as num?)?.round() ?? 0) *
                ((it['quantity'] as num?)?.toInt() ?? 1)),
      );
      final shippingFee = (orderMap?['shippingFee'] as num?)?.round() ?? 0;
      final discountAmount =
          (orderMap?['discountAmount'] as num?)?.round() ?? 0;
      final total = (orderMap?['total'] as num?)?.round() ??
          (subtotal + shippingFee - discountAmount);
      final fulfillmentType = (orderMap?['fulfillmentType'] ?? '').toString();
      final paymentMethod = (orderMap?['paymentMethod'] ?? '').toString();
      final paymentStatus = (orderMap?['paymentStatus'] ?? '').toString();
      final (badgeBg, badgeFg) = _statusStyle(order.status);

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: DinPetPalette.paper,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Chi tiết đơn #$code',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: DinPetPalette.ink,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        _statusLabel(order.status),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: badgeFg,
                        ),
                      ),
                    ),
                  ],
                ),
                if (createdAt != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Ngày đặt: ${dinPetFormatDateTime(createdAt)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: DinPetPalette.muted,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: DinPetPalette.softSurface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _detailRow(
                        'Nhận hàng',
                        _fulfillmentLabel(fulfillmentType),
                      ),
                      const SizedBox(height: 4),
                      _detailRow(
                        'Thanh toán',
                        '${_paymentMethodLabel(paymentMethod)} • ${_paymentStatusLabel(paymentStatus)}',
                      ),
                      if (snapshotMap != null) ...[
                        const Divider(height: 14, color: Colors.white),
                        const Text(
                          'Địa chỉ giao hàng (lúc đặt đơn)',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: DinPetPalette.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${snapshotMap['recipientName'] ?? ''} • ${snapshotMap['phone'] ?? ''}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          [
                            snapshotMap['streetAddress'],
                            snapshotMap['ward'],
                            snapshotMap['province'],
                          ]
                              .map((e) => (e ?? '').toString().trim())
                              .where((e) => e.isNotEmpty)
                              .join(', '),
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ] else if ((orderMap?['deliveryAddress'] ??
                              orderMap?['address'] ??
                              '')
                          .toString()
                          .isNotEmpty) ...[
                        const SizedBox(height: 4),
                        _detailRow(
                          'Địa chỉ',
                          (orderMap?['deliveryAddress'] ?? orderMap?['address'])
                              .toString(),
                        ),
                      ],
                      if ((orderMap?['notes'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        _detailRow('Ghi chú', orderMap!['notes'].toString()),
                      ],
                      if ((orderMap?['trackingNumber'] ?? '')
                          .toString()
                          .isNotEmpty) ...[
                        const SizedBox(height: 4),
                        _detailRow(
                          'Vận đơn',
                          '${orderMap?['shippingCarrier'] ?? orderMap?['carrier'] ?? ''} ${orderMap?['trackingNumber']}'
                              .trim(),
                        ),
                      ],
                    ],
                  ),
                ),
                if (rawItems.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Sản phẩm',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: DinPetPalette.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final it in rawItems) ...[
                    Builder(
                      builder: (_) {
                        final pid = (it['productId'] ?? '').toString();
                        final name = (it['productName'] ?? it['name'] ?? 'Sản phẩm').toString();
                        final variant = (it['variantLabel'] ?? '').toString();
                        final sku = (it['sku'] ?? '').toString();
                        final qty = (it['quantity'] as num?)?.toInt() ?? 1;
                        final unitPrice = (it['unitPrice'] as num?)?.round() ?? 0;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  color: DinPetPalette.softSurface,
                                  child: DinPetImage(
                                    imagePath: resolveItemImage(it, pid),
                                    fit: BoxFit.contain,
                                    cacheWidth: 140,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      [
                                        if (variant.isNotEmpty) variant,
                                        if (sku.isNotEmpty) 'SKU: $sku',
                                        '$qty × ${formatVnd(unitPrice)}',
                                      ].join(' • '),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: DinPetPalette.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                formatVnd(unitPrice * qty),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: DinPetPalette.ink,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
                const Divider(height: 18, color: DinPetPalette.softSurface),
                _detailRow('Tạm tính', formatVnd(subtotal)),
                if (shippingFee > 0 || fulfillmentType == 'DELIVERY') ...[
                  const SizedBox(height: 4),
                  _detailRow('Phí giao hàng', formatVnd(shippingFee)),
                ],
                if (discountAmount > 0) ...[
                  const SizedBox(height: 4),
                  _detailRow('Giảm giá', '-${formatVnd(discountAmount)}'),
                ],
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Tổng thanh toán',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: DinPetPalette.ink,
                      ),
                    ),
                    Text(
                      formatVnd(total),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: DinPetPalette.primary,
                      ),
                    ),
                  ],
                ),
                if (statusHistory.isNotEmpty) ...[
                  const Divider(height: 22, color: DinPetPalette.softSurface),
                  const Text(
                    'Lịch sử trạng thái',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: DinPetPalette.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < statusHistory.length; i++) ...[
                    Builder(
                      builder: (_) {
                        final ev = statusHistory[i];
                        final ts = DateTime.tryParse(
                          (ev['timestamp'] ?? '').toString(),
                        );
                        final label = (ev['label'] ?? ev['status'] ?? '')
                            .toString()
                            .trim();
                        final note = (ev['note'] ?? '').toString().trim();
                        final isLatest = i == statusHistory.length - 1;
                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: i == statusHistory.length - 1 ? 0 : 10,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isLatest
                                        ? DinPetPalette.primary
                                        : DinPetPalette.muted
                                            .withValues(alpha: 0.45),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      label,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: isLatest
                                            ? FontWeight.w700
                                            : FontWeight.w600,
                                        color: DinPetPalette.ink,
                                      ),
                                    ),
                                    if (ts != null)
                                      Text(
                                        dinPetFormatDateTime(ts),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: DinPetPalette.muted,
                                        ),
                                      ),
                                    if (note.isNotEmpty)
                                      Text(
                                        note,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: DinPetPalette.muted,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        showDinPetToast(context, dinPetErrorMessage(e), isError: true);
      }
    }
  }

  Widget _detailRow(String label, String value) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 96,
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            color: DinPetPalette.muted,
          ),
        ),
      ),
      Expanded(
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: DinPetPalette.ink,
          ),
        ),
      ),
    ],
  );

  Future<void> _showDemoPaymentDialog(BuildContext context, Order order) async {
    final controller = DinPetScope.read(context);
    var busy = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: DinPetPalette.paper,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Thanh toán Demo',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 4),
              Text(
                'QR DEMO • KHÔNG CHUYỂN TIỀN THẬT',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: DinPetPalette.warning,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 148,
                height: 148,
                decoration: BoxDecoration(
                  color: DinPetPalette.softSurface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.qr_code_2_rounded,
                      size: 86,
                      color: DinPetPalette.ink,
                    ),
                    Text(
                      'MÃ DEMO',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: DinPetPalette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Đơn #${order.code} • ${formatVnd(order.total)}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: DinPetPalette.ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Chỉ dành cho tài khoản/đơn kiểm thử được server xác thực.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: DinPetPalette.muted),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setDialogState(() => busy = true);
                      try {
                        await controller.failJavaDemoPayment(order.code);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (onOrderChanged != null) await onOrderChanged!();
                        if (context.mounted) {
                          showDinPetToast(
                            context,
                            'Đã mô phỏng thanh toán Demo thất bại. Đơn vẫn chờ thanh toán.',
                            isError: true,
                          );
                        }
                      } catch (e) {
                        setDialogState(() => busy = false);
                        if (ctx.mounted) {
                          showDinPetToast(
                            ctx,
                            dinPetErrorMessage(e),
                            isError: true,
                          );
                        }
                      }
                    },
              style: FilledButton.styleFrom(
                backgroundColor: DinPetPalette.roseTint,
                foregroundColor: DinPetPalette.ctaRed,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: const Text(
                'Mô phỏng thất bại',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setDialogState(() => busy = true);
                      try {
                        await controller.confirmJavaDemoPayment(order.code);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (onOrderChanged != null) await onOrderChanged!();
                        if (context.mounted) {
                          showDinPetToast(
                            context,
                            'Đã xác nhận thanh toán Demo cho đơn #${order.code}.',
                          );
                        }
                      } catch (e) {
                        setDialogState(() => busy = false);
                        if (ctx.mounted) {
                          showDinPetToast(
                            ctx,
                            dinPetErrorMessage(e),
                            isError: true,
                          );
                        }
                      }
                    },
              style: FilledButton.styleFrom(
                backgroundColor: DinPetPalette.success,
              ),
              child: const Text('Mô phỏng thành công'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmCancelOrder(BuildContext context, String code) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hủy đơn hàng?'),
        content: Text('Bạn có chắc muốn hủy đơn #$code?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Không'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: DinPetPalette.ctaRed),
            child: const Text('Xác nhận hủy'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await DinPetScope.read(context).cancelJavaOrder(code);
      if (onOrderChanged != null) {
        await onOrderChanged!();
      }
      if (context.mounted) {
        showDinPetToast(context, 'Đã hủy đơn #$code.');
      }
    } catch (e) {
      if (context.mounted) {
        showDinPetToast(context, dinPetErrorMessage(e), isError: true);
      }
    }
  }
}

class _TrackingCard extends StatelessWidget {
  const _TrackingCard({required this.tracking});

  final OrderTracking tracking;

  int _stepFromStatus(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('cancel') || lower.contains('hủy')) return -1;
    if (lower.contains('complete') || lower.contains('hoàn tất')) return 3;
    if (lower.contains('ship') ||
        lower.contains('ready') ||
        lower.contains('giao') ||
        lower.contains('sẵn sàng')) {
      return 2;
    }
    if (lower.contains('pack') ||
        lower.contains('confirm') ||
        lower.contains('soạn')) {
      return 1;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final step = _stepFromStatus(tracking.fulfillmentStatus);
    final (badgeBg, badgeFg) = switch (step) {
      -1 => (DinPetPalette.roseTint, DinPetPalette.ctaRed),
      3 => (DinPetPalette.successTint, DinPetPalette.success),
      1 || 2 => (DinPetPalette.skyTint, DinPetPalette.primary),
      _ => (DinPetPalette.softSurface, DinPetPalette.ink),
    };

    return Container(
      padding: const EdgeInsets.all(18),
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
                  'Đơn #${tracking.code}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: DinPetPalette.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  tracking.fulfillmentLabel.isNotEmpty
                      ? tracking.fulfillmentLabel
                      : tracking.fulfillmentStatus,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Thanh toán: ${tracking.paymentStatus}',
            style: const TextStyle(fontSize: 13, color: DinPetPalette.muted),
          ),
          if (tracking.trackingNumber.isNotEmpty)
            Text(
              'Vận đơn (${tracking.carrier}): ${tracking.trackingNumber}',
              style: const TextStyle(fontSize: 13, color: DinPetPalette.ink),
            ),
          const SizedBox(height: 12),
          _OrderStepper(activeStep: step),
        ],
      ),
    );
  }
}

class _OrderStepper extends StatelessWidget {
  const _OrderStepper({required this.activeStep});

  final int activeStep;

  @override
  Widget build(BuildContext context) {
    if (activeStep < 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: DinPetPalette.roseTint,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Row(
          children: [
            Icon(Icons.cancel_outlined, color: DinPetPalette.ctaRed, size: 18),
            SizedBox(width: 8),
            Text(
              'Đơn hàng đã bị hủy',
              style: TextStyle(
                color: DinPetPalette.ctaRed,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    const steps = ['Đã đặt', 'Đang soạn', 'Giao / Nhận', 'Hoàn tất'];

    return Row(
      children: List.generate(steps.length, (i) {
        final done = i <= activeStep;
        return Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 2,
                      color: i == 0
                          ? Colors.transparent
                          : (done ? DinPetPalette.primary : DinPetPalette.line),
                    ),
                  ),
                  CircleAvatar(
                    radius: 10,
                    backgroundColor:
                        done ? DinPetPalette.primary : DinPetPalette.line,
                    child: Icon(
                      done ? Icons.check_rounded : Icons.circle,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 2,
                      color: i == steps.length - 1
                          ? Colors.transparent
                          : (i < activeStep
                              ? DinPetPalette.primary
                              : DinPetPalette.line),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                steps[i],
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                  color: done ? DinPetPalette.ink : DinPetPalette.muted,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
