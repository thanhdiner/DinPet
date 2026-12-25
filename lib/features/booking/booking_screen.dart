import 'dart:async';

import 'package:dinpet/dinpet.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../shared/dinpet_feature_bridge.dart';
import '../shared/dinpet_ui.dart';
import '../shared/sepay_qr_dialog.dart';

const _kPillFill = DinPetPalette.softSurface;
const _kActiveDark = DinPetPalette.ink;
const _kSelectedPastel = DinPetPalette.skyTint;
const _kSelectedRose = DinPetPalette.skyTint;

enum _BookingFilter { all, held, approved, cancelled, completed }

/// Màn hình lịch hẹn spa: mặc định hiện Lịch của tôi (có tìm kiếm, lọc trạng thái
/// và sắp xếp lịch sắp tới lên trước), chỉ mở form khi chọn Đặt lịch mới.
class BookingScreen extends StatefulWidget {
  const BookingScreen({
    super.key,
    this.requestedTab,
    this.tabRequestId = 0,
  });

  static const int myBookingsTabIndex = 0;
  static const int newBookingTabIndex = 1;

  final int? requestedTab;
  final int tabRequestId;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _formKey = GlobalKey<FormState>();
  final _customerNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _petNameCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  List<CareService> _services = const [];
  final Set<String> _selectedServiceIds = {};
  DateTime _selectedDate = DateTime.now();
  List<BookingSlot> _slots = const [];
  BookingSlot? _selectedSlot;
  String _petSpecies = 'Chó';

  bool _loadingServices = true;
  bool _loadingSlots = false;
  bool _submitting = false;
  bool _didAttemptSubmit = false;
  String? _servicesError;
  String? _slotsError;

  List<Booking> _myBookings = const [];
  List<BusinessRecord> _myPets = const [];
  String? _selectedPetProfileId;
  bool _loadingBookings = false;
  String? _bookingsError;
  _BookingFilter _bookingFilter = _BookingFilter.all;
  String _searchQuery = '';

  StreamSubscription<String>? _sseSubscription;
  bool _initialized = false;
  String? _lastCustomerId;

