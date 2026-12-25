import 'package:flutter/foundation.dart';

import '../../domain/access.dart';
import '../../domain/models.dart';

/// Mô hình địa chỉ giao hàng nhiều địa chỉ (sẵn sàng ánh xạ API thật khi CX cập nhật contract).
class CustomerAddress {
  const CustomerAddress({
    required this.id,
    required this.recipientName,
    required this.phone,
    required this.province,
    required this.ward,
    required this.street,
    this.isDefault = false,
  });

  final String id;
  final String recipientName;
  final String phone;
  final String province;
  final String ward;
  final String street;
  final bool isDefault;

  factory CustomerAddress.fromJson(Map<String, dynamic> item) =>
      CustomerAddress(
        id: (item['id'] ?? '').toString(),
        recipientName: (item['recipientName'] ?? '').toString(),
        phone: (item['phone'] ?? '').toString(),
        province: (item['province'] ?? item['city'] ?? '').toString(),
        ward: (item['ward'] ?? '').toString(),
        street: (item['streetAddress'] ?? item['street'] ?? '').toString(),
        isDefault: item['isDefault'] == true,
      );

  String get formattedAddress => [street, ward, province]
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .join(', ');

  CustomerAddress copyWith({
    String? id,
    String? recipientName,
    String? phone,
    String? province,
    String? ward,
    String? street,
    bool? isDefault,
  }) => CustomerAddress(
    id: id ?? this.id,
    recipientName: recipientName ?? this.recipientName,
    phone: phone ?? this.phone,
    province: province ?? this.province,
    ward: ward ?? this.ward,
    street: street ?? this.street,
    isDefault: isDefault ?? this.isDefault,
  );
}

/// Hồ sơ mở rộng lưu cục bộ trong chế độ mock (các trường chưa có trên `Account`).
class CustomerExtendedProfile {
  const CustomerExtendedProfile({
    this.avatarBytes,
    this.phone = '',
    this.address = '',
    this.birthDate,
    this.gender = '',
    this.notifyBookingEmail = true,
    this.notifyOrderEmail = true,
    this.notifyPromotions = false,
  });

  final Uint8List? avatarBytes;
  final String phone;
  final String address;
  final DateTime? birthDate;
  final String gender;
  final bool notifyBookingEmail;
  final bool notifyOrderEmail;
  final bool notifyPromotions;

  CustomerExtendedProfile copyWith({
    Uint8List? avatarBytes,
    bool clearAvatar = false,
    String? phone,
    String? address,
    DateTime? birthDate,
    bool clearBirthDate = false,
    String? gender,
    bool? notifyBookingEmail,
    bool? notifyOrderEmail,
    bool? notifyPromotions,
  }) => CustomerExtendedProfile(
    avatarBytes: clearAvatar ? null : (avatarBytes ?? this.avatarBytes),
    phone: phone ?? this.phone,
    address: address ?? this.address,
    birthDate: clearBirthDate ? null : (birthDate ?? this.birthDate),
    gender: gender ?? this.gender,
    notifyBookingEmail: notifyBookingEmail ?? this.notifyBookingEmail,
    notifyOrderEmail: notifyOrderEmail ?? this.notifyOrderEmail,
    notifyPromotions: notifyPromotions ?? this.notifyPromotions,
  );
}

/// Thông báo khách hàng trong chế độ mock.
class MockCustomerNotification {
  const MockCustomerNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.createdAt,
    this.read = false,
  });

  final String id;
  final String title;
  final String message;
  final DateTime createdAt;
  final bool read;

  MockCustomerNotification copyWith({bool? read}) => MockCustomerNotification(
    id: id,
    title: title,
    message: message,
    createdAt: createdAt,
    read: read ?? this.read,
  );
}

/// Đánh giá sản phẩm (dùng chung cho dữ liệu thật từ API và mock khi chạy offline).
class MockProductReview {
  const MockProductReview({
    required this.id,
    required this.author,
    required this.rating,
    required this.comment,
    this.title,
    this.createdAt,
    this.variantLabel,
    this.verifiedPurchase = false,
    this.images = const [],
    this.shopReply,
  });

  final String id;
  final String author;
  final int rating;
  final String comment;
  final String? title;
  final DateTime? createdAt;
  final String? variantLabel;
  final bool verifiedPurchase;
  final List<String> images;
  final String? shopReply;
}

