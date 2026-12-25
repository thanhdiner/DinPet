import 'access.dart';
import 'models.dart';

abstract interface class AuthRepository {
  Future<Account> signIn(
    String identifier,
    String password, {
    required bool staff,
  });
  Future<Account> register(
    String name,
    String email,
    String password, {
    required bool staff,
    String? username,
  });
  Future<void> requestAuthLink(
    String email,
    AuthLinkPurpose purpose, {
    required bool staff,
  });
  Future<void> redeemAuthLink(
    String token,
    AuthLinkPurpose purpose, {
    String? password,
  });
  Future<Account> changePassword(
    Account account,
    String current,
    String password,
  );
  Future<Account> updateName(Account account, String name);
  Future<void> signOut(Account account);
  Account? current(String id);
  StaffGroup? group(String? id);
}

abstract interface class StoreRepository {
  Future<List<Product>> products({String query = '', String? categoryId});
  Future<List<ProductCategory>> categories();
  Future<Product?> product(String id);
  Future<List<Product>> variants(String id);
  Future<List<CareService>> services();
  Future<Order> checkout(
    CheckoutDetails details,
    List<CartLine> cart,
    String? customerId,
  );
  void simulateOnlinePayment(String code);
  Future<List<Order>> orders(String customerId);
  Future<OrderTracking?> lookupOrder(String code, String phone);
  Future<List<BookingSlot>> slots(DateTime date, Set<String> serviceIds);
  Future<Booking> book(BookingRequest request, String? customerId);
  Future<Booking?> lookupBooking(String code);
  Future<List<Booking>> bookings(String customerId);
  Future<int> previewCoupon(String code, int subtotal);
  Future<void> sendContact(ContactMessage message);
}