  @override
  void initState() {
    super.initState();
    final initial = (widget.requestedTab ?? BookingScreen.myBookingsTabIndex)
        .clamp(0, 1);
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: initial,
    );
  }

  @override
  void didUpdateWidget(covariant BookingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tabRequestId != oldWidget.tabRequestId &&
        widget.requestedTab != null) {
      final target = widget.requestedTab!.clamp(0, 1);
      if (_tabController.index != target) {
        _tabController.index = target;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DinPetScope.read(context);
    final customer = controller.customer;
    final customerId = customer?.id;

    if (!_initialized) {
      _initialized = true;
      _lastCustomerId = customerId;
      if (customer != null) {
        _customerNameCtrl.text = customer.name;
        if (_phoneCtrl.text.isEmpty && customer.phone.isNotEmpty) {
          _phoneCtrl.text = customer.phone;
        }
        _loadMyBookings();
        if (controller.liveMode) _loadMyPets();
      }
      _loadServices();
      _subscribeBookingSse();
      return;
    }

    if (customerId != _lastCustomerId) {
      _lastCustomerId = customerId;
      if (customer != null) {
        if (_customerNameCtrl.text.trim().isEmpty) {
          _customerNameCtrl.text = customer.name;
        }
        if (_phoneCtrl.text.trim().isEmpty && customer.phone.isNotEmpty) {
          _phoneCtrl.text = customer.phone;
        }
        _loadMyBookings();
        if (controller.liveMode) _loadMyPets();
      } else {
        setState(() {
          _myBookings = const [];
          _myPets = const [];
          _selectedPetProfileId = null;
          _bookingsError = null;
          _loadingBookings = false;
        });
      }
    }
  }

  void _subscribeBookingSse() {
    final controller = DinPetScope.read(context);
    if (!controller.liveMode) return;
    _sseSubscription?.cancel();
    _sseSubscription = controller
        .watchJavaBooking(JavaBookingStream.availability)
        .listen(
          (event) {
            if (!mounted) return;
            if (event == 'availability') {
              _loadSlots();
            }
          },
          onError: (_) {},
        );
  }

  @override
  void dispose() {
    _sseSubscription?.cancel();
    _tabController.dispose();
    _customerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _petNameCtrl.dispose();
    _noteCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadServices() async {
    setState(() {
      _loadingServices = true;
      _servicesError = null;
    });
    try {
      final services = await DinPetScope.read(context).loadServices();
      if (!mounted) return;
      setState(() {
        _services = services;
        _loadingServices = false;
      });
      if (_selectedServiceIds.isNotEmpty) {
        await _loadSlots();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _servicesError = dinPetErrorMessage(e);
        _loadingServices = false;
      });
    }
  }

  Future<void> _loadSlots() async {
    if (_selectedServiceIds.isEmpty) {
      setState(() {
        _slots = const [];
        _selectedSlot = null;
        _slotsError = null;
        _loadingSlots = false;
      });
      return;
    }
    setState(() {
      _loadingSlots = true;
      _slotsError = null;
      _selectedSlot = null;
    });
    try {
      final slots = await DinPetScope.read(context).loadSlots(
        date: _selectedDate,
        serviceId: _selectedServiceIds.first,
        serviceIds: _selectedServiceIds,
      );
      if (!mounted) return;
      setState(() {
        _slots = slots;
        _loadingSlots = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _slotsError = dinPetErrorMessage(e);
        _loadingSlots = false;
      });
    }
  }

  Future<void> _loadMyPets() async {
    final controller = DinPetScope.read(context);
    if (!controller.liveMode || controller.customer == null) return;
    try {
      final list = await controller.loadJavaCustomerPets();
      if (!mounted) return;
      setState(() => _myPets = list);
    } catch (_) {}
  }

  Future<void> _loadMyBookings() async {
    setState(() {
      _loadingBookings = true;
      _bookingsError = null;
    });
    try {
      final bookings = await DinPetScope.read(context).loadBookings();
      if (!mounted) return;
      setState(() {
        _myBookings = bookings;
        _loadingBookings = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bookingsError = dinPetErrorMessage(e);
        _loadingBookings = false;
      });
    }
  }

  String _serviceTextFor(Booking booking) {
    if (booking.serviceName.isNotEmpty) return booking.serviceName;
    final matched = _services
        .where((s) => booking.request.serviceIds.contains(s.id))
        .map((s) => s.name)
        .toList(growable: false);
    if (matched.isNotEmpty) return matched.join(', ');
    return booking.request.serviceIds.join(', ');
  }

  bool _matchesFilter(Booking booking) => switch (_bookingFilter) {
    _BookingFilter.all => true,
    _BookingFilter.held =>
      booking.status == BookingStatus.held ||
          booking.status == BookingStatus.waitlist,
    _BookingFilter.approved => booking.status == BookingStatus.approved,
    _BookingFilter.cancelled =>
      booking.status == BookingStatus.rejected ||
          booking.status == BookingStatus.expired,
    _BookingFilter.completed => booking.status == BookingStatus.completed,
  };

  bool _matchesSearch(Booking booking) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    final cleanQ = q.startsWith('#') ? q.substring(1) : q;
    final code = booking.code.toLowerCase();
    final pet = booking.request.petName.toLowerCase();
    final service = _serviceTextFor(booking).toLowerCase();
    return code.contains(cleanQ) || pet.contains(q) || service.contains(q);
  }

  List<Booking> _filteredAndSortedBookings() {
    final now = DateTime.now();
    bool isUpcoming(Booking b) {
      final active = b.status == BookingStatus.held ||
          b.status == BookingStatus.waitlist ||
          b.status == BookingStatus.approved;
      return active && b.request.time.isAfter(now);
    }

    final list = _myBookings
        .where((b) => _matchesFilter(b) && _matchesSearch(b))
        .toList(growable: false);
    list.sort((a, b) {
      final aUp = isUpcoming(a);
      final bUp = isUpcoming(b);
      if (aUp != bUp) return aUp ? -1 : 1;
      if (aUp) {
        return a.request.time.compareTo(b.request.time);
      }
      return b.request.time.compareTo(a.request.time);
    });
    return list;
  }

  Future<void> _submitBooking() async {
    if (_selectedServiceIds.isEmpty) {
      showDinPetToast(
        context,
        'Vui lòng chọn ít nhất một dịch vụ spa.',
        isError: true,
      );
      return;
    }
    if (_selectedSlot == null) {
      showDinPetToast(context, 'Vui lòng chọn khung giờ trống.', isError: true);
      return;
    }
    if (!_formKey.currentState!.validate()) {
      setState(() => _didAttemptSubmit = true);
      return;
    }
    setState(() {
      _didAttemptSubmit = false;
      _submitting = true;
    });
    final bookedTime = _selectedSlot!.time;
    final bookedDate = _selectedDate;
    try {
      final controller = DinPetScope.read(context);
      final booking = await controller.book(
        BookingRequest(
          name: _customerNameCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          petName: _petNameCtrl.text.trim(),
          species: _petSpecies,
          time: bookedTime,
          serviceIds: _selectedServiceIds,
          email: controller.customer?.email ?? '',
          profileId: _selectedPetProfileId,
          notes: _noteCtrl.text.trim(),
        ),
      );
      if (!controller.liveMode) {
        DinPetFeatureBridge.instance.ensureHoldDeadline(booking.code);
      }

      if (!mounted) return;
      await _loadSlots();
      if (!mounted) return;
      if (controller.customer != null) {
        _loadMyBookings();
      }
      final totalEst = _services
          .where((s) => _selectedServiceIds.contains(s.id))
          .fold<int>(0, (sum, s) => sum + s.price);

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: DinPetPalette.paper,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(
            booking.holdExpiresAt != null
                ? 'Đã giữ chỗ lịch spa'
                : 'Đã gửi yêu cầu đặt lịch',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mã tra cứu: ${booking.code}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text('Bé cưng: ${_petNameCtrl.text.trim()} ($_petSpecies)'),
              Text('Khung giờ: ${dinPetFormatTime(bookedTime)} • ${dinPetFormatDate(bookedDate)}'),
              Text('Tạm tính: ${formatVnd(totalEst)}'),
              const SizedBox(height: 8),
              Text(
                booking.holdExpiresAt != null
                    ? 'Giữ chỗ đến ${dinPetFormatTime(booking.holdExpiresAt!)} • ${dinPetFormatDate(booking.holdExpiresAt!)}. Bạn có thể thanh toán cọc SePay QR ngay hoặc thanh toán tại tiệm.'
                    : 'Yêu cầu đặt lịch đã được ghi nhận. Cửa hàng sẽ sớm liên hệ xác nhận.',
                style: const TextStyle(fontSize: 12.5, color: DinPetPalette.muted),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
            if (!controller.liveMode)
              FilledButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final paid = await SepayQrDialog.show(
                    context,
                    referenceCode: booking.code,
                    amount: totalEst,
                    description: 'Thanh toán lịch spa ${booking.code}',
                  );
                  if (paid && mounted) {
                    showDinPetToast(
                      context,
                      'Đã xác nhận mô phỏng thanh toán SePay cho lịch hẹn.',
                    );
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _kActiveDark,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: const Text('SePay QR (Mock)'),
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

  InputDecoration _pillInputDecoration({
    required String labelText,
    String? hintText,
  }) => dinPetInputDecoration(
    labelText: labelText,
    hintText: hintText,
    radius: 18,
    fillColor: _kPillFill,
    focusedColor: _kActiveDark,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  );

  @override
  Widget build(BuildContext context) {
    final controller = DinPetScope.watch(context);

    return DinPetShell(
      currentRoute: AppRoutes.booking,
      title: 'Lịch hẹn',
      body: Column(
        children: [
          Container(
            color: DinPetPalette.canvas,
            padding: EdgeInsets.fromLTRB(
              AppTheme.spacing,
              12,
              AppTheme.spacing,
              6,
            ),
            child: Container(
              height: 46,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: _kPillFill,
                borderRadius: BorderRadius.circular(24),
              ),
              child: TabBar(
                controller: _tabController,
                labelColor: Colors.white,
                unselectedLabelColor: DinPetPalette.ink,
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                splashBorderRadius: BorderRadius.circular(20),
                indicator: BoxDecoration(
                  color: _kActiveDark,
                  borderRadius: BorderRadius.circular(20),
                ),
                tabs: const [
                  Tab(text: 'Lịch của tôi'),
                  Tab(text: 'Đặt lịch mới'),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildMyBookingsTab(context, controller),
                _buildBookingForm(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookingForm(BuildContext context) {
    if (_loadingServices) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_servicesError != null) {
      return DinPetErrorState(
        message: _servicesError!,
        onRetry: _loadServices,
      );
    }

    final days = List.generate(
      7,
      (i) => DateTime.now().add(Duration(days: i)),
    );
    final selectedServices =
        _services.where((s) => _selectedServiceIds.contains(s.id)).toList();
    final totalEst = selectedServices.fold<int>(0, (sum, s) => sum + s.price);
    final totalDuration =
        selectedServices.fold<int>(0, (sum, s) => sum + s.durationMinutes);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppTheme.spacing,
        AppTheme.spacing,
        AppTheme.spacing,
        96,
      ),
      children: [
        const Text(
          '1. Chọn dịch vụ chăm sóc (chọn được nhiều)',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: DinPetPalette.ink,
          ),
        ),
        const SizedBox(height: 10),
        ..._services.map((service) {
          final selected = _selectedServiceIds.contains(service.id);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: selected ? _kSelectedRose : DinPetPalette.paper,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () {
                  setState(() {
                    if (selected) {
                      _selectedServiceIds.remove(service.id);
                    } else {
                      _selectedServiceIds.add(service.id);
                    }
                  });
                  _loadSlots();
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: selected ? _kActiveDark : DinPetPalette.muted,
                      ),
                      const SizedBox(width: 10),
                      DinPetImage(
                        imagePath: dinPetServiceImagePath(service),
                        fallbackAssetPath: dinPetServiceFallbackAsset(service),
                        width: 48,
                        height: 48,
                        cacheWidth: 120,
                        borderRadius: BorderRadius.circular(14),
                        fallbackIcon: Icons.spa_outlined,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              service.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: DinPetPalette.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Thời lượng: ${service.durationMinutes} phút',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: DinPetPalette.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatVnd(service.price),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: DinPetPalette.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: _kSelectedPastel,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  selectedServices.isEmpty
                      ? 'Chưa chọn dịch vụ nào'
                      : 'Đã chọn ${selectedServices.length} dịch vụ • $totalDuration phút',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: DinPetPalette.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatVnd(totalEst),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _kActiveDark,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          '2. Chọn ngày và khung giờ trống',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: DinPetPalette.ink,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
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
              itemCount: days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final d = days[index];
                final isSelected = d.year == _selectedDate.year &&
                    d.month == _selectedDate.month &&
                    d.day == _selectedDate.day;
                return _BookingPill(
                  label: index == 0 ? 'Hôm nay' : '${d.day}/${d.month}',
                  selected: isSelected,
                  onTap: () {
                    setState(() => _selectedDate = d);
                    _loadSlots();
                  },
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_selectedServiceIds.isEmpty)
          const Text(
            'Chọn ít nhất một dịch vụ để xem khung giờ trống.',
            style: TextStyle(color: DinPetPalette.muted),
          )
        else if (_loadingSlots)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_slotsError != null)
          Text(
            _slotsError!,
            style: const TextStyle(color: DinPetPalette.ctaRed),
          )
        else if (_slots.isEmpty)
          const Text(
            'Không có khung giờ trống cho ngày này.',
            style: TextStyle(color: DinPetPalette.muted),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _slots.map((slot) {
              final canPick = slot.state != SlotState.full;
              final isSelected = _selectedSlot?.time == slot.time;
              final label = switch (slot.state) {
                SlotState.open => '${dinPetFormatTime(slot.time)} (${slot.remaining} ghế)',
                SlotState.waitlist => '${dinPetFormatTime(slot.time)} (Chờ)',
                SlotState.full => '${dinPetFormatTime(slot.time)} (Đầy)',
              };
              return _BookingPill(
                label: label,
                selected: isSelected,
                enabled: canPick,
                onTap: canPick
                    ? () => setState(() => _selectedSlot = slot)
                    : null,
              );
            }).toList(),
          ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: DinPetPalette.paper,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Form(
            key: _formKey,
            autovalidateMode: _didAttemptSubmit
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '3. Thông tin khách hàng & bé cưng',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: DinPetPalette.ink,
                  ),
                ),
                const SizedBox(height: 12),
                if (_myPets.isNotEmpty) ...[
                  const Text(
                    'Chọn nhanh từ Thú cưng của tôi',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: DinPetPalette.muted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _myPets.map((pet) {
                      final active = _selectedPetProfileId == pet.id;
                      final sp = (pet.fields['species'] ?? '').toString();
                      return ChoiceChip(
                        label: Text('${pet.name}${sp.isNotEmpty ? " ($sp)" : ""}'),
                        selected: active,
                        showCheckmark: false,
                        selectedColor: DinPetPalette.skyTint,
                        backgroundColor: _kPillFill,
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedPetProfileId = pet.id;
                              _petNameCtrl.text = pet.name;
                              if (sp == 'Mèo' || sp == 'Chó') {
                                _petSpecies = sp;
                              }
                            } else {
                              _selectedPetProfileId = null;
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                ],
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: _kPillFill,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      for (final species in const ['Chó', 'Mèo'])
                        Expanded(
                          child: _BookingPill(
                            label: species,
                            selected: _petSpecies == species,
                            onTap: () =>
                                setState(() => _petSpecies = species),
                            unselectedColor: Colors.transparent,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _petNameCtrl,
                  decoration: _pillInputDecoration(
                    labelText: 'Tên bé cưng *',
                    hintText: 'VD: Mochi, Bông...',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Vui lòng nhập tên bé cưng'
                      : null,
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _customerNameCtrl,
                  decoration: _pillInputDecoration(
                    labelText: 'Họ và tên khách hàng *',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Vui lòng nhập họ tên'
                      : null,
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: _pillInputDecoration(
                    labelText: 'Số điện thoại liên hệ *',
                  ),
                  validator: (v) => (v == null || v.trim().length < 7)
                      ? 'Vui lòng nhập số điện thoại hợp lệ'
                      : null,
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _noteCtrl,
                  maxLines: 2,
                  decoration: _pillInputDecoration(
                    labelText: 'Lưu ý dị ứng / vùng nhạy cảm (tùy chọn)',
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: _submitting ? null : _submitBooking,
                    style: FilledButton.styleFrom(
                      backgroundColor: _kActiveDark,
                      foregroundColor: Colors.white,
                      elevation: 0,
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
                        : const Text(
                            'Đặt lịch & giữ chỗ',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMyBookingsTab(BuildContext context, AppController controller) {
    if (controller.customer == null) {
      return DinPetEmptyState(
        icon: Icons.event_note_outlined,
        title: 'Đăng nhập để xem lịch hẹn của bạn',
        subtitle: 'Đăng nhập để quản lý và tìm kiếm lịch hẹn của bé.',
        action: SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: () => dinPetNavigate(context, AppRoutes.account),
            style: FilledButton.styleFrom(
              backgroundColor: _kActiveDark,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 28),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: const Text(
              'Đăng nhập ngay',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      );
    }

    if (_loadingBookings) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_bookingsError != null) {
      return DinPetErrorState(
        message: _bookingsError!,
        onRetry: _loadMyBookings,
      );
    }
    if (_myBookings.isEmpty) {
      return DinPetEmptyState(
        icon: Icons.spa_outlined,
        title: 'Bạn chưa có lịch hẹn nào',
        subtitle: 'Bấm "Đặt lịch mới" để giữ chỗ spa cho bé.',
        action: SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: () =>
                _tabController.animateTo(BookingScreen.newBookingTabIndex),
            style: FilledButton.styleFrom(
              backgroundColor: _kActiveDark,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 28),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: const Text(
              'Đặt lịch mới',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      );
    }

    final filtered = _filteredAndSortedBookings();

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppTheme.spacing,
            10,
            AppTheme.spacing,
            4,
          ),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (value) => setState(() => _searchQuery = value),
            textInputAction: TextInputAction.search,
            decoration: dinPetInputDecoration(
              hintText: 'Tìm mã hẹn, tên bé hoặc dịch vụ...',
              prefixIcon: Icons.search_rounded,
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Xoá từ khoá',
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    )
                  : null,
              radius: 22,
              fillColor: _kPillFill,
              focusedColor: _kActiveDark,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
        ),
        SizedBox(
          height: 46,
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
              padding: EdgeInsets.symmetric(
                horizontal: AppTheme.spacing,
                vertical: 6,
              ),
              children: [
                for (final entry in const [
                  (_BookingFilter.all, 'Tất cả'),
                  (_BookingFilter.held, 'Đang giữ chỗ'),
                  (_BookingFilter.approved, 'Đã xác nhận'),
                  (_BookingFilter.cancelled, 'Đã huỷ'),
                  (_BookingFilter.completed, 'Đã xong'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.$2),
                      selected: _bookingFilter == entry.$1,
                      showCheckmark: false,
                      selectedColor: _kActiveDark,
                      backgroundColor: _kPillFill,
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _bookingFilter == entry.$1
                            ? Colors.white
                            : DinPetPalette.ink,
                      ),
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onSelected: (_) =>
                          setState(() => _bookingFilter = entry.$1),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? DinPetEmptyState(
                  icon: Icons.filter_list_off_rounded,
                  title: 'Không tìm thấy lịch hẹn phù hợp',
                  subtitle: 'Thử đổi từ khoá hoặc chọn trạng thái khác.',
                  action: TextButton(
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {
                        _searchQuery = '';
                        _bookingFilter = _BookingFilter.all;
                      });
                    },
                    child: const Text(
                      'Xoá bộ lọc',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadMyBookings,
                  child: ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.spacing,
                      8,
                      AppTheme.spacing,
                      96,
                    ),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => _BookingCard(
                      booking: filtered[index],
                      services: _services,
                      isAccountBooking: true,
                      onChanged: () async {
                        await _loadMyBookings();
                        await _loadSlots();
                      },
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _BookingPill extends StatelessWidget {
  const _BookingPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.unselectedColor = _kPillFill,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final bool enabled;
  final Color unselectedColor;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? _kActiveDark
        : (enabled ? unselectedColor : _kPillFill.withValues(alpha: 0.6));
    final fg = selected
        ? Colors.white
        : (enabled ? DinPetPalette.ink : DinPetPalette.muted);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({
    required this.booking,
    required this.services,
    this.isAccountBooking = false,
    this.onChanged,
  });

  final Booking booking;
  final List<CareService> services;
  final bool isAccountBooking;
  final Future<void> Function()? onChanged;

  String _statusText(BookingStatus s) => switch (s) {
    BookingStatus.held => 'Đang giữ chỗ',
    BookingStatus.waitlist => 'Danh sách chờ',
    BookingStatus.approved => 'Đã xác nhận',
    BookingStatus.completed => 'Hoàn tất',
    BookingStatus.rejected => 'Đã hủy / Từ chối',
    BookingStatus.expired => 'Hết hạn giữ chỗ',
  };

  @override
  Widget build(BuildContext context) {
    final matchedServices = services
        .where((s) => booking.request.serviceIds.contains(s.id))
        .toList();
    final serviceNames = booking.serviceName.isNotEmpty
        ? booking.serviceName
        : (matchedServices.isNotEmpty
            ? matchedServices.map((s) => s.name).join(', ')
            : booking.request.serviceIds.join(', '));
    final total = matchedServices.fold<int>(0, (sum, s) => sum + s.price);

    final controller = DinPetScope.read(context);
    final DateTime? holdDeadline = booking.status == BookingStatus.held
        ? (controller.liveMode
              ? booking.holdExpiresAt
              : (booking.holdExpiresAt ??
                    DinPetFeatureBridge.instance.ensureHoldDeadline(booking.code)))
        : null;
    final canCancel = controller.liveMode &&
        isAccountBooking &&
        (booking.status == BookingStatus.held ||
            booking.status == BookingStatus.waitlist) &&
        (holdDeadline == null || holdDeadline.isAfter(DateTime.now()));

    final t = booking.request.time;
    final dateStr =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} • ${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year}';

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '${booking.request.petName} (${booking.request.species})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: DinPetPalette.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: booking.status == BookingStatus.held
                        ? _kSelectedRose
                        : booking.status == BookingStatus.completed
                            ? const Color(0xFFE6F4EE)
                            : _kSelectedPastel,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _statusText(booking.status),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: booking.status == BookingStatus.held
                          ? DinPetPalette.ctaRed
                          : booking.status == BookingStatus.completed
                              ? DinPetPalette.success
                              : DinPetPalette.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Mã: ${booking.code}',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: DinPetPalette.muted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Dịch vụ: $serviceNames',
            style: const TextStyle(fontSize: 13.5, color: DinPetPalette.ink),
          ),
          const SizedBox(height: 4),
          Text(
            'Thời gian: $dateStr',
            style: const TextStyle(fontSize: 13, color: DinPetPalette.muted),
          ),
          if (holdDeadline != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _kSelectedRose,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(
                    Icons.timer_outlined,
                    size: 18,
                    color: DinPetPalette.ctaRed,
                  ),
                  _HoldCountdownText(deadline: holdDeadline),
                  if (total > 0 && !controller.liveMode)
                    TextButton(
                      onPressed: () => SepayQrDialog.show(
                        context,
                        referenceCode: booking.code,
                        amount: total,
                        description: 'Thanh toán lịch spa ${booking.code}',
                      ),
                      child: const Text('SePay QR (Mock)'),
                    )
                  else if (controller.liveMode && controller.sepaySandboxEnabled)
                    TextButton(
                      onPressed: () => _openSpaSandboxDialog(context, booking.code),
                      child: const Text('Thanh toán Spa (Test)'),
                    ),
                ],
              ),
            ),
          ],
          if (canCancel) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _confirmCancelBooking(context, booking.code),
                style: TextButton.styleFrom(
                  foregroundColor: DinPetPalette.ctaRed,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text(
                  'Hủy lịch',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmCancelBooking(BuildContext context, String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hủy lịch hẹn?'),
        content: Text(
          'Bạn có chắc muốn hủy lịch hẹn #$id? Khung giờ giữ chỗ sẽ được giải phóng ngay.',
        ),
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
      await DinPetScope.read(context).cancelJavaBooking(id);
      if (onChanged != null) {
        await onChanged!();
      }
      if (context.mounted) {
        showDinPetToast(context, 'Đã hủy lịch hẹn #$id.');
      }
    } catch (e) {
      if (context.mounted) {
        showDinPetToast(context, dinPetErrorMessage(e), isError: true);
      }
    }
  }

  Future<void> _openSpaSandboxDialog(BuildContext context, String idOrCode) async {
    final controller = DinPetScope.read(context);
    final reqId = isAccountBooking ? idOrCode : null;
    final guestCode = isAccountBooking ? null : idOrCode;
    try {
      var bill = await controller.loadJavaSpaBill(
        requestId: reqId,
        code: guestCode,
      );
      if (bill.canStart && (bill.reference == null || bill.reference!.isEmpty)) {
        bill = await controller.startJavaSpaSandbox(
          requestId: reqId,
          code: guestCode,
        );
      }
      if (!context.mounted) return;

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Hóa đơn Spa (SePay Test)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Số tiền: ${formatVnd(bill.amount)}'),
              if (bill.reference != null && bill.reference!.isNotEmpty)
                Text('Mã tham chiếu thử: ${bill.reference}'),
              const SizedBox(height: 6),
              Text(
                bill.paid
                    ? 'Trạng thái: Đã thanh toán (Test)'
                    : 'Trạng thái: Chờ xác nhận mô phỏng trên backend test',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: bill.paid ? DinPetPalette.success : DinPetPalette.primary,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
            if (!bill.paid &&
                bill.reference != null &&
                bill.reference!.isNotEmpty)
              FilledButton(
                onPressed: () async {
                  try {
                    await controller.confirmJavaSpaSandbox(
                      bill.reference!,
                      requestId: reqId,
                      code: guestCode,
                    );
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    showDinPetToast(
                      context,
                      'Đã xác nhận thanh toán Spa mô phỏng trên backend test.',
                    );
                  } catch (e) {
                    if (!ctx.mounted) return;
                    showDinPetToast(ctx, dinPetErrorMessage(e), isError: true);
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: DinPetPalette.success,
                ),
                child: const Text('Xác nhận SePay Sandbox'),
              ),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      showDinPetToast(context, dinPetErrorMessage(e), isError: true);
    }
  }
}

/// Widget đếm ngược giữ chỗ cô lập để chỉ cập nhật nhãn thời gian mỗi giây,
/// không gây rebuild toàn bộ màn hình đặt lịch.
class _HoldCountdownText extends StatefulWidget {
  const _HoldCountdownText({required this.deadline});

  final DateTime deadline;

  @override
  State<_HoldCountdownText> createState() => _HoldCountdownTextState();
}

class _HoldCountdownTextState extends State<_HoldCountdownText> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!widget.deadline.isAfter(DateTime.now())) {
        _timer?.cancel();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.deadline.difference(DateTime.now());
    final label = remaining.isNegative
        ? '00:00'
        : '${remaining.inMinutes.toString().padLeft(2, '0')}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}';
    return Text(
      'Giữ chỗ còn lại: $label',
      style: const TextStyle(
        fontWeight: FontWeight.w800,
        color: DinPetPalette.ctaRed,
        fontSize: 13,
      ),
    );
  }
}