/// Cầu nối mock tách biệt cho các tính năng mở rộng chưa có trên `AppController`:
/// - Hồ sơ thú cưng cá nhân
/// - Đánh giá sản phẩm chi tiết (có ảnh, phân loại đã mua, phản hồi cửa hàng)
/// - Danh sách sản phẩm yêu thích
/// - Đồng hồ giữ chỗ 30 phút
class DinPetFeatureBridge {
  DinPetFeatureBridge._();

  static final DinPetFeatureBridge instance = DinPetFeatureBridge._();

  final Set<String> _favoriteProductIds = {};
  final ValueNotifier<Set<String>> favoritesNotifier =
      ValueNotifier<Set<String>>(const {});

  final Map<String, List<MockProductReview>> _reviews = {
    'food': [
      MockProductReview(
        id: 'rv-1',
        author: 'Minh Anh',
        rating: 5,
        comment: 'Bé mèo nhà mình ăn rất hợp, hạt thơm và không bị ngấy.',
        createdAt: DateTime(2026, 11, 20),
        variantLabel: 'Gói 1.5kg',
        verifiedPurchase: true,
        images: const [
          'assets/images/dinpet/products/stainless-steel-bowl-inuse.jpg',
        ],
        shopReply:
            'DinPet cảm ơn Minh Anh đã tin chọn cho bé! Chúc bé luôn ăn ngon và khỏe mạnh ạ.',
      ),
      MockProductReview(
        id: 'rv-1b',
        author: 'Ngọc Trâm',
        rating: 4,
        comment: 'Đóng gói kỹ, giao nhanh. Bé ăn ổn nhưng mình muốn thêm vị cá hồi.',
        createdAt: DateTime(2026, 12, 2),
        variantLabel: 'Gói 500g',
        verifiedPurchase: true,
      ),
    ],
    'toy': [
      MockProductReview(
        id: 'rv-2',
        author: 'Quang Huy',
        rating: 5,
        comment: 'Chất liệu bền, đàn hồi tốt, bé Corgi chơi cả ngày không chán.',
        createdAt: DateTime(2026, 11, 24),
        variantLabel: 'Cỡ lớn',
        verifiedPurchase: true,
        images: const [
          'assets/images/dinpet/products/toy-ball-inuse.jpg',
        ],
        shopReply:
            'Cảm ơn Quang Huy đã ủng hộ DinPet! Nếu cần thêm đồ chơi vận động cứ nhắn tiệm nhé.',
      ),
      MockProductReview(
        id: 'rv-2b',
        author: 'Thu Hà',
        rating: 4,
        comment: 'Bóng đẹp, màu dịu, bé Poodle nhà mình rất thích rượt theo.',
        createdAt: DateTime(2026, 12, 6),
        variantLabel: 'Tiêu chuẩn',
        verifiedPurchase: true,
      ),
    ],
  };

  /// Album ảnh thực tế theo từng sản phẩm dựa trên các file cutout/studio/inuse có sẵn.
  static const Map<String, List<String>> _galleryByStem = {
    'stainless-steel-bowl': [
      'assets/images/dinpet/products/stainless-steel-bowl-cutout.webp',
      'assets/images/dinpet/products/stainless-steel-bowl.webp',
      'assets/images/dinpet/products/stainless-steel-bowl-inuse.jpg',
    ],
    'toy-ball': [
      'assets/images/dinpet/products/toy-ball-cutout.webp',
      'assets/images/dinpet/products/toy-ball.webp',
      'assets/images/dinpet/products/toy-ball-inuse.jpg',
    ],
    'pet-shampoo': [
      'assets/images/dinpet/products/pet-shampoo-cutout.webp',
      'assets/images/dinpet/products/pet-shampoo.webp',
      'assets/images/dinpet/products/pet-shampoo-inuse.jpg',
    ],
    'slicker-brush': [
      'assets/images/dinpet/products/slicker-brush-cutout.webp',
      'assets/images/dinpet/products/slicker-brush.webp',
      'assets/images/dinpet/products/slicker-brush-inuse.jpg',
    ],
    'nail-clippers': [
      'assets/images/dinpet/products/nail-clippers-cutout.webp',
      'assets/images/dinpet/products/nail-clippers.webp',
      'assets/images/dinpet/products/nail-clippers-inuse.jpg',
    ],
    'pet-leash': [
      'assets/images/dinpet/products/pet-leash-cutout.webp',
      'assets/images/dinpet/products/pet-leash.webp',
      'assets/images/dinpet/products/pet-leash-inuse.jpg',
    ],
    'cat-teaser': [
      'assets/images/dinpet/products/cat-teaser.jpg',
      'assets/images/dinpet/products/cat-teaser-inuse.jpg',
    ],
    'ear-wipes': [
      'assets/images/dinpet/products/ear-wipes.jpg',
      'assets/images/dinpet/products/ear-wipes-inuse.jpg',
    ],
    'odor-spray': [
      'assets/images/dinpet/products/odor-spray.jpg',
      'assets/images/dinpet/products/odor-spray-inuse.jpg',
    ],
    'pet-carrier': [
      'assets/images/dinpet/products/pet-carrier.jpg',
      'assets/images/dinpet/products/pet-carrier-inuse.jpg',
    ],
    'pet-hoodie': [
      'assets/images/dinpet/products/pet-hoodie.jpg',
      'assets/images/dinpet/products/pet-hoodie-inuse.jpg',
    ],
  };

