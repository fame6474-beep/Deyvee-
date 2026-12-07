import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/models.dart';

/// Local persistence cache & real-time network monitor.
class OfflineSyncService {
  static const String _productsBoxName = 'deviyee_products_box';
  static const String _ordersBoxName = 'deviyee_orders_box';
  static const String _kotsBoxName = 'deviyee_kots_box';
  static const String _notificationsBoxName = 'deviyee_notifications_box';
  static const String _syncQueueBoxName = 'deviyee_sync_queue_box';
  static const String _sessionBoxName = 'deviyee_session_box';

  late Box _productsBox;
  late Box _ordersBox;
  late Box _kotsBox;
  late Box _notificationsBox;
  late Box _sessionBox;

  bool isOnline = true;
  bool suppressMutationHook = false;
  VoidCallback? onSharedMutation;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  void _notifyMutation() {
    if (!suppressMutationHook) {
      onSharedMutation?.call();
    }
  }

  Future<void> init({
    required void Function(bool online) onConnectivityChanged,
  }) async {
    await Hive.initFlutter();
    _productsBox = await Hive.openBox(_productsBoxName);
    _ordersBox = await Hive.openBox(_ordersBoxName);
    _kotsBox = await Hive.openBox(_kotsBoxName);
    _notificationsBox = await Hive.openBox(_notificationsBoxName);
    _sessionBox = await Hive.openBox(_sessionBoxName);

    if (await Hive.boxExists(_syncQueueBoxName)) {
      final legacyQueue = await Hive.openBox(_syncQueueBoxName);
      await legacyQueue.clear();
      await legacyQueue.close();
    }

    final initial = await Connectivity().checkConnectivity();
    isOnline = !initial.contains(ConnectivityResult.none);

    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      final nowOnline = !results.contains(ConnectivityResult.none);
      if (isOnline != nowOnline) {
        isOnline = nowOnline;
        onConnectivityChanged(nowOnline);
      }
    });
  }

  void dispose() {
    _connSub?.cancel();
  }

  // Products
  bool get isMenuSeeded => _sessionBox.get('menu_seeded_v2') == true;

  Future<void> markMenuSeeded() async {
    await _sessionBox.put('menu_seeded_v2', true);
  }

  List<Product> loadProducts() {
    return _productsBox.values
        .map((e) => Product.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveProducts(List<Product> products) async {
    await _productsBox.clear();
    for (final p in products) {
      await _productsBox.put(p.id, p.toMap());
    }
    _notifyMutation();
  }

  // Tables & Categories
  List<String>? loadTables() {
    final raw = _sessionBox.get('restaurant_tables');
    if (raw is List) {
      return raw.map((e) => e.toString()).toList();
    }
    return null;
  }

  Future<void> saveTables(List<String> tables) async {
    await _sessionBox.put('restaurant_tables', tables);
    _notifyMutation();
  }

  List<String>? loadCategories() {
    final raw = _sessionBox.get('restaurant_categories');
    if (raw is List) {
      return raw.map((e) => e.toString()).toList();
    }
    return null;
  }

  Future<void> saveCategories(List<String> categories) async {
    await _sessionBox.put('restaurant_categories', categories);
    _notifyMutation();
  }

  // Table Zone / Area Mapping (Main Hall, AC, Garden, Takeaway, etc.)
  Map<String, String>? loadTableAreas() {
    final raw = _sessionBox.get('table_areas');
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return null;
  }

  Future<void> saveTableAreas(Map<String, String> areas) async {
    await _sessionBox.put('table_areas', areas);
    _notifyMutation();
  }

  // Held Orders (Parked drafts without KOT)
  List<HeldOrder>? loadHeldOrders() {
    final raw = _sessionBox.get('held_orders');
    if (raw is List) {
      return raw
          .map((e) => HeldOrder.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    return null;
  }

  Future<void> saveHeldOrders(List<HeldOrder> list) async {
    await _sessionBox.put('held_orders', list.map((e) => e.toMap()).toList());
    _notifyMutation();
  }

  // Delivery Riders
  List<String>? loadDeliveryRiders() {
    final raw = _sessionBox.get('delivery_riders');
    if (raw is List) {
      return raw.map((e) => e.toString()).toList();
    }
    return null;
  }

  Future<void> saveDeliveryRiders(List<String> riders) async {
    await _sessionBox.put('delivery_riders', riders);
    _notifyMutation();
  }

  // Cancelled KOT audit counter
  int loadCancelledKotsCount() =>
      (_sessionBox.get('cancelled_kots_count') as num?)?.toInt() ?? 0;

  Future<void> saveCancelledKotsCount(int count) async {
    await _sessionBox.put('cancelled_kots_count', count);
    _notifyMutation();
  }

  // Daily Expenses
  List<DailyExpenseItem>? loadExpenses() {
    final raw = _sessionBox.get('daily_expenses');
    if (raw is List) {
      return raw
          .map((e) => DailyExpenseItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    return null;
  }

  Future<void> saveExpenses(List<DailyExpenseItem> expenses) async {
    await _sessionBox.put(
      'daily_expenses',
      expenses.map((e) => e.toMap()).toList(),
    );
    _notifyMutation();
  }

  // Visible Staff Accounts
  int loadStaffAuthVersion() =>
      (_sessionBox.get('staff_auth_version') as num?)?.toInt() ?? 1;

  Future<void> saveStaffAuthVersion(int version) async {
    await _sessionBox.put('staff_auth_version', version);
  }

  List<AppUser>? loadStaffAccounts() {
    final raw = _sessionBox.get('staff_accounts');
    if (raw is List) {
      return raw
          .map((e) => AppUser.fromMap(Map<String, dynamic>.from(e as Map)))
          .where((u) => !u.role.isHidden)
          .toList();
    }
    return null;
  }

  Future<void> saveStaffAccounts(List<AppUser> staff) async {
    await _sessionBox.put(
      'staff_accounts',
      staff.where((u) => !u.role.isHidden).map((e) => e.toMap()).toList(),
    );
    _notifyMutation();
  }

  // Raw Ingredients, Vendors, Purchase Orders
  List<RawIngredient>? loadRawIngredients() {
    final raw = _sessionBox.get('raw_ingredients');
    if (raw is List) {
      return raw
          .map((e) => RawIngredient.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    return null;
  }

  Future<void> saveRawIngredients(List<RawIngredient> list) async {
    await _sessionBox.put(
        'raw_ingredients', list.map((e) => e.toMap()).toList());
    _notifyMutation();
  }

  List<Vendor>? loadVendors() {
    final raw = _sessionBox.get('vendors');
    if (raw is List) {
      return raw
          .map((e) => Vendor.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    return null;
  }

  Future<void> saveVendors(List<Vendor> list) async {
    await _sessionBox.put('vendors', list.map((e) => e.toMap()).toList());
    _notifyMutation();
  }

  List<PurchaseOrder>? loadPurchaseOrders() {
    final raw = _sessionBox.get('purchase_orders');
    if (raw is List) {
      return raw
          .map((e) => PurchaseOrder.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    return null;
  }

  Future<void> savePurchaseOrders(List<PurchaseOrder> list) async {
    await _sessionBox.put(
        'purchase_orders', list.map((e) => e.toMap()).toList());
    _notifyMutation();
  }

  // Customer CRM, Promo Coupons, Table Reservations, Restaurant Settings
  List<CustomerProfile>? loadCustomers() {
    final raw = _sessionBox.get('customers');
    if (raw is List) {
      return raw
          .map((e) => CustomerProfile.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    return null;
  }

  Future<void> saveCustomers(List<CustomerProfile> list) async {
    await _sessionBox.put('customers', list.map((e) => e.toMap()).toList());
    _notifyMutation();
  }

  List<PromoCoupon>? loadCoupons() {
    final raw = _sessionBox.get('promo_coupons');
    if (raw is List) {
      return raw
          .map((e) => PromoCoupon.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    return null;
  }

  Future<void> saveCoupons(List<PromoCoupon> list) async {
    await _sessionBox.put('promo_coupons', list.map((e) => e.toMap()).toList());
    _notifyMutation();
  }

  List<TableReservation>? loadReservations() {
    final raw = _sessionBox.get('reservations');
    if (raw is List) {
      return raw
          .map((e) =>
              TableReservation.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    return null;
  }

  Future<void> saveReservations(List<TableReservation> list) async {
    await _sessionBox.put('reservations', list.map((e) => e.toMap()).toList());
    _notifyMutation();
  }

  RestaurantSettings loadSettings() {
    final raw = _sessionBox.get('restaurant_settings');
    if (raw is Map) {
      return RestaurantSettings.fromMap(Map<String, dynamic>.from(raw));
    }
    return const RestaurantSettings();
  }

  Future<void> saveSettings(RestaurantSettings settings) async {
    await _sessionBox.put('restaurant_settings', settings.toMap());
    _notifyMutation();
  }

  // Orders
  List<BillOrder> loadOrders() {
    final list = _ordersBox.values
        .map((e) => BillOrder.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> saveOrder(BillOrder order) async {
    await _ordersBox.put(order.id, order.toMap());
    _notifyMutation();
  }

  Future<void> replaceOrders(List<BillOrder> orders) async {
    await _ordersBox.clear();
    for (final o in orders) {
      await _ordersBox.put(o.id, o.toMap());
    }
  }

  Future<void> deleteOrder(String orderId) async {
    await _ordersBox.delete(orderId);
    _notifyMutation();
  }

  // KOTs
  List<KOTTicket> loadKOTs() {
    final list = _kotsBox.values
        .map((e) => KOTTicket.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> saveKOT(KOTTicket kot) async {
    await _kotsBox.put(kot.id, kot.toMap());
    _notifyMutation();
  }

  Future<void> replaceKOTs(List<KOTTicket> kots) async {
    await _kotsBox.clear();
    for (final k in kots) {
      await _kotsBox.put(k.id, k.toMap());
    }
  }

  Future<void> deleteKOT(String kotId) async {
    await _kotsBox.delete(kotId);
    _notifyMutation();
  }

  // Notifications
  List<AppNotification> loadNotifications() {
    final list = _notificationsBox.values
        .map((e) => AppNotification.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<void> saveNotification(AppNotification notif) async {
    await _notificationsBox.put(notif.id, notif.toMap());
    _notifyMutation();
  }

  Future<void> replaceNotifications(List<AppNotification> list) async {
    await _notificationsBox.clear();
    for (final n in list) {
      await _notificationsBox.put(n.id, n.toMap());
    }
  }

  Future<void> clearNotifications() async {
    await _notificationsBox.clear();
    _notifyMutation();
  }

  // Session
  String? loadLanHubUrl() => _sessionBox.get('lan_hub_url')?.toString();

  Future<void> saveLanHubUrl(String? url) async {
    final clean = url?.trim() ?? '';
    if (clean.isEmpty) {
      await _sessionBox.delete('lan_hub_url');
    } else {
      await _sessionBox.put('lan_hub_url', clean);
    }
  }

  String? loadLanAuthToken() => _sessionBox.get('lan_auth_token')?.toString();

  Future<void> saveLanAuthToken(String? token) async {
    final clean = token?.trim() ?? '';
    if (clean.isEmpty) {
      await _sessionBox.delete('lan_auth_token');
    } else {
      await _sessionBox.put('lan_auth_token', clean);
    }
  }

  int loadPendingCloudOutboxCount() =>
      (_sessionBox.get('pending_cloud_outbox') as num?)?.toInt() ?? 0;

  Future<void> savePendingCloudOutboxCount(int count) async {
    await _sessionBox.put('pending_cloud_outbox', count);
  }

  Future<void> saveCurrentUser(AppUser? user) async {
    if (user == null) {
      await _sessionBox.delete('current_user');
      await _sessionBox.delete('session_expires_at');
    } else {
      await _sessionBox.put('current_user', user.toPublicMap());
      await _sessionBox.put(
        'session_expires_at',
        DateTime.now().add(const Duration(hours: 8)).toIso8601String(),
      );
    }
  }

  AppUser? loadCurrentUser() {
    final raw = _sessionBox.get('current_user');
    if (raw == null) return null;
    final rawExp = _sessionBox.get('session_expires_at')?.toString();
    if (rawExp == null) {
      return null;
    }
    final exp = DateTime.tryParse(rawExp);
    if (exp == null || DateTime.now().isAfter(exp)) {
      return null;
    }
    return AppUser.fromMap(Map<String, dynamic>.from(raw as Map));
  }
}