  List<String> galleryFor(Product product) {
    final primary = product.imageUrl?.trim();
    if (primary == null || primary.isEmpty) return const [];
    for (final entry in _galleryByStem.entries) {
      if (primary.contains(entry.key)) {
        final ordered = [
          primary,
          ...entry.value.where((img) => img != primary),
        ];
        return ordered;
      }
    }
    return [primary];
  }

  Set<String> get favoriteProductIds =>
      Set.unmodifiable(_favoriteProductIds);

  bool isFavoriteProduct(String productId) =>
      _favoriteProductIds.contains(productId);

  void replaceFavoriteProducts(Iterable<String> productIds) {
    _favoriteProductIds
      ..clear()
      ..addAll(productIds);
    favoritesNotifier.value = Set.unmodifiable(_favoriteProductIds);
  }

  void clearFavoriteProducts() {
    _favoriteProductIds.clear();
    favoritesNotifier.value = const {};
  }

  bool toggleFavoriteProduct(String productId) {
    final bool added;
    if (_favoriteProductIds.remove(productId)) {
      added = false;
    } else {
      _favoriteProductIds.add(productId);
      added = true;
    }
    favoritesNotifier.value = Set.unmodifiable(_favoriteProductIds);
    return added;
  }

  final List<BusinessRecord> _customerPets = [
    BusinessRecord(
      'pet-1',
      'Mochi',
      status: 'Đang theo dõi',
      fields: {
        'species': 'Mèo',
        'breed': 'Anh lông ngắn',
        'weight': '4.2 kg',
        'notes': 'Nhạy cảm vùng tai, thích nước ấm vừa.',
      },
    ),
    BusinessRecord(
      'pet-2',
      'Bông',
      status: 'Bình thường',
      fields: {
        'species': 'Chó',
        'breed': 'Poodle Tiny',
        'weight': '3.5 kg',
        'notes': 'Không dị ứng, cần chải kỹ vùng chân.',
      },
    ),
  ];

  final Map<String, DateTime> _holdDeadlines = {};

  DateTime ensureHoldDeadline(String bookingCode) {
    return _holdDeadlines.putIfAbsent(
      bookingCode,
      () => DateTime.now().add(const Duration(minutes: 30)),
    );
  }

  List<MockProductReview> reviewsFor(String productId) =>
      List.unmodifiable(_reviews[productId] ?? const []);

  void addReview({
    required String productId,
    required String author,
    required int rating,
    required String comment,
    String? variantLabel,
    bool verifiedPurchase = false,
    List<String> images = const [],
  }) {
    final list = _reviews.putIfAbsent(productId, () => []);
    list.insert(
      0,
      MockProductReview(
        id: 'rv-${DateTime.now().millisecondsSinceEpoch}',
        author: author.trim().isEmpty ? 'Khách hàng DinPet' : author.trim(),
        rating: rating,
        comment: comment.trim(),
        createdAt: DateTime.now(),
        variantLabel: variantLabel,
        verifiedPurchase: verifiedPurchase,
        images: images,
      ),
    );
  }

  List<BusinessRecord> get customerPets => List.unmodifiable(_customerPets);

  void saveCustomerPet({
    String? id,
    required String name,
    required String species,
    required String breed,
    required String weight,
    required String notes,
  }) {
    final record = BusinessRecord(
      id ?? 'pet-${DateTime.now().millisecondsSinceEpoch}',
      name.trim(),
      status: 'Đang theo dõi',
      fields: {
        'species': species.trim(),
        'breed': breed.trim(),
        'weight': weight.trim(),
        'notes': notes.trim(),
      },
    );
    final idx = _customerPets.indexWhere((p) => p.id == record.id);
    if (idx >= 0) {
      _customerPets[idx] = record;
    } else {
      _customerPets.insert(0, record);
    }
  }

  void deleteCustomerPet(String id) {
    _customerPets.removeWhere((p) => p.id == id);
  }

  final Map<String, CustomerExtendedProfile> _customerProfiles = {};
  final Map<String, List<MockCustomerNotification>> _customerNotifications = {
    'customer': [
      MockCustomerNotification(
        id: 'n-1',
        title: 'Chào mừng đến với DinPet',
        message: 'Hoàn thiện hồ sơ cá nhân để đặt lịch spa và nhận hàng nhanh hơn.',
        createdAt: DateTime(2026, 12, 20, 9, 30),
      ),
      MockCustomerNotification(
        id: 'n-2',
        title: 'Nhắc lịch chăm sóc bé',
        message: 'Đặt lịch tắm spa trước để giữ khung giờ trống ưu tiên.',
        createdAt: DateTime(2026, 12, 22, 14, 15),
        read: true,
      ),
    ],
  };

  CustomerExtendedProfile profileFor(Account account) {
    return _customerProfiles.putIfAbsent(
      account.id,
      () => CustomerExtendedProfile(phone: account.phone),
    );
  }

  void saveProfile(String customerId, CustomerExtendedProfile profile) {
    _customerProfiles[customerId] = profile;
  }

  List<MockCustomerNotification> notificationsFor(String customerId) =>
      List.unmodifiable(_customerNotifications[customerId] ?? const []);

  void markNotificationsRead(String customerId, {String? id}) {
    final list = _customerNotifications[customerId];
    if (list == null) return;
    _customerNotifications[customerId] = [
      for (final item in list)
        if (id == null || item.id == id) item.copyWith(read: true) else item,
    ];
  }

  final Map<String, List<CustomerAddress>> _customerAddresses = {
    'customer': [
      const CustomerAddress(
        id: 'addr-1',
        recipientName: 'Khách hàng thử',
        phone: '0901234567',
        province: 'TP. Hồ Chí Minh',
        ward: 'Phường Bến Nghé',
        street: '123 Lê Lợi',
        isDefault: true,
      ),
    ],
  };

  List<CustomerAddress> addressesFor(String customerId) =>
      List.unmodifiable(_customerAddresses[customerId] ?? const []);

  CustomerAddress? defaultAddressFor(String customerId) {
    final list = _customerAddresses[customerId];
    if (list == null || list.isEmpty) return null;
    return list.firstWhere(
      (a) => a.isDefault,
      orElse: () => list.first,
    );
  }

  void saveAddress(String customerId, CustomerAddress address) {
    final list = List<CustomerAddress>.from(
      _customerAddresses[customerId] ?? const [],
    );
    final idx = list.indexWhere((a) => a.id == address.id);
    final shouldBeDefault = address.isDefault || list.isEmpty;
    final next = address.copyWith(isDefault: shouldBeDefault);
    if (shouldBeDefault) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].isDefault) list[i] = list[i].copyWith(isDefault: false);
      }
    }
    if (idx >= 0) {
      list[idx] = next;
    } else {
      list.insert(0, next);
    }
    if (list.isNotEmpty && !list.any((a) => a.isDefault)) {
      list[0] = list[0].copyWith(isDefault: true);
    }
    _customerAddresses[customerId] = list;
    _syncDefaultAddressToProfile(customerId);
  }

  void setDefaultAddress(String customerId, String addressId) {
    final list = _customerAddresses[customerId];
    if (list == null) return;
    _customerAddresses[customerId] = [
      for (final item in list)
        item.copyWith(isDefault: item.id == addressId),
    ];
    _syncDefaultAddressToProfile(customerId);
  }

  void deleteAddress(String customerId, String addressId) {
    final list = List<CustomerAddress>.from(
      _customerAddresses[customerId] ?? const [],
    );
    list.removeWhere((a) => a.id == addressId);
    if (list.isNotEmpty && !list.any((a) => a.isDefault)) {
      list[0] = list[0].copyWith(isDefault: true);
    }
    _customerAddresses[customerId] = list;
    _syncDefaultAddressToProfile(customerId);
  }

  void _syncDefaultAddressToProfile(String customerId) {
    final existing = _customerProfiles[customerId];
    if (existing == null) return;
    final def = defaultAddressFor(customerId);
    _customerProfiles[customerId] = existing.copyWith(
      address: def?.formattedAddress ?? '',
    );
  }
}
