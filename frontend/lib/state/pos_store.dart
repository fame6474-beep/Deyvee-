import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../services/ai_inventory_service.dart';
import '../services/firebase_service.dart';
import '../services/local_sync_service.dart';
import '../services/offline_sync_service.dart';

enum SyncTransportMode {
  cloudInternet,
  wifiLanFailover,
  offlineCached,
}

enum TableVisualStatus {
  blank,
  runningKot,
  running,
  printed,
  paid,
}

class POSStore extends ChangeNotifier {
  static bool isValidOptionalPhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return true;
    if (RegExp(r'[^\d+\s()-]').hasMatch(trimmed)) return false;
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    return digits.length >= 10 && digits.length <= 13;
  }

  static String sanitizeDeyveeSpelling(String input) {
    return input
        .replaceAll('DEVIYEE', 'DEYVEE')
        .replaceAll('Deviyee', 'Deyvee')
        .replaceAll('deviyee', 'deyvee');
  }

  static String _sanitizeGuestName(String raw) {
    var clean = sanitizeDeyveeSpelling(raw.trim());
    if (clean == 'Arun NairRamesh Nair') return 'Arun Nair';
    return clean;
  }

  CustomerProfile _sanitizeCustomer(CustomerProfile c) {
    final cleanName = _sanitizeGuestName(c.name);
    return cleanName == c.name ? c : c.copyWith(name: cleanName);
  }

  BillOrder _sanitizeOrder(BillOrder o) {
    final cleanCustomer = _sanitizeGuestName(o.customerName);
    final cleanLabel = sanitizeDeyveeSpelling(o.discountLabel);
    final cleanWaiter = sanitizeDeyveeSpelling(o.waiterName);
    final cleanCashier = sanitizeDeyveeSpelling(o.cashierName);
    if (cleanCustomer == o.customerName &&
        cleanLabel == o.discountLabel &&
        cleanWaiter == o.waiterName &&
        cleanCashier == o.cashierName) {
      return o;
    }
    return o.copyWith(
      customerName: cleanCustomer,
      discountLabel: cleanLabel,
      waiterName: cleanWaiter,
      cashierName: cleanCashier,
    );
  }

  RestaurantSettings _hydrateDefaultSettings(RestaurantSettings s) {
    const fallback = RestaurantSettings();
    return s.copyWith(
      restaurantName: s.restaurantName.trim().isEmpty
          ? fallback.restaurantName
          : sanitizeDeyveeSpelling(s.restaurantName),
      address: s.address.trim().isEmpty ? fallback.address : s.address,
      phone: s.phone.trim().isEmpty ? fallback.phone : s.phone,
      gstin: s.gstin.trim().isEmpty ? fallback.gstin : s.gstin,
      upiPayeeName: s.upiPayeeName.trim().isEmpty
          ? fallback.upiPayeeName
          : sanitizeDeyveeSpelling(s.upiPayeeName),
    );
  }

  static const List<String> bundledDishAssetPaths = [
    'assets/images/25.jpg',
    'assets/images/26.jpg',
    'assets/images/28.jpg',
    'assets/images/29.jpg',
    'assets/images/30.jpg',
    'assets/images/31.jpg',
    'assets/images/32.jpg',
    'assets/images/33.jpg',
    'assets/images/34.jpg',
    'assets/images/35.jpg',
    'assets/images/36.jpg',
    'assets/images/37.jpg',
    'assets/images/38.jpg',
    'assets/images/39.jpg',
    'assets/images/40.jpg',
    'assets/images/41.jpg',
    'assets/images/42.jpg',
    'assets/images/43.jpg',
    'assets/images/44.jpg',
    'assets/images/45.jpg',
    'assets/images/46.jpg',
    'assets/images/47.jpg',
    'assets/images/48.jpg',
    'assets/images/49.jpg',
    'assets/images/50.jpg',
    'assets/images/board_meals.jpg',
    'assets/images/board_meals_payasam.jpg',
    'assets/images/board_kanji.jpg',
    'assets/images/board_kanji_combo.jpg',
    'assets/images/board_puttu_combo.jpg',
    'assets/images/board_vada.jpg',
    'assets/images/board_idli.jpg',
    'assets/images/board_dosa.jpg',
    'assets/images/board_idiyappam.jpg',
    'assets/images/board_chapathi.jpg',
    'assets/images/board_kadala_curry.jpg',
    'assets/images/board_potato_curry.jpg',
    'assets/images/board_egg_curry.jpg',
    'assets/images/board_egg_roast.jpg',
    'assets/images/board_chicken_roast.jpg',
    'assets/images/board_chicken_thoran.jpg',
    'assets/images/board_chicken_fry.jpg',
    'assets/images/board_fish_curry.jpg',
    'assets/images/board_neymeen_curry.jpg',
    'assets/images/board_aaran_fish.jpg',
    'assets/images/board_aaran_fry.jpg',
    'assets/images/board_evg_fish_fry.jpg',
    'assets/images/board_evg_porotta_chk.jpg',
    'assets/images/board_parava_fish.jpg',
    'assets/images/board_ayala.jpg',
    'assets/images/board_kanavathoran.jpg',
    'assets/images/board_netholi.jpg',
    'assets/images/board_fish_market.jpg',
    'assets/images/board_tea.jpg',
    'assets/images/board_coffee.jpg',
    'assets/images/board_kattan_chaya.jpg',
    'assets/images/board_kattan_kaapi.jpg',
  ];

  static const Map<String, String> _defaultImageByProductId = {
    'board_meals': 'assets/images/board_meals.jpg',
    'board_meals_payasam': 'assets/images/board_meals_payasam.jpg',
    'board_kanji': 'assets/images/board_kanji.jpg',
    'board_kanji_combo': 'assets/images/board_kanji_combo.jpg',
    'board_puttu_combo': 'assets/images/board_puttu_combo.jpg',
    'board_vada': 'assets/images/board_vada.jpg',
    'board_idli': 'assets/images/board_idli.jpg',
    'board_dosa': 'assets/images/board_dosa.jpg',
    'board_appam': 'assets/images/41.jpg',
    'board_idiyappam': 'assets/images/board_idiyappam.jpg',
    'board_porotta': 'assets/images/39.jpg',
    'board_chapathi': 'assets/images/board_chapathi.jpg',
    'board_kadala_curry': 'assets/images/board_kadala_curry.jpg',
    'board_potato_curry': 'assets/images/board_potato_curry.jpg',
    'board_egg_curry': 'assets/images/board_egg_curry.jpg',
    'board_egg_roast': 'assets/images/board_egg_roast.jpg',
    'board_chicken_curry': 'assets/images/33.jpg',
    'board_chicken_roast': 'assets/images/board_chicken_roast.jpg',
    'board_beef_curry': 'assets/images/32.jpg',
    'board_fish_curry': 'assets/images/board_fish_curry.jpg',
    'board_aaran_fish': 'assets/images/board_aaran_fish.jpg',
    'board_aaran_fry': 'assets/images/board_aaran_fry.jpg',
    'board_evg_fish_fry': 'assets/images/board_evg_fish_fry.jpg',
    'board_evg_porotta_chk': 'assets/images/board_evg_porotta_chk.jpg',
    'board_neymeen_curry': 'assets/images/board_neymeen_curry.jpg',
    'board_chicken_fry': 'assets/images/board_chicken_fry.jpg',
    'board_parava_fish': 'assets/images/board_parava_fish.jpg',
    'board_ayala': 'assets/images/board_ayala.jpg',
    'board_kanavathoran': 'assets/images/board_kanavathoran.jpg',
    'board_netholi': 'assets/images/board_netholi.jpg',
    'board_chicken_thoran': 'assets/images/board_chicken_thoran.jpg',
    'board_beef_fry': 'assets/images/31.jpg',
    'board_fish_fry': 'assets/images/30.jpg',
    'board_fish_market': 'assets/images/board_fish_market.jpg',
    'board_chicken_biryani': 'assets/images/35.jpg',
    'board_tea': 'assets/images/board_tea.jpg',
    'board_coffee': 'assets/images/board_coffee.jpg',
    'board_kattan_chaya': 'assets/images/board_kattan_chaya.jpg',
    'board_kattan_kaapi': 'assets/images/board_kattan_kaapi.jpg',
  };

  /// Previously seeded mismatched placeholder asset URLs for board dishes that
  /// should automatically upgrade to the dish's dedicated bundled photo.
  static const Map<String, String> _legacyMismatchedAssetById = {
    'board_meals': 'assets/images/38.jpg',
    'board_meals_payasam': 'assets/images/50.jpg',
    'board_kanji': 'assets/images/38.jpg',
    'board_kanji_combo': 'assets/images/38.jpg',
    'board_puttu_combo': 'assets/images/41.jpg',
    'board_vada': 'assets/images/40.jpg',
    'board_idli': 'assets/images/41.jpg',
    'board_dosa': 'assets/images/41.jpg',
    'board_idiyappam': 'assets/images/41.jpg',
    'board_chapathi': 'assets/images/42.jpg',
    'board_kadala_curry': 'assets/images/45.jpg',
    'board_potato_curry': 'assets/images/45.jpg',
    'board_egg_curry': 'assets/images/33.jpg',
    'board_egg_roast': 'assets/images/33.jpg',
    'board_chicken_roast': 'assets/images/33.jpg',
    'board_fish_curry': 'assets/images/29.jpg',
    'board_aaran_fish': 'assets/images/29.jpg',
    'board_aaran_fry': 'assets/images/30.jpg',
    'board_evg_fish_fry': 'assets/images/30.jpg',
    'board_evg_porotta_chk': 'assets/images/39.jpg',
    'board_neymeen_curry': 'assets/images/29.jpg',
    'board_chicken_fry': 'assets/images/46.jpg',
    'board_parava_fish': 'assets/images/29.jpg',
    'board_ayala': 'assets/images/30.jpg',
    'board_kanavathoran': 'assets/images/29.jpg',
    'board_netholi': 'assets/images/30.jpg',
    'board_chicken_thoran': 'assets/images/33.jpg',
    'board_fish_market': 'assets/images/29.jpg',
    'board_tea': 'assets/images/48.jpg',
    'board_coffee': 'assets/images/48.jpg',
    'board_kattan_chaya': 'assets/images/48.jpg',
    'board_kattan_kaapi': 'assets/images/48.jpg',
  };

  final Set<String> _healedRemoteImageIds = {};

  static const Set<String> _defaultFavoriteProductIds = {
    'board_meals',
    'board_meals_payasam',
    '35',
    'board_chicken_biryani',
    '31',
    '29',
    'board_porotta',
    'board_chicken_curry',
    'board_fish_fry',
    'board_tea',
    'board_coffee',
  };

  ({List<Product> products, List<Product> healed}) _healDefaultDishImages(
    List<Product> current,
  ) {
    final defaults = _defaultProducts();
    final Map<String, int> defaultIndexById = {
      for (int i = 0; i < defaults.length; i++) defaults[i].id: i,
    };
    final List<Product> healed = [];
    final List<Product> next = current.map((p) {
      Product updated = p;
      bool changed = false;
      final target = _defaultImageByProductId[p.id];
      if (target != null) {
        final currentUrl = p.imageUrl?.trim() ?? '';
        final isMissing = currentUrl.isEmpty;
        final isLegacyMismatch = _legacyMismatchedAssetById[p.id] == currentUrl;
        if ((isMissing || isLegacyMismatch) && currentUrl != target) {
          updated = updated.copyWith(imageUrl: target);
          changed = true;
        }
      }
      if (updated.shortCode.trim().isEmpty) {
        final defIdx = defaultIndexById[p.id];
        if (defIdx != null) {
          updated = updated.copyWith(
            shortCode: '${101 + defIdx}',
            isFavorite: updated.isFavorite ||
                _defaultFavoriteProductIds.contains(p.id),
          );
          changed = true;
        }
      }
      if (changed) {
        healed.add(updated);
      }
      return updated;
    }).toList();
    return (products: next, healed: healed);
  }

  List<Product>? _mergeMissingBoardDishes(List<Product> current) {
    final existingNames =
        current.map((p) => p.name.trim().toLowerCase()).toSet();
    final existingIds = current.map((p) => p.id).toSet();
    final missing = _defaultProducts()
        .where((d) =>
            !existingIds.contains(d.id) &&
            !existingNames.contains(d.name.trim().toLowerCase()))
        .toList();
    if (missing.isEmpty) return null;
    return [...current, ...missing];
  }

  final FirebaseService firebase = FirebaseService();
  final OfflineSyncService offlineSync = OfflineSyncService();
  final LocalStateSyncService localSync = LocalStateSyncService();
  final _uuid = const Uuid();

  Timer? _localPollTimer;
  Timer? _cloudRecoveryTimer;
  bool _pushScheduled = false;
  bool _isPushingLocal = false;
  bool _pendingRepush = false;
  bool _isPollingLocal = false;
  bool _isFlushingOutbox = false;
  bool _isSendingKot = false;
  final Map<String, Map<String, int>> _restoredQtyByOrderId = {};
  final Set<String> _deletedOrderIds = {};
  final Set<String> _deletedKotIds = {};
  bool _cloudTemporarilyDegraded = false;
  bool _simulatedInternetDown = false;
  int pendingCloudOutboxCount = 0;
  DateTime? lastCloudSyncAt;
  int _localRevision = 0;
  int _firebaseRevision = 0;
  late final String _deviceSyncId =
      'dev-${DateTime.now().microsecondsSinceEpoch}';

  bool isInitialized = false;
  bool isSyncing = false;
  String? lastSyncError;
  int navIndex = 0;

  // Auth / RBAC — 4 visible staff sections + 1 hidden Super Admin
  AppUser? currentUser;

  bool get isLoginLocked => false;

  int get loginLockRemainingSeconds => 0;

  bool get isAuthenticated => currentUser != null;
  bool get _canOrder => currentUser?.role.canTakeOrders ?? false;
  bool get _canSettle => currentUser?.role.canSettleBills ?? false;
  bool get _canApplyOffers => currentUser?.role.canApplyOffers ?? false;
  bool get _canAdvanceKot => currentUser?.role.canAdvanceKOT ?? false;
  bool get _canManageCrm =>
      currentUser?.role.canManageReservationsAndCRM ?? false;
  bool get _canManageInv => currentUser?.role.canManageInventory ?? false;

  void _recordFailedLogin() {}

  void _resetLoginFailures() {}

  static const List<AppUser> _defaultStaffAccounts = [
    AppUser(
      id: 'u3',
      username: 'waiter1',
      name: 'Waiter 1',
      email: 'waiter1@deyveehotel.in',
      role: UserRole.waiter,
      pinSalt: 'dhr_salt_waiter1_2026',
      pinHash:
          'd5aab4df3394ed09eebf4765455844e8f3e3f33b8bd7403657d38ccac8c7a915',
    ),
    AppUser(
      id: 'u6',
      username: 'waiter2',
      name: 'Waiter 2',
      email: 'waiter2@deyveehotel.in',
      role: UserRole.waiter,
      pinSalt: 'dhr_salt_waiter2_2026',
      pinHash:
          '0ab64827e59ed3b8cf0dfc40fa14a4bb5c7cc900f5800016e737c231fae12b7f',
    ),
    AppUser(
      id: 'u5',
      username: 'kitchen1',
      name: 'Kitchen Chef',
      email: 'kitchen1@deyveehotel.in',
      role: UserRole.kitchen,
      pinSalt: 'dhr_salt_kitchen1_2026',
      pinHash:
          '08e18e054bdbb458cd6fd43bfdb0df7838095ea116ca8bfe9e45d30e3d18530d',
    ),
    AppUser(
      id: 'u4',
      username: 'billing1',
      name: 'Billing Counter',
      email: 'billing1@deyveehotel.in',
      role: UserRole.billing,
      pinSalt: 'dhr_salt_billing1_2026',
      pinHash:
          'a40e8f0b5f219274f17b5d3743e94daf1667d795d031053cde7d2abc818e20bb',
    ),
    AppUser(
      id: 'u1',
      username: 'admin',
      name: 'Owner / Admin',
      email: 'admin@deyveehotel.in',
      role: UserRole.admin,
      pinSalt: 'dhr_salt_admin1_2026',
      pinHash:
          'b9498cc0a166534b6def57c5e8c807465b212e22525f3978ca86363f102c5fcb',
    ),
  ];

  static const Set<String> _legacyDefaultSalts = {
    'dhr_salt_waiter_u3_2026',
    'dhr_salt_kitchen_u5_2026',
    'dhr_salt_billing_u4_2026',
    'dhr_salt_admin_u1_2026',
  };

  List<AppUser> staffAccounts = List<AppUser>.from(_defaultStaffAccounts);

  static List<AppUser> _migrateStaffAccounts(
    List<AppUser> saved, {
    bool forceResetDefaults = false,
  }) {
    final defaultsById = {for (final d in _defaultStaffAccounts) d.id: d};
    var migratedAnyLegacyDefault = false;
    final usedUsernames = <String>{};
    final result = <AppUser>[];

    for (final u in saved) {
      if (u.role.isHidden) continue;
      final isBrokenOrLegacyDefault = forceResetDefaults ||
          _legacyDefaultSalts.contains(u.pinSalt) ||
          u.pinSalt.isEmpty ||
          u.pinHash.isEmpty ||
          u.username.isEmpty;
      if (isBrokenOrLegacyDefault && defaultsById.containsKey(u.id)) {
        migratedAnyLegacyDefault = true;
        final replacement = defaultsById[u.id]!;
        final upgraded = AppUser(
          id: replacement.id,
          username: replacement.username,
          name: replacement.name,
          email: replacement.email,
          role: replacement.role,
          pinSalt: replacement.pinSalt,
          pinHash: replacement.pinHash,
          allowedAreas: u.allowedAreas.isNotEmpty
              ? u.allowedAreas
              : replacement.allowedAreas,
        );
        usedUsernames.add(upgraded.username);
        result.add(upgraded);
        continue;
      }
      var uname = AppUser.deriveUsername(
        username: u.username,
        email: u.email,
        name: u.name,
        id: u.id,
      );
      if (uname == 'waiter' && defaultsById['u3'] != null && u.id == 'u3') {
        uname = 'waiter1';
      } else if (uname == 'kitchen' && u.id == 'u5') {
        uname = 'kitchen1';
      } else if (uname == 'billing' && u.id == 'u4') {
        uname = 'billing1';
      }
      if (usedUsernames.contains(uname)) {
        uname = '${uname}_${u.id.toLowerCase()}';
      }
      usedUsernames.add(uname);
      result.add(
        uname == u.username
            ? u
            : AppUser(
                id: u.id,
                username: uname,
                name: u.name,
                email: u.email,
                role: u.role,
                pinSalt: u.pinSalt,
                pinHash: u.pinHash,
                allowedAreas: u.allowedAreas,
              ),
      );
    }

    if (migratedAnyLegacyDefault && !usedUsernames.contains('waiter2')) {
      final w2 = defaultsById['u6']!;
      final idx = result.indexWhere((u) => u.id == 'u3');
      if (idx >= 0) {
        result.insert(idx + 1, w2);
      } else {
        result.add(w2);
      }
    }
    return result.isEmpty ? List<AppUser>.from(_defaultStaffAccounts) : result;
  }

  // Hidden system-level account — never listed in any visible UI
  static const AppUser _stealthAccount = AppUser(
    id: 'u0',
    username: 'root',
    name: 'Management',
    email: 'root@deyveehotel.in',
    role: UserRole.superAdmin,
    pinSalt: 'dhr_salt_root_u0_2026',
    pinHash: '3db418d4f58adc0329f8f421edd6c4d664d6a74f9c81aff204ed56a4332a745c',
  );

  // Restaurant Settings (editable by Admin)
  RestaurantSettings settings = const RestaurantSettings();

  // Daily expenses ledger (editable by Admin)
  List<DailyExpenseItem> _expenses = [
    DailyExpenseItem(
      id: 'exp1',
      title: 'Fresh Fish & Meat Market Purchase',
      voucherNo: 'V No 101',
      amount: 3450.00,
    ),
    DailyExpenseItem(
      id: 'exp2',
      title: 'Vegetables & Kitchen Provisions',
      voucherNo: 'V No 102',
      amount: 1820.00,
    ),
    DailyExpenseItem(
      id: 'exp3',
      title: 'Commercial LPG Cylinder Refill',
      voucherNo: 'V No 103',
      amount: 1950.00,
    ),
    DailyExpenseItem(
      id: 'exp4',
      title: 'Takeaway Containers & Banana Leaves',
      voucherNo: 'V No 104',
      amount: 640.00,
    ),
    DailyExpenseItem(
      id: 'exp5',
      title: 'Dairy, Milk & Curd Supply',
      voucherNo: 'V No 105',
      amount: 780.00,
    ),
  ];

  // Catalog, Raw Inventory, Vendors, Purchase Orders, CRM, Coupons, Reservations
  List<Product> _products = [];
  List<RawIngredient> _rawIngredients = [];
  List<Vendor> _vendors = [];
  List<PurchaseOrder> _purchaseOrders = [];
  List<CustomerProfile> _customers = [];
  List<PromoCoupon> _coupons = [
    const PromoCoupon(
        code: 'DEYVEE10', type: 'percent', value: 10, minOrderAmount: 300),
    const PromoCoupon(
        code: 'WELCOME50', type: 'flat', value: 50, minOrderAmount: 250),
  ];
  List<TableReservation> _reservations = [];

  List<String> restaurantCategories = [
    'All',
    'Meals & Breakfast',
    'Kerala Specials',
    'Biryani & Rice',
    'Tandoor & Starters',
    'Curries',
    'Breads & Porotta',
    'Desserts & Shakes',
    'Beverages',
  ];

  String _selectedCategory = 'All';
  String _searchQuery = '';
  String dietaryFilter = 'All'; // 'All' | 'Veg' | 'Non-Veg'

  // Numbered Dining Tables & Takeaway Counters
  List<String> restaurantTables = [
    'Table 1',
    'Table 2',
    'Table 3',
    'Table 4',
    'Table 5',
    'Table 6',
    'Table 7',
    'Table 8',
    'Table 9',
    'Table 10',
    'AC Table 1',
    'AC Table 2',
    'AC Table 3',
    'AC Table 4',
    'Takeaway 1',
    'Takeaway 2',
  ];

  String activeTable = 'Table 1';
  Map<String, String> tableAreas = {
    'Table 1': 'Main Hall',
    'Table 2': 'Main Hall',
    'Table 3': 'Main Hall',
    'Table 4': 'Main Hall',
    'Table 5': 'Main Hall',
    'Table 6': 'Main Hall',
    'Table 7': 'Main Hall',
    'Table 8': 'Main Hall',
    'Table 9': 'Main Hall',
    'Table 10': 'Main Hall',
    'AC Table 1': 'AC Hall',
    'AC Table 2': 'AC Hall',
    'AC Table 3': 'AC Hall',
    'AC Table 4': 'AC Hall',
    'Takeaway 1': 'Takeaway',
    'Takeaway 2': 'Takeaway',
  };
  List<String> deliveryRiders = [
    'Ravi (Rider 1)',
    'Suresh (Rider 2)',
    'In-House Express',
  ];
  final Set<String> _dismissedPaidTableKeys = {};
  int _cancelledKotsCount = 0;

  // Cart, Order Type, Discount, Customer & Loyalty State
  final List<CartItem> _cart = [];
  String activeOrderType = 'Dine In'; // 'Dine In' | 'Delivery' | 'Pick Up' | 'Advance Order'
  int activePaxCount = 2;
  String assignedWaiterId = '';
  String assignedWaiterName = '';
  String deliveryAddress = '';
  String deliveryRider = '';
  int prepMinutes = 20;
  DateTime? scheduledFor;
  double advancePaidAmount = 0.0;
  bool includeServiceCharge = false;
  String discountType = 'none'; // 'none' | 'percent' | 'flat' | 'coupon'
  double discountInput = 0.0;
  String discountReason = '';
  String discountScope = 'All'; // 'All' or exact category name
  bool isBogoActive = false;
  String? appliedCouponCode;
  String customerPhone = '';
  String customerName = '';
  int loyaltyPointsToRedeem = 0;
  String? lastLockNotice;

  // KOTs, Orders, Held Orders, Notifications
  List<KOTTicket> _kots = [];
  List<BillOrder> _orders = [];
  List<HeldOrder> _heldOrders = [];
  List<AppNotification> _notifications = [];

  StreamSubscription<List<Product>>? _prodSub;
  StreamSubscription<List<KOTTicket>>? _kotSub;
  StreamSubscription<
      ({int revision, String senderId, Map<String, dynamic> state})?>?
      _sharedStateSub;
  StreamSubscription<List<Map<String, dynamic>>>? _qrOrdersSub;
  final Set<String> _ingestedQrOrderIds = {};

  List<Product> get allProducts => _products;
  List<CartItem> get cart => _cart;
  List<KOTTicket> get kots => _kots;
  List<BillOrder> get orders => _orders;
  List<HeldOrder> get heldOrders => _heldOrders;
  List<BillOrder> get openOrders => _orders.where((o) => o.isOpen).toList();
  List<BillOrder> get dueOrders => _orders.where((o) => o.isDue).toList();
  List<BillOrder> get settledOrders =>
      _orders.where((o) => !o.isOpen).toList();
  List<AppNotification> get notifications => visibleNotifications;
  List<AppNotification> get visibleNotifications => _notifications
      .where((n) => n.isVisibleTo(currentUser))
      .toList();
  List<AppNotification> get activeWaiterFoodAlerts => visibleNotifications
      .where((n) =>
          !n.isRead &&
          (n.type == 'kot_ready' || n.type == 'kot_preparing'))
      .toList();
  List<DailyExpenseItem> get expenses => _expenses;
  List<RawIngredient> get rawIngredients => _rawIngredients;
  List<Vendor> get vendors => _vendors;
  List<PurchaseOrder> get purchaseOrders => _purchaseOrders;
  List<CustomerProfile> get customers => _customers;
  List<PromoCoupon> get coupons => _coupons;
  List<TableReservation> get reservations => _reservations;

  int get unreadNotifications =>
      visibleNotifications.where((n) => !n.isRead).length;
  bool get isOnline => !_simulatedInternetDown && offlineSync.isOnline;

  SyncTransportMode get transportMode {
    if (isOnline && firebase.isConnected && !_cloudTemporarilyDegraded) {
      return SyncTransportMode.cloudInternet;
    }
    if (localSync.isSupported) {
      return SyncTransportMode.wifiLanFailover;
    }
    return SyncTransportMode.offlineCached;
  }

  String get syncModeLabel {
    switch (transportMode) {
      case SyncTransportMode.cloudInternet:
        if (pendingCloudOutboxCount > 0) {
          return 'Internet Sync ($pendingCloudOutboxCount pending)';
        }
        return 'Cloud Internet Sync';
      case SyncTransportMode.wifiLanFailover:
        return pendingCloudOutboxCount > 0
            ? 'Wi-Fi LAN Failover ($pendingCloudOutboxCount queued)'
            : 'Wi-Fi LAN Failover';
      case SyncTransportMode.offlineCached:
        return pendingCloudOutboxCount > 0
            ? 'Offline Cache ($pendingCloudOutboxCount queued)'
            : 'Offline Cache';
    }
  }

  @visibleForTesting
  void setSimulatedInternetDownForTesting(bool down) {
    _simulatedInternetDown = down;
    if (down) {
      _cloudTemporarilyDegraded = true;
      _ensureFailoverTimers();
    } else {
      _cloudTemporarilyDegraded = false;
    }
    notifyListeners();
  }

  String? _sanitizeImageUrl(String? raw) {
    final clean = raw?.trim();
    if (clean == null || clean.isEmpty || clean.startsWith('data:image')) {
      return null;
    }
    return clean;
  }

  bool get isAdmin =>
      currentUser?.role == UserRole.admin ||
      currentUser?.role == UserRole.superAdmin;
  bool get isSuperAdmin => currentUser?.role == UserRole.superAdmin;

  String get _actorDisplayName {
    final user = currentUser;
    if (user == null) return 'Staff';
    if (user.role == UserRole.superAdmin) return 'Management';
    return user.name;
  }

  BillOrder? openOrderForTable(String table) {
    for (final o in _orders) {
      if (o.tableNumber == table && o.isOpen) return o;
    }
    return null;
  }

  String areaForTable(String table) {
    final explicit = tableAreas[table]?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final lower = table.toLowerCase();
    if (lower.startsWith('ac')) return 'AC Hall';
    if (lower.contains('takeaway')) return 'Takeaway';
    if (lower.startsWith('g')) return 'Garden';
    return 'Main Hall';
  }

  List<String> get tableZones {
    final seen = <String>{};
    final zones = <String>[];
    for (final t in restaurantTables) {
      final a = areaForTable(t);
      if (seen.add(a)) zones.add(a);
    }
    return zones;
  }

  List<String> tablesInZone(String zone) {
    return restaurantTables.where((t) => areaForTable(t) == zone).toList();
  }

  bool canCurrentUserAccessTable(String table) {
    final user = currentUser;
    if (user == null) return false;
    if (user.role == UserRole.admin ||
        user.role == UserRole.superAdmin ||
        user.role == UserRole.billing ||
        user.role == UserRole.kitchen) {
      return true;
    }
    return user.canAccessArea(areaForTable(table));
  }

  String waiterOwnerIdForTable(String table) {
    final open = openOrderForTable(table);
    return open?.waiterId.trim() ?? '';
  }

  String? waiterOwnerNameForTable(String table) {
    final open = openOrderForTable(table);
    if (open == null) return null;
    final n = open.waiterName.trim();
    if (n.isEmpty || n == 'Waiter' || n == 'QR Self-Order') return null;
    return n;
  }

  /// Until a customer's bill on [table] is settled/paid, only the waiter who
  /// opened that customer's order (or Admin / Billing Counter) may add/serve it.
  bool isTableLockedByAnotherWaiter(String table) {
    final user = currentUser;
    if (user == null || user.role != UserRole.waiter) return false;
    final open = openOrderForTable(table);
    if (open == null || !open.isOpen) return false;
    if (open.waiterId.trim().isNotEmpty) {
      return open.waiterId.trim() != user.id;
    }
    final wName = open.waiterName.trim();
    if (wName.isNotEmpty &&
        wName != 'Waiter' &&
        wName != 'Staff' &&
        wName != 'QR Self-Order') {
      return wName.toLowerCase() != user.name.trim().toLowerCase();
    }
    return false;
  }

  TableVisualStatus tableStatus(String table) {
    final open = openOrderForTable(table);
    if (open != null) {
      if (open.isBillPrinted) return TableVisualStatus.printed;
      final hasActiveKot = _kots.any(
        (k) =>
            k.orderId == open.id &&
            (k.status == KOTStatus.pending || k.status == KOTStatus.preparing),
      );
      if (hasActiveKot) return TableVisualStatus.runningKot;
      return TableVisualStatus.running;
    }
    final now = DateTime.now();
    for (final o in _orders) {
      if (o.tableNumber == table && o.isPaid) {
        final dt = o.settledAt ?? o.createdAt;
        final isToday =
            dt.year == now.year && dt.month == now.month && dt.day == now.day;
        if (isToday &&
            now.difference(dt).inMinutes <= 15 &&
            !_dismissedPaidTableKeys.contains('$table:${o.id}')) {
          return TableVisualStatus.paid;
        }
        break;
      }
    }
    return TableVisualStatus.blank;
  }

  void dismissPaidTableState(String table) {
    for (final o in _orders) {
      if (o.tableNumber == table && o.isPaid) {
        _dismissedPaidTableKeys.add('$table:${o.id}');
        break;
      }
    }
    notifyListeners();
  }

  List<Product> customerPastFavorites(String phone) {
    final clean = phone.trim();
    if (clean.isEmpty) return const [];
    final counts = <String, int>{};
    for (final o in _orders) {
      if (o.customerPhone.trim() == clean) {
        for (final item in o.items) {
          final pid = (item['productId'] ?? '').toString();
          final qty = (item['quantity'] as num?)?.toInt() ?? 1;
          if (pid.isNotEmpty) {
            counts[pid] = (counts[pid] ?? 0) + qty;
          }
        }
      }
    }
    final rankedIds = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final result = <Product>[];
    for (final entry in rankedIds) {
      final p = _products.where((pr) => pr.id == entry.key).firstOrNull;
      if (p != null) {
        result.add(p);
        if (result.length >= 6) break;
      }
    }
    return result;
  }

  CustomerProfile? findCustomerByPhone(String phone) {
    final clean = phone.trim();
    if (clean.isEmpty) return null;
    for (final c in _customers) {
      if (c.phone == clean) return c;
    }
    return null;
  }

  List<String> get currentCategories => restaurantCategories;
  String get selectedCategory => _selectedCategory;

  // Products filtered by Category, Favorites, Search/ShortCode, & Dietary preference
  List<Product> get products {
    var list = List<Product>.from(_products);

    if (_selectedCategory == 'Favorites') {
      list = list.where((p) => p.isFavorite).toList();
    } else if (_selectedCategory != 'All') {
      list = list.where((p) => p.category == _selectedCategory).toList();
    }

    if (dietaryFilter == 'Veg') {
      list = list.where((p) => p.isVeg).toList();
    } else if (dietaryFilter == 'Non-Veg') {
      list = list.where((p) => !p.isVeg).toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list
          .where((p) =>
              p.name.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q) ||
              p.shortCode.toLowerCase().contains(q))
          .toList();
    }
    return list;
  }

  List<ReorderSuggestion> get aiReorderSuggestions =>
      AIInventoryService.generateReorderSuggestions(_products, _orders);

  double get cartSubtotal =>
      _cart.fold(0.0, (sum, item) => sum + (item.unitPrice * item.quantity));

  double get cartEligibleDiscountSubtotal {
    if (discountScope == 'All' || discountScope.trim().isEmpty) {
      return cartSubtotal;
    }
    return _cart
        .where((i) => i.product.category == discountScope)
        .fold(0.0, (sum, i) => sum + (i.unitPrice * i.quantity));
  }

  double get cartBogoDiscountAmount {
    if (!isBogoActive) return 0.0;
    double bogo = 0.0;
    for (final item in _cart) {
      if (discountScope != 'All' &&
          discountScope.trim().isNotEmpty &&
          item.product.category != discountScope) {
        continue;
      }
      final freeUnits = item.quantity ~/ 2;
      if (freeUnits > 0) {
        bogo += freeUnits * item.unitPrice;
      }
    }
    return bogo;
  }

  double get cartDiscountAmount {
    if (cartSubtotal <= 0) return 0.0;
    final eligible = cartEligibleDiscountSubtotal;
    double d = cartBogoDiscountAmount;
    if (discountType == 'percent' && eligible > 0) {
      d += eligible * (discountInput.clamp(0.0, 100.0) / 100.0);
    } else if (discountType == 'flat' && eligible > 0) {
      d += discountInput.clamp(0.0, eligible);
    } else if (discountType == 'coupon' &&
        appliedCouponCode != null &&
        eligible > 0) {
      final matches = _coupons.where(
          (c) => c.code.toUpperCase() == appliedCouponCode!.toUpperCase());
      if (matches.isNotEmpty) {
        final coupon = matches.first;
        if (coupon.isActive && cartSubtotal >= coupon.minOrderAmount) {
          d += coupon.type == 'percent'
              ? eligible * (coupon.value.clamp(0.0, 100.0) / 100.0)
              : coupon.value.clamp(0.0, eligible);
        }
      }
    }
    // Each loyalty point redeems Rs. 1
    d += loyaltyPointsToRedeem;
    return d.clamp(0.0, cartSubtotal);
  }

  String get cartDiscountLabel {
    if (cartDiscountAmount <= 0) return '';
    final parts = <String>[];
    if (isBogoActive && cartBogoDiscountAmount > 0) {
      parts.add('BOGO');
    }
    if (discountType == 'coupon' && appliedCouponCode != null) {
      parts.add('Coupon $appliedCouponCode');
    } else if (discountType == 'percent') {
      parts.add('${discountInput.toStringAsFixed(0)}% Off');
    } else if (discountType == 'flat') {
      parts.add('Flat Off');
    }
    if (discountScope != 'All' && discountScope.trim().isNotEmpty) {
      parts.add('($discountScope)');
    }
    if (loyaltyPointsToRedeem > 0) {
      parts.add('$loyaltyPointsToRedeem Pts');
    }
    return parts.isEmpty ? 'Discount' : parts.join(' + ');
  }

  double get cartNetTaxable =>
      (cartSubtotal - cartDiscountAmount).clamp(0.0, double.infinity);

  double get cartCGST => cartNetTaxable * 0.025;
  double get cartSGST => cartNetTaxable * 0.025;
  double get cartServiceCharge =>
      includeServiceCharge ? cartNetTaxable * 0.05 : 0.0;
  double get cartGrandTotal =>
      cartNetTaxable + cartCGST + cartSGST + cartServiceCharge;

  String buildUpiPaymentUri(double amount) {
    final pa = Uri.encodeComponent(settings.upiId);
    final pn = Uri.encodeComponent(settings.upiPayeeName);
    final am = amount.toStringAsFixed(2);
    return 'upi://pay?pa=$pa&pn=$pn&am=$am&cu=INR';
  }

  double get todayRevenue {
    final now = DateTime.now();
    bool isToday(DateTime dt) =>
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    return settledOrders
        .where((o) =>
            o.isPaid &&
            !o.isComplimentary &&
            isToday(o.settledAt ?? o.createdAt))
        .fold(0.0, (sum, o) => sum + o.total);
  }

  int get todaySettledCount {
    final now = DateTime.now();
    return settledOrders.where((o) {
      if (!o.isPaid || o.isComplimentary) return false;
      final dt = o.settledAt ?? o.createdAt;
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }).length;
  }

  // Daily Ledger metrics for Deyvee Hotel Restaurant (strictly filtered for Today)
  DailySettlementSheet get dailySettlement {
    final now = DateTime.now();
    bool isToday(DateTime dt) =>
        dt.year == now.year && dt.month == now.month && dt.day == now.day;

    final paid = settledOrders
        .where((o) =>
            o.isPaid &&
            !o.isComplimentary &&
            isToday(o.settledAt ?? o.createdAt))
        .toList();
    final compToday = settledOrders
        .where((o) => o.isComplimentary && isToday(o.settledAt ?? o.createdAt))
        .fold<double>(0.0, (s, o) => s + o.subtotal);
    final todayExpenses =
        _expenses.where((e) => isToday(e.createdAt)).toList();

    if (paid.isEmpty && compToday <= 0) {
      return DailySettlementSheet(
        date: now,
        openingBalance: 15000.00,
        dineInFoodSales: 0.0,
        takeawaySales: 0.0,
        beveragesDessertsSales: 0.0,
        discountsTotal: 0.0,
        taxAndServiceCollected: 0.0,
        cardReceived: 0.0,
        gpayReceived: 0.0,
        complimentaryNC: 0.00,
        expenses: todayExpenses,
      );
    }

    double dineInFood = 0.0;
    double takeaway = 0.0;
    double beveragesDesserts = 0.0;
    double discounts = 0.0;
    double taxAndService = 0.0;
    double card = 0.0;
    double upi = 0.0;

    for (final o in paid) {
      final isTakeaway = o.tableNumber.toLowerCase().contains('takeaway') ||
          o.orderType == 'Pick Up' ||
          o.orderType == 'Delivery';
      discounts += o.discountAmount;
      taxAndService += o.cgst + o.sgst + o.serviceCharge;

      double orderItemsSum = 0.0;
      for (final item in o.items) {
        final double itemTotal =
            ((item['price'] as num?)?.toDouble() ?? 0.0) *
                ((item['quantity'] as num?)?.toInt() ?? 1);
        orderItemsSum += itemTotal;
        final String name = (item['name'] ?? '').toString().toLowerCase();
        final String category = (item['category'] ?? '').toString().toLowerCase();

        if (category.contains('beverage') ||
            category.contains('dessert') ||
            name.contains('shake') ||
            name.contains('payasam') ||
            name.contains('jamun') ||
            name.contains('cola') ||
            name.contains('soft drink') ||
            name.contains('water')) {
          beveragesDesserts += itemTotal;
        } else if (isTakeaway) {
          takeaway += itemTotal;
        } else {
          dineInFood += itemTotal;
        }
      }

      // Guard if an order's subtotal differs from summed item list
      final diff = o.subtotal - orderItemsSum;
      if (diff.abs() > 0.01) {
        if (isTakeaway) {
          takeaway += diff;
        } else {
          dineInFood += diff;
        }
      }

      if (o.paymentBreakdown.isNotEmpty) {
        o.paymentBreakdown.forEach((mode, amt) {
          if (mode.contains('Card')) card += amt;
          if (mode.contains('UPI')) upi += amt;
        });
      } else if (o.paymentMethod.contains('Card')) {
        card += o.total;
      } else if (o.paymentMethod.contains('UPI')) {
        upi += o.total;
      }
    }

    return DailySettlementSheet(
      date: now,
      openingBalance: 15000.00,
      dineInFoodSales: dineInFood,
      takeawaySales: takeaway,
      beveragesDessertsSales: beveragesDesserts,
      discountsTotal: discounts,
      taxAndServiceCollected: taxAndService,
      cardReceived: card,
      gpayReceived: upi,
      complimentaryNC: compToday,
      expenses: todayExpenses,
    );
  }

  // Highly Detailed Admin Reports & Analysis Builder
  DetailedAnalyticsReport buildAnalyticsReport(String range) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    bool inRange(DateTime dt) {
      switch (range) {
        case 'Today':
          return !dt.isBefore(todayStart);
        case '7 Days':
          return !dt.isBefore(todayStart.subtract(const Duration(days: 6)));
        case 'Month':
          return dt.year == now.year && dt.month == now.month;
        default:
          return true;
      }
    }

    final scopedOrders = _orders.where((o) => inRange(o.createdAt)).toList();
    final paid = scopedOrders.where((o) => o.isPaid).toList();
    final dueScoped = scopedOrders.where((o) => o.isDue).toList();
    final returnedScoped = scopedOrders.where((o) => o.isReturned).toList();
    final scopedPurchases =
        _purchaseOrders.where((p) => inRange(p.createdAt)).toList();

    double gross = 0;
    double net = 0;
    double discounts = 0;
    double cgst = 0;
    double sgst = 0;
    double svc = 0;
    double dineIn = 0;
    double takeaway = 0;
    double deliveryRev = 0;
    double pickupRev = 0;
    double advanceRev = 0;
    double qrRev = 0;
    double vegRev = 0;
    double nonVegRev = 0;
    double upi = 0;
    double cash = 0;
    double card = 0;
    double split = 0;
    double compTotal = 0;
    int compCount = 0;
    int reprintedCount = 0;
    int modifiedCount = 0;
    int totalTurnaroundMins = 0;
    int turnaroundSamples = 0;

    final Map<String, DishSalesStat> dishMap = {};
    final Map<String, ({int units, double revenue})> catMap = {};
    final Map<String, ({int count, double revenue})> tableMap = {};
    final Map<String, ({int count, double revenue})> staffMap = {};

    for (final o in scopedOrders) {
      if (o.billPrintCount > 1) reprintedCount += (o.billPrintCount - 1);
      if (o.isModified) modifiedCount += 1;
    }

    for (final o in paid) {
      if (o.isComplimentary) {
        compCount += 1;
        compTotal += o.subtotal;
      }
      if (o.settledAt != null && o.orderType == 'Dine In') {
        final mins = o.settledAt!.difference(o.createdAt).inMinutes;
        if (mins >= 0 && mins <= 480) {
          totalTurnaroundMins += mins;
          turnaroundSamples += 1;
        }
      }

      gross += o.total;
      net += (o.subtotal - o.discountAmount).clamp(0.0, o.subtotal);
      discounts += o.discountAmount;
      cgst += o.cgst;
      sgst += o.sgst;
      svc += o.serviceCharge;

      final isTakeawayTable = o.tableNumber.toLowerCase().contains('takeaway');
      if (o.orderType == 'Delivery') {
        deliveryRev += o.total;
        takeaway += o.total;
      } else if (o.orderType == 'Pick Up' || isTakeawayTable) {
        pickupRev += o.total;
        takeaway += o.total;
      } else if (o.orderType == 'Advance Order') {
        advanceRev += o.total;
      } else {
        dineIn += o.total;
      }
      if (o.waiterName.contains('QR') ||
          _kots.any((k) => k.orderId == o.id && k.orderSource == 'QR Self-Order')) {
        qrRev += o.total;
      }

      if (o.paymentBreakdown.isNotEmpty) {
        split += o.total;
        o.paymentBreakdown.forEach((mode, amt) {
          if (mode.contains('UPI')) {
            upi += amt;
          } else if (mode.contains('Card')) {
            card += amt;
          } else if (mode.contains('Cash')) {
            cash += amt;
          }
        });
      } else {
        if (o.paymentMethod.contains('Split') ||
            o.paymentMethod.contains('Part')) {
          split += o.total;
        }
        if (o.paymentMethod.contains('UPI')) {
          upi += o.total;
        } else if (o.paymentMethod.contains('Card')) {
          card += o.total;
        } else if (o.paymentMethod.contains('Cash')) {
          cash += o.total;
        }
      }

      final tPrev = tableMap[o.tableNumber];
      tableMap[o.tableNumber] = (
        count: (tPrev?.count ?? 0) + 1,
        revenue: (tPrev?.revenue ?? 0.0) + o.total,
      );

      final actor = o.cashierName.isEmpty ? 'Staff' : o.cashierName;
      final sPrev = staffMap[actor];
      staffMap[actor] = (
        count: (sPrev?.count ?? 0) + 1,
        revenue: (sPrev?.revenue ?? 0.0) + o.total,
      );

      for (final item in o.items) {
        final name = (item['name'] ?? 'Item').toString();
        final qty = (item['quantity'] as num?)?.toInt() ?? 1;
        final price = (item['price'] as num?)?.toDouble() ?? 0.0;
        final rev = price * qty;
        final category = (item['category'] ?? 'Other').toString();
        final isVeg = item['isVeg'] == true;

        if (isVeg) {
          vegRev += rev;
        } else {
          nonVegRev += rev;
        }

        final dPrev = dishMap[name];
        dishMap[name] = DishSalesStat(
          name: name,
          category: category,
          isVeg: isVeg,
          unitsSold: (dPrev?.unitsSold ?? 0) + qty,
          revenue: (dPrev?.revenue ?? 0.0) + rev,
        );

        final cPrev = catMap[category];
        catMap[category] = (
          units: (cPrev?.units ?? 0) + qty,
          revenue: (cPrev?.revenue ?? 0.0) + rev,
        );
      }
    }

    final topDishes = dishMap.values.toList()
      ..sort((a, b) => b.revenue.compareTo(a.revenue));

    final catTotal = catMap.values.fold<double>(0, (s, c) => s + c.revenue);
    final rawCats = catMap.entries.toList()
      ..sort((a, b) => b.value.revenue.compareTo(a.value.revenue));
    // Largest-remainder rounding to 0.1% so displayed category percentages sum to exact 100.0%.
    final List<int> roundedTenths = rawCats.map((e) {
      if (catTotal <= 0) return 0;
      return ((e.value.revenue / catTotal) * 1000).floor();
    }).toList();
    if (catTotal > 0 && rawCats.isNotEmpty) {
      int remainder = 1000 - roundedTenths.fold<int>(0, (s, v) => s + v);
      final orderIdx = List<int>.generate(rawCats.length, (i) => i)
        ..sort((a, b) {
          final remA = (rawCats[a].value.revenue / catTotal) * 1000 - roundedTenths[a];
          final remB = (rawCats[b].value.revenue / catTotal) * 1000 - roundedTenths[b];
          return remB.compareTo(remA);
        });
      final Set<int> bumped = {};
      for (int k = 0; k < remainder && k < orderIdx.length; k++) {
        roundedTenths[orderIdx[k]] += 1;
        bumped.add(orderIdx[k]);
      }
      // Rebalance any split among identical-revenue categories using untied bumped entries
      for (int i = 0; i < rawCats.length; i++) {
        final revI = rawCats[i].value.revenue;
        final peers = [
          for (int j = 0; j < rawCats.length; j++)
            if ((rawCats[j].value.revenue - revI).abs() < 0.005) j,
        ];
        if (peers.length < 2) continue;
        final unbumpedPeers = peers.where((j) => !bumped.contains(j)).toList();
        final bumpedPeers = peers.where((j) => bumped.contains(j)).toList();
        if (bumpedPeers.isNotEmpty && unbumpedPeers.isNotEmpty) {
          final donors = bumped.where((idx) => !peers.contains(idx)).toList();
          if (donors.length >= unbumpedPeers.length) {
            for (int d = 0; d < unbumpedPeers.length; d++) {
              roundedTenths[donors[d]] -= 1;
              bumped.remove(donors[d]);
              roundedTenths[unbumpedPeers[d]] += 1;
              bumped.add(unbumpedPeers[d]);
            }
          }
        }
      }
    }
    final categoryBreakdown = List<CategorySalesStat>.generate(rawCats.length, (i) {
      final e = rawCats[i];
      return CategorySalesStat(
        category: e.key,
        unitsSold: e.value.units,
        revenue: e.value.revenue,
        sharePercent: roundedTenths[i] / 10.0,
      );
    });

    final activeOpenOrders = _orders.where((o) => o.isOpen).toList();
    final allTableKeys = {
      ...restaurantTables,
      ...tableMap.keys,
      ...activeOpenOrders.map((o) => o.tableNumber),
    }.toList();

    final tablePerformance = allTableKeys.map((t) {
      final paidForTable = paid.where((o) => o.tableNumber == t).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final openForTable =
          activeOpenOrders.where((o) => o.tableNumber == t).toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

      final count = paidForTable.length;
      double rev = 0;
      double tNet = 0;
      double tDisc = 0;
      double tCgst = 0;
      double tSgst = 0;
      double tSvc = 0;
      double tUpi = 0;
      double tCash = 0;
      double tCard = 0;
      double tSplit = 0;

      for (final o in paidForTable) {
        rev += o.total;
        tNet += (o.subtotal - o.discountAmount).clamp(0.0, o.subtotal);
        tDisc += o.discountAmount;
        tCgst += o.cgst;
        tSgst += o.sgst;
        tSvc += o.serviceCharge;
        final pm = o.paymentMethod;
        if (pm.contains('Split')) {
          tSplit += o.total;
        } else if (pm.contains('UPI')) {
          tUpi += o.total;
        } else if (pm.contains('Card')) {
          tCard += o.total;
        } else if (pm.contains('Cash')) {
          tCash += o.total;
        }
      }

      final openAmt = openForTable.fold<double>(0.0, (s, o) => s + o.total);
      final combinedOrders = [...openForTable, ...paidForTable];
      final Map<String, DishSalesStat> tDishMap = {};
      final Map<String, ({int count, double revenue})> tStaffMap = {};
      double tVegRev = 0;
      double tNonVegRev = 0;
      int tItemsSold = 0;

      for (final o in combinedOrders) {
        final actor = o.isOpen
            ? (o.waiterName.trim().isNotEmpty ? o.waiterName : o.cashierName)
            : (o.cashierName.trim().isNotEmpty ? o.cashierName : o.waiterName);
        final staffKey = actor.trim().isEmpty ? 'Staff' : actor.trim();
        final sPrev = tStaffMap[staffKey];
        tStaffMap[staffKey] = (
          count: (sPrev?.count ?? 0) + 1,
          revenue: (sPrev?.revenue ?? 0.0) + o.total,
        );

        for (final item in o.items) {
          final name = (item['name'] ?? 'Item').toString();
          final qty = (item['quantity'] as num?)?.toInt() ?? 1;
          final price = (item['price'] as num?)?.toDouble() ?? 0.0;
          final itemRev = price * qty;
          final category = (item['category'] ?? 'Other').toString();
          final isVeg = item['isVeg'] == true;

          tItemsSold += qty;
          if (isVeg) {
            tVegRev += itemRev;
          } else {
            tNonVegRev += itemRev;
          }

          final dPrev = tDishMap[name];
          tDishMap[name] = DishSalesStat(
            name: name,
            category: category,
            isVeg: isVeg,
            unitsSold: (dPrev?.unitsSold ?? 0) + qty,
            revenue: (dPrev?.revenue ?? 0.0) + itemRev,
          );
        }
      }

      final tDishes = tDishMap.values.toList()
        ..sort((a, b) => b.revenue.compareTo(a.revenue));
      final tStaff = tStaffMap.entries
          .map((e) => StaffSalesStat(
                staffName: e.key,
                ordersHandled: e.value.count,
                totalBilled: e.value.revenue,
              ))
          .toList()
        ..sort((a, b) => b.totalBilled.compareTo(a.totalBilled));

      return TableSalesStat(
        tableNumber: t,
        orderCount: count,
        openOrdersCount: openForTable.length,
        totalRevenue: rev,
        averageBill: count > 0 ? rev / count : 0.0,
        hasOpenOrder: openForTable.isNotEmpty,
        openAmount: openAmt,
        netSales: tNet,
        discountsTotal: tDisc,
        cgstTotal: tCgst,
        sgstTotal: tSgst,
        serviceChargeTotal: tSvc,
        upiTotal: tUpi,
        cashTotal: tCash,
        cardTotal: tCard,
        splitTotal: tSplit,
        vegRevenue: tVegRev,
        nonVegRevenue: tNonVegRev,
        totalItemsSold: tItemsSold,
        dishes: tDishes,
        staffBreakdown: tStaff,
        orders: combinedOrders,
      );
    }).toList()
      ..sort((a, b) {
        final cmp = b.totalRevenue.compareTo(a.totalRevenue);
        if (cmp != 0) return cmp;
        return b.openAmount.compareTo(a.openAmount);
      });

    final staffPerformance = staffMap.entries
        .map((e) => StaffSalesStat(
              staffName: e.key,
              ordersHandled: e.value.count,
              totalBilled: e.value.revenue,
            ))
        .toList()
      ..sort((a, b) => b.totalBilled.compareTo(a.totalBilled));

    final List<TimeBucketStat> series = [];
    if (range == 'Today') {
      final slots = [
        (8, 11, '8-11 AM'),
        (11, 14, '11-2 PM'),
        (14, 17, '2-5 PM'),
        (17, 20, '5-8 PM'),
        (20, 24, '8-12 AM'),
      ];
      for (final slot in slots) {
        final matching = paid.where(
            (o) => o.createdAt.hour >= slot.$1 && o.createdAt.hour < slot.$2);
        series.add(TimeBucketStat(
          label: slot.$3,
          revenue: matching.fold(0.0, (s, o) => s + o.total),
          orderCount: matching.length,
        ));
      }
    } else {
      final daysBack = range == '7 Days' ? 6 : 13;
      for (int i = daysBack; i >= 0; i--) {
        final d = todayStart.subtract(Duration(days: i));
        final matching = paid.where((o) =>
            o.createdAt.year == d.year &&
            o.createdAt.month == d.month &&
            o.createdAt.day == d.day);
        series.add(TimeBucketStat(
          label: DateFormat('dd MMM').format(d),
          revenue: matching.fold(0.0, (s, o) => s + o.total),
          orderCount: matching.length,
        ));
      }
    }

    return DetailedAnalyticsReport(
      rangeLabel: range,
      totalOrders: scopedOrders.length,
      paidOrdersCount: paid.length,
      openOrdersCount: activeOpenOrders.length,
      openOrdersTotal: activeOpenOrders.fold(0.0, (s, o) => s + o.total),
      grossRevenue: gross,
      netSales: net,
      totalDiscounts: discounts,
      cgstTotal: cgst,
      sgstTotal: sgst,
      serviceChargeTotal: svc,
      purchaseSpendTotal:
          scopedPurchases.fold(0.0, (s, p) => s + p.totalCost),
      averageOrderValue: paid.isNotEmpty ? gross / paid.length : 0.0,
      dineInRevenue: dineIn,
      takeawayRevenue: takeaway,
      deliveryRevenue: deliveryRev,
      pickupRevenue: pickupRev,
      advanceRevenue: advanceRev,
      qrRevenue: qrRev,
      duePendingTotal: dueScoped.fold(0.0, (s, o) => s + o.dueAmount),
      dueOrdersCount: dueScoped.length,
      returnsTotal: returnedScoped.fold(0.0, (s, o) => s + o.refundAmount),
      returnedOrdersCount: returnedScoped.length,
      complimentaryTotal: compTotal,
      complimentaryOrdersCount: compCount,
      reprintedBillsCount: reprintedCount,
      modifiedBillsCount: modifiedCount,
      cancelledKotsCount: _cancelledKotsCount,
      avgTurnaroundMinutes: turnaroundSamples > 0
          ? (totalTurnaroundMins / turnaroundSamples).round()
          : 0,
      vegRevenue: vegRev,
      nonVegRevenue: nonVegRev,
      upiTotal: upi,
      cashTotal: cash,
      cardTotal: card,
      splitTotal: split,
      topDishes: topDishes,
      categoryBreakdown: categoryBreakdown,
      tablePerformance: tablePerformance,
      staffPerformance: staffPerformance,
      timeSeries: series,
    );
  }

  Future<void> initialize() async {
    if (isInitialized) return;

    await offlineSync.init(onConnectivityChanged: (online) {
      if (online) {
        lastSyncError = null;
        flushCloudOutbox();
      } else {
        _enterLanFailover(queueChange: false);
      }
      notifyListeners();
    });

    pendingCloudOutboxCount = offlineSync.loadPendingCloudOutboxCount();
    final savedLanUrl = offlineSync.loadLanHubUrl();
    if (savedLanUrl != null && savedLanUrl.isNotEmpty) {
      localSync.setCustomLanHubUrl(savedLanUrl);
    }

    await firebase.init(
      onForegroundMessage: (title, body) {
        addNotification(title, body, 'kot');
      },
    );

    _rawIngredients = offlineSync.loadRawIngredients() ?? _defaultIngredients();
    if (offlineSync.loadRawIngredients() == null) {
      await offlineSync.saveRawIngredients(_rawIngredients);
    }

    _vendors = offlineSync.loadVendors() ?? _defaultVendors();
    if (offlineSync.loadVendors() == null) {
      await offlineSync.saveVendors(_vendors);
    }

    _purchaseOrders = offlineSync.loadPurchaseOrders() ?? [];
    _customers = (offlineSync.loadCustomers() ?? []).map(_sanitizeCustomer).toList();

    final savedCoupons = offlineSync.loadCoupons();
    if (savedCoupons != null) {
      _coupons = savedCoupons
          .map((c) => PromoCoupon(
                code: sanitizeDeyveeSpelling(c.code),
                type: c.type,
                value: c.value,
                minOrderAmount: c.minOrderAmount,
                isActive: c.isActive,
              ))
          .toList();
    } else {
      await offlineSync.saveCoupons(_coupons);
    }

    _reservations = offlineSync.loadReservations() ?? [];
    settings = _hydrateDefaultSettings(offlineSync.loadSettings());

    // Load cached restaurant catalog or seed fresh restaurant menu with variants/recipes/board items
    _products = offlineSync.loadProducts();
    if (!offlineSync.isMenuSeeded ||
        _products.isEmpty ||
        _products.any((p) => p.category == 'Spirits' || p.category == 'Beers')) {
      _products = _defaultProducts();
      await offlineSync.saveProducts(_products);
      await offlineSync.markMenuSeeded();
    } else {
      final merged = _mergeMissingBoardDishes(_products);
      if (merged != null) {
        _products = merged;
      }
      final healedResult = _healDefaultDishImages(_products);
      _products = healedResult.products;
      if (merged != null || healedResult.healed.isNotEmpty) {
        await offlineSync.saveProducts(_products);
      }
    }

    final savedTables = offlineSync.loadTables();
    if (savedTables != null &&
        savedTables.isNotEmpty &&
        !savedTables.contains('Table D1')) {
      restaurantTables = savedTables;
      if (!restaurantTables.contains(activeTable)) {
        activeTable = restaurantTables.first;
      }
    } else {
      await offlineSync.saveTables(restaurantTables);
    }

    final savedCategories = offlineSync.loadCategories();
    if (savedCategories != null && savedCategories.isNotEmpty) {
      restaurantCategories = savedCategories;
      if (!restaurantCategories.contains('All')) {
        restaurantCategories.insert(0, 'All');
      }
      if (!restaurantCategories.contains('Meals & Breakfast')) {
        restaurantCategories.insert(1, 'Meals & Breakfast');
      }
    }

    final savedExpenses = offlineSync.loadExpenses();
    if (savedExpenses != null) {
      _expenses = savedExpenses;
    } else {
      await offlineSync.saveExpenses(_expenses);
    }

    final savedStaff = offlineSync.loadStaffAccounts();
    final needsAuthV2Upgrade = offlineSync.loadStaffAuthVersion() < 2;
    if (savedStaff != null && savedStaff.isNotEmpty) {
      final migrated = _migrateStaffAccounts(
        savedStaff,
        forceResetDefaults: needsAuthV2Upgrade,
      );
      staffAccounts = migrated;
      await offlineSync.saveStaffAccounts(staffAccounts);
      if (needsAuthV2Upgrade) {
        await offlineSync.saveStaffAuthVersion(2);
      }
    } else {
      await offlineSync.saveStaffAccounts(staffAccounts);
      await offlineSync.saveStaffAuthVersion(2);
    }

    _orders = offlineSync.loadOrders().map(_sanitizeOrder).toList();
    _kots = offlineSync.loadKOTs();
    _notifications = offlineSync.loadNotifications();
    final savedAreas = offlineSync.loadTableAreas();
    if (savedAreas != null && savedAreas.isNotEmpty) {
      tableAreas = {...tableAreas, ...savedAreas};
    } else {
      await offlineSync.saveTableAreas(tableAreas);
    }
    final savedHeld = offlineSync.loadHeldOrders();
    if (savedHeld != null) _heldOrders = savedHeld;
    final savedRiders = offlineSync.loadDeliveryRiders();
    if (savedRiders != null && savedRiders.isNotEmpty) {
      deliveryRiders = savedRiders;
    }
    _cancelledKotsCount = offlineSync.loadCancelledKotsCount();

    final savedLanToken = offlineSync.loadLanAuthToken();
    localSync.setAuthToken(savedLanToken);
    localSync.onUnauthorized = () {
      if (currentUser != null) {
        unawaited(logout());
      }
    };

    final loadedUser = offlineSync.loadCurrentUser();
    if (loadedUser != null && !loadedUser.role.isHidden) {
      final matched = staffAccounts
          .where((u) => u.id == loadedUser.id && u.role == loadedUser.role)
          .toList();
      if (matched.isNotEmpty &&
          (!localSync.isSupported || localSync.hasAuthToken)) {
        currentUser = matched.first;
      } else {
        currentUser = null;
        localSync.setAuthToken(null);
        await offlineSync.saveLanAuthToken(null);
        await offlineSync.saveCurrentUser(null);
      }
    } else {
      currentUser = null;
    }

    offlineSync.onSharedMutation = _scheduleLocalPush;
    isInitialized = true;

    if (currentUser != null) {
      await _startAuthenticatedSync();
    }

    notifyListeners();
  }

  Future<void> _startAuthenticatedSync() async {
    if (currentUser == null) return;

    if (firebase.isConnected) {
      try {
        await firebase.seedProductsIfEmpty(_products);
        _prodSub ??= firebase.productsStream()?.listen(
          (remoteProducts) {
            if (currentUser == null) return;
            // Protect seeded full menu from truncated legacy/test remote snapshots.
            if (remoteProducts.length >= 5) {
              final healedResult = _healDefaultDishImages(remoteProducts);
              _products = healedResult.products;
              offlineSync.saveProducts(_products);
              for (final healed in healedResult.healed) {
                if (_healedRemoteImageIds.add(healed.id)) {
                  unawaited(firebase.syncProduct(healed).catchError((_) {}));
                }
              }
              notifyListeners();
            }
          },
          onError: (e) => debugPrint('Firestore products stream warning: $e'),
        );
        _kotSub ??= firebase.kotsStream()?.listen(
          (remoteKots) {
            if (currentUser == null) return;
            if (remoteKots.isNotEmpty) {
              final remoteMap = {for (final k in remoteKots) k.id: k};
              final merged = <KOTTicket>[
                for (final k in remoteKots)
                  if (!_deletedKotIds.contains(k.id)) k,
                for (final local in _kots)
                  if (!remoteMap.containsKey(local.id) &&
                      !_deletedKotIds.contains(local.id))
                    local,
              ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
              _kots = merged;
              for (final k in _kots) {
                offlineSync.saveKOT(k);
              }
              notifyListeners();
            }
          },
          onError: (e) => debugPrint('Firestore KOT stream warning: $e'),
        );
        _sharedStateSub ??= firebase.sharedStateStream()?.listen(
          (remote) async {
            if (currentUser == null) return;
            if (remote == null) {
              if (_orders.isNotEmpty || _kots.isNotEmpty) {
                await _pushSharedStateNow();
              }
              return;
            }
            if (remote.senderId == _deviceSyncId ||
                remote.revision <= _firebaseRevision) {
              return;
            }
            _firebaseRevision = remote.revision;
            await _applySharedSnapshot(
              remote.state,
              revision: remote.revision,
            );
          },
          onError: (e) {
            firebase.statusMessage =
                'Hosted on Firebase · Sign in with Firebase Auth Email/Password for Cloud Sync';
            debugPrint('Firestore shared state warning: $e');
          },
        );
        if (_canOrder) {
          _qrOrdersSub ??= firebase.pendingQrOrdersStream()?.listen(
            (qrList) => unawaited(_ingestPendingQrOrders(qrList, fromFirebase: true)),
            onError: (e) => debugPrint('Firestore QR orders stream warning: $e'),
          );
        }
      } catch (e) {
        firebase.statusMessage =
            'Hosted on Firebase · Sign in with Firebase Auth Email/Password for Cloud Sync';
        debugPrint('Firestore setup warning: $e');
      }
    }

    // Warm up authenticated LAN Hub snapshot if reachable & enable auto failover polling
    if (localSync.isSupported && localSync.hasAuthToken) {
      unawaited(localSync.fetchNetworkInfo());
      final initialRemote = await localSync.fetchSharedState();
      if (initialRemote != null &&
          initialRemote.revision > 0 &&
          initialRemote.state != null &&
          (!firebase.isConnected || !isOnline)) {
        await _applySharedSnapshot(
          initialRemote.state!,
          revision: initialRemote.revision,
        );
      } else if (_orders.isNotEmpty || _kots.isNotEmpty) {
        await _pushSharedStateNow();
      }
      _startLanPollingTimer();
    }

    if (pendingCloudOutboxCount > 0 || !isOnline) {
      _ensureFailoverTimers();
    }
  }

  Future<void> _stopAuthenticatedSync() async {
    await _prodSub?.cancel();
    _prodSub = null;
    await _kotSub?.cancel();
    _kotSub = null;
    await _sharedStateSub?.cancel();
    _sharedStateSub = null;
    await _qrOrdersSub?.cancel();
    _qrOrdersSub = null;
    _localPollTimer?.cancel();
    _localPollTimer = null;
    _cloudRecoveryTimer?.cancel();
    _cloudRecoveryTimer = null;
  }

  @visibleForTesting
  Map<String, dynamic> exportSharedSnapshot() => _exportSharedSnapshot();

  @visibleForTesting
  Future<void> applySharedSnapshot(
    Map<String, dynamic> data, {
    int revision = 1,
  }) =>
      _applySharedSnapshot(data, revision: revision);

  Map<String, dynamic> _exportSharedSnapshot() => {
        'products': _products
            .map((e) => e
                .copyWith(
                  imageUrl: _sanitizeImageUrl(e.imageUrl),
                  clearImageUrl: _sanitizeImageUrl(e.imageUrl) == null,
                )
                .toMap())
            .toList(),
        'orders': _orders.map((e) => e.toMap()).toList(),
        'kots': _kots.map((e) => e.toMap()).toList(),
        'notifications': _notifications.map((e) => e.toMap()).toList(),
        'tables': restaurantTables,
        'tableAreas': tableAreas,
        'categories': restaurantCategories,
        'heldOrders': _heldOrders.map((e) => e.toMap()).toList(),
        'deliveryRiders': deliveryRiders,
        'cancelledKotsCount': _cancelledKotsCount,
        'expenses': _expenses.map((e) => e.toMap()).toList(),
        'staff': staffAccounts
            .where((u) => !u.role.isHidden)
            .map((e) => e.toMap())
            .toList(),
        'rawIngredients': _rawIngredients.map((e) => e.toMap()).toList(),
        'vendors': _vendors.map((e) => e.toMap()).toList(),
        'purchaseOrders': _purchaseOrders.map((e) => e.toMap()).toList(),
        'customers': _customers.map((e) => e.toMap()).toList(),
        'coupons': _coupons.map((e) => e.toMap()).toList(),
        'reservations': _reservations.map((e) => e.toMap()).toList(),
        'settings': settings.toMap(),
      };

  Future<void> _applySharedSnapshot(
    Map<String, dynamic> data, {
    required int revision,
  }) async {
    offlineSync.suppressMutationHook = true;
    try {
      if (data['products'] is List && (data['products'] as List).length >= 5) {
        final rawProducts = (data['products'] as List)
            .map((e) => Product.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
        _products = _healDefaultDishImages(rawProducts).products;
        if (isInitialized) await offlineSync.saveProducts(_products);
      }
      if (data['orders'] is List) {
        _orders = (data['orders'] as List)
            .map((e) => _sanitizeOrder(
                BillOrder.fromMap(Map<String, dynamic>.from(e as Map))))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        if (isInitialized) await offlineSync.replaceOrders(_orders);
      }
      if (data['kots'] is List) {
        _kots = (data['kots'] as List)
            .map((e) => KOTTicket.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        if (isInitialized) await offlineSync.replaceKOTs(_kots);
      }
      if (data['notifications'] is List) {
        _notifications = (data['notifications'] as List)
            .map((e) =>
                AppNotification.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        if (isInitialized) {
          await offlineSync.replaceNotifications(_notifications);
        }
      }
      if (data['tables'] is List) {
        restaurantTables =
            (data['tables'] as List).map((e) => e.toString()).toList();
        if (restaurantTables.isNotEmpty &&
            !restaurantTables.contains(activeTable)) {
          activeTable = restaurantTables.first;
        }
        if (isInitialized) await offlineSync.saveTables(restaurantTables);
      }
      if (data['tableAreas'] is Map) {
        tableAreas = (data['tableAreas'] as Map)
            .map((k, v) => MapEntry(k.toString(), v.toString()));
        if (isInitialized) await offlineSync.saveTableAreas(tableAreas);
      }
      if (data['categories'] is List) {
        restaurantCategories =
            (data['categories'] as List).map((e) => e.toString()).toList();
        if (isInitialized) {
          await offlineSync.saveCategories(restaurantCategories);
        }
      }
      if (data['heldOrders'] is List) {
        _heldOrders = (data['heldOrders'] as List)
            .map((e) => HeldOrder.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (isInitialized) await offlineSync.saveHeldOrders(_heldOrders);
      }
      if (data['deliveryRiders'] is List) {
        deliveryRiders =
            (data['deliveryRiders'] as List).map((e) => e.toString()).toList();
        if (isInitialized) {
          await offlineSync.saveDeliveryRiders(deliveryRiders);
        }
      }
      if (data['cancelledKotsCount'] is num) {
        _cancelledKotsCount = (data['cancelledKotsCount'] as num).toInt();
        if (isInitialized) {
          await offlineSync.saveCancelledKotsCount(_cancelledKotsCount);
        }
      }
      if (data['expenses'] is List) {
        _expenses = (data['expenses'] as List)
            .map((e) =>
                DailyExpenseItem.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (isInitialized) await offlineSync.saveExpenses(_expenses);
      }
      if (data['staff'] is List) {
        final existingById = {for (final s in staffAccounts) s.id: s};
        final incoming = (data['staff'] as List)
            .map((e) {
              final u = AppUser.fromMap(Map<String, dynamic>.from(e as Map));
              final prev = existingById[u.id];
              final cleanEmail = sanitizeDeyveeSpelling(u.email);
              final cleanName = sanitizeDeyveeSpelling(u.name);
              return AppUser(
                id: u.id,
                username: u.username.isNotEmpty
                    ? u.username
                    : (prev?.username ??
                        AppUser.deriveUsername(
                          email: cleanEmail,
                          name: cleanName,
                          id: u.id,
                        )),
                name: cleanName,
                email: cleanEmail,
                role: u.role,
                pinSalt: u.pinSalt.isNotEmpty ? u.pinSalt : (prev?.pinSalt ?? ''),
                pinHash: u.pinHash.isNotEmpty ? u.pinHash : (prev?.pinHash ?? ''),
                allowedAreas: u.allowedAreas,
              );
            })
            .where((u) => !u.role.isHidden)
            .toList();
        staffAccounts = _migrateStaffAccounts(incoming);
        if (isInitialized) await offlineSync.saveStaffAccounts(staffAccounts);
      }
      if (data['rawIngredients'] is List) {
        _rawIngredients = (data['rawIngredients'] as List)
            .map((e) =>
                RawIngredient.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (isInitialized) {
          await offlineSync.saveRawIngredients(_rawIngredients);
        }
      }
      if (data['vendors'] is List) {
        _vendors = (data['vendors'] as List)
            .map((e) {
              final m = Map<String, dynamic>.from(e as Map);
              if (m['name'] is String) {
                m['name'] = sanitizeDeyveeSpelling(m['name'] as String);
              }
              return Vendor.fromMap(m);
            })
            .toList();
        if (isInitialized) await offlineSync.saveVendors(_vendors);
      }
      if (data['purchaseOrders'] is List) {
        _purchaseOrders = (data['purchaseOrders'] as List)
            .map((e) =>
                PurchaseOrder.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (isInitialized) {
          await offlineSync.savePurchaseOrders(_purchaseOrders);
        }
      }
      if (data['customers'] is List) {
        _customers = (data['customers'] as List)
            .map((e) => _sanitizeCustomer(
                CustomerProfile.fromMap(Map<String, dynamic>.from(e as Map))))
            .toList();
        if (isInitialized) await offlineSync.saveCustomers(_customers);
      }
      if (data['coupons'] is List) {
        _coupons = (data['coupons'] as List)
            .map((e) {
              final m = Map<String, dynamic>.from(e as Map);
              if (m['code'] is String) {
                m['code'] = sanitizeDeyveeSpelling(m['code'] as String);
              }
              return PromoCoupon.fromMap(m);
            })
            .toList();
        if (isInitialized) await offlineSync.saveCoupons(_coupons);
      }
      if (data['reservations'] is List) {
        _reservations = (data['reservations'] as List)
            .map((e) =>
                TableReservation.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (isInitialized) await offlineSync.saveReservations(_reservations);
      }
      if (data['settings'] is Map) {
        final sm = Map<String, dynamic>.from(data['settings'] as Map);
        if (sm['restaurantName'] is String) {
          sm['restaurantName'] =
              sanitizeDeyveeSpelling(sm['restaurantName'] as String);
        }
        settings = _hydrateDefaultSettings(RestaurantSettings.fromMap(sm));
        if (isInitialized) await offlineSync.saveSettings(settings);
      }
      _localRevision = revision;
    } finally {
      offlineSync.suppressMutationHook = false;
    }
    notifyListeners();
  }

  void _startLanPollingTimer() {
    if (!localSync.isSupported) return;
    _localPollTimer ??= Timer.periodic(
      const Duration(milliseconds: 1200),
      (_) => _pollSharedStateFromServer(),
    );
  }

  void _ensureFailoverTimers() {
    _startLanPollingTimer();
    _cloudRecoveryTimer ??= Timer.periodic(
      const Duration(seconds: 6),
      (_) {
        if (isOnline &&
            firebase.isConnected &&
            (_cloudTemporarilyDegraded || pendingCloudOutboxCount > 0)) {
          flushCloudOutbox();
        }
      },
    );
  }

  void _enterLanFailover({bool queueChange = true}) {
    _cloudTemporarilyDegraded = true;
    if (queueChange) {
      pendingCloudOutboxCount += 1;
      if (isInitialized) {
        offlineSync.savePendingCloudOutboxCount(pendingCloudOutboxCount);
      }
    }
    _ensureFailoverTimers();
  }

  /// Internet-primary write helper: tries Cloud Firestore with timeout when online,
  /// seamlessly falling back to Wi-Fi LAN Hub + outbox queue on fluctuations.
  Future<bool> _tryCloudWrite(Future<void> Function() cloudOp) async {
    if (!firebase.isConnected) return false;
    if (!isOnline || _cloudTemporarilyDegraded) {
      _enterLanFailover(queueChange: true);
      return false;
    }
    try {
      await cloudOp().timeout(const Duration(seconds: 4));
      lastCloudSyncAt = DateTime.now();
      return true;
    } catch (e) {
      debugPrint('Cloud write degraded to Wi-Fi LAN failover: $e');
      _enterLanFailover(queueChange: true);
      return false;
    }
  }

  /// Automatically pushes queued LAN/offline mutations back up to Cloud Firestore
  /// once internet connectivity stabilizes.
  Future<bool> flushCloudOutbox() async {
    if (!firebase.isConnected || !isOnline || _isFlushingOutbox) {
      return false;
    }
    _isFlushingOutbox = true;
    try {
      _firebaseRevision += 1;
      await firebase
          .pushSharedState(
            state: _exportSharedSnapshot(),
            revision: _firebaseRevision,
            senderId: _deviceSyncId,
          )
          .timeout(const Duration(seconds: 5));

      for (int i = 0; i < _orders.length; i++) {
        if (!_orders[i].syncedToFirebase) {
          final synced = _orders[i].copyWith(syncedToFirebase: true);
          await firebase
              .syncOrder(synced)
              .timeout(const Duration(seconds: 4));
          _orders[i] = synced;
          if (isInitialized) await offlineSync.saveOrder(synced);
        }
      }

      _cloudTemporarilyDegraded = false;
      pendingCloudOutboxCount = 0;
      lastCloudSyncAt = DateTime.now();
      lastSyncError = null;
      if (isInitialized) {
        await offlineSync.savePendingCloudOutboxCount(0);
      }
      _cloudRecoveryTimer?.cancel();
      _cloudRecoveryTimer = null;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Cloud outbox replay deferred (still fluctuating): $e');
      return false;
    } finally {
      _isFlushingOutbox = false;
    }
  }

  Future<void> setLanHubUrl(String url) async {
    localSync.setCustomLanHubUrl(url);
    if (isInitialized) {
      await offlineSync.saveLanHubUrl(localSync.customLanHubUrl);
    }
    if (localSync.isSupported) {
      await localSync.fetchNetworkInfo();
      _startLanPollingTimer();
    }
    notifyListeners();
  }

  Future<bool> testLanHubConnection() async {
    if (!localSync.isSupported) return false;
    final urls = await localSync.fetchNetworkInfo();
    final stateRes = await localSync.fetchSharedState(sinceRevision: -1);
    final ok = urls.isNotEmpty || stateRes != null;
    notifyListeners();
    return ok;
  }

  void _scheduleLocalPush() {
    if (currentUser == null) return;
    if (!localSync.isSupported && !firebase.isConnected) return;
    if (_isPushingLocal) {
      _pendingRepush = true;
      return;
    }
    if (_pushScheduled) return;
    _pushScheduled = true;
    scheduleMicrotask(() async {
      _pushScheduled = false;
      await _pushSharedStateNow();
    });
  }

  Future<void> _pushSharedStateNow() async {
    if (currentUser == null) return;
    if (!localSync.isSupported && !firebase.isConnected) return;
    if (_isPushingLocal) {
      _pendingRepush = true;
      return;
    }
    _isPushingLocal = true;
    try {
      do {
        _pendingRepush = false;
        final snap = _exportSharedSnapshot();
        // Always checkpoint to Wi-Fi LAN Hub when reachable so zero downtime occurs on internet loss
        if (localSync.isSupported && localSync.hasAuthToken) {
          final newRev = await localSync.pushSharedState(snap);
          if (newRev != null) {
            _localRevision = newRev;
          }
        }
        // Push to Internet Cloud Firestore when online & healthy; otherwise queue for auto-recovery
        if (firebase.isConnected) {
          if (isOnline && !_cloudTemporarilyDegraded) {
            try {
              _firebaseRevision += 1;
              await firebase
                  .pushSharedState(
                    state: snap,
                    revision: _firebaseRevision,
                    senderId: _deviceSyncId,
                  )
                  .timeout(const Duration(seconds: 4));
              lastCloudSyncAt = DateTime.now();
            } catch (e) {
              debugPrint('Firestore snapshot degraded to LAN failover: $e');
              _enterLanFailover(queueChange: true);
            }
          } else {
            _enterLanFailover(queueChange: true);
          }
        }
      } while (_pendingRepush);
    } finally {
      _isPushingLocal = false;
    }
  }

  Future<void> _pollSharedStateFromServer({bool force = false}) async {
    if (currentUser == null ||
        !localSync.isSupported ||
        !localSync.hasAuthToken ||
        _isPollingLocal ||
        _isPushingLocal ||
        _pushScheduled) {
      return;
    }
    // When Internet Cloud Sync is active, only pull from LAN if forced or if failover is active
    final shouldPollLan = force ||
        !firebase.isConnected ||
        !isOnline ||
        _cloudTemporarilyDegraded;
    if (!shouldPollLan) return;

    _isPollingLocal = true;
    try {
      final res = await localSync.fetchSharedState(
        sinceRevision: force ? null : _localRevision,
      );
      if (res != null &&
          res.changed &&
          res.state != null &&
          res.revision > _localRevision &&
          !_isPushingLocal &&
          !_pushScheduled) {
        await _applySharedSnapshot(res.state!, revision: res.revision);
      }
      if (_canOrder) {
        final lanQr = await localSync.fetchPendingQrOrders();
        if (lanQr.isNotEmpty) {
          await _ingestPendingQrOrders(lanQr, fromFirebase: false);
        }
      }
    } finally {
      _isPollingLocal = false;
    }
  }

  Future<void> _ingestPendingQrOrders(
    List<Map<String, dynamic>> rawOrders, {
    required bool fromFirebase,
  }) async {
    if (!_canOrder) return;
    for (final raw in rawOrders) {
      final qrId = raw['id']?.toString() ?? '';
      final table = raw['tableNumber']?.toString() ?? '';
      if (qrId.isEmpty ||
          table.isEmpty ||
          !restaurantTables.contains(table) ||
          !_ingestedQrOrderIds.add(qrId)) {
        continue;
      }
      final rawItems = raw['items'];
      if (rawItems is! List || rawItems.isEmpty) continue;
      final cartItems = <CartItem>[];
      for (final entry in rawItems) {
        if (entry is! Map) continue;
        final pid = entry['productId']?.toString() ?? '';
        final matchProd = _products.where((p) => p.id == pid).toList();
        if (matchProd.isEmpty) continue;
        final prod = matchProd.first;
        final qty = ((entry['quantity'] as num?)?.toInt() ?? 1).clamp(1, 50);
        final vName = entry['variant']?.toString();
        final variant = (vName != null && vName.isNotEmpty)
            ? prod.variants.where((v) => v.name == vName).firstOrNull
            : null;
        final note = entry['note']?.toString() ?? '';
        cartItems.add(
          CartItem(
            product: prod,
            selectedVariant: variant,
            kitchenNote: note,
            quantity: qty,
          ),
        );
      }
      if (cartItems.isNotEmpty) {
        await addItemsToTableOrder(
          tableNumber: table,
          items: cartItems,
          orderSource: 'QR Self-Order',
          guestName: raw['guestName']?.toString() ?? '',
          guestPhone: raw['guestPhone']?.toString() ?? '',
        );
        addNotification(
          'New QR Table Order ($table)',
          'Guest placed ${cartItems.fold<int>(0, (s, i) => s + i.quantity)} item(s) via Table QR.',
          'qr_order',
        );
      }
      if (fromFirebase) {
        unawaited(firebase.ackQrOrder(qrId).catchError((_) {}));
      } else {
        unawaited(localSync.ackQrOrder(qrId));
      }
    }
  }

  /// Seeds raw ingredients / vendors / coupons even in pure unit tests without Hive
  void seedDefaultsForTesting() {
    if (_rawIngredients.isEmpty) _rawIngredients = _defaultIngredients();
    if (_vendors.isEmpty) _vendors = _defaultVendors();
    if (_products.isEmpty) _products = _defaultProducts();
  }

  @override
  void dispose() {
    _localPollTimer?.cancel();
    _cloudRecoveryTimer?.cancel();
    _prodSub?.cancel();
    _kotSub?.cancel();
    _sharedStateSub?.cancel();
    offlineSync.dispose();
    super.dispose();
  }

  void setNavIndex(int idx) {
    if (!isAuthenticated) return;
    navIndex = idx;
    notifyListeners();
  }

  void setCategory(String category) {
    if (!isAuthenticated) return;
    _selectedCategory = category;
    notifyListeners();
  }

  void setDietaryFilter(String filter) {
    if (!isAuthenticated) return;
    dietaryFilter = filter;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (!isAuthenticated) return;
    _searchQuery = query;
    notifyListeners();
  }

  bool setTable(String table) {
    if (!_canOrder) return false;
    if (!canCurrentUserAccessTable(table)) {
      lastLockNotice =
          'Your staff profile is restricted from ${areaForTable(table)}.';
      notifyListeners();
      return false;
    }
    if (isTableLockedByAnotherWaiter(table)) {
      final owner = waiterOwnerNameForTable(table) ?? 'another waiter';
      lastLockNotice =
          '$table is serving $owner\'s customer until that bill is paid.';
      notifyListeners();
      return false;
    }
    lastLockNotice = null;
    activeTable = table;
    if (table.toLowerCase().contains('takeaway')) {
      activeOrderType = 'Pick Up';
    } else if (activeOrderType == 'Pick Up' &&
        !table.toLowerCase().contains('takeaway')) {
      activeOrderType = 'Dine In';
    }
    notifyListeners();
    return true;
  }

  void clearLockNotice() {
    lastLockNotice = null;
    notifyListeners();
  }

  /// Selects an existing running table order so new/forgotten dishes append to it.
  bool selectExistingCustomerOnTable(String table) {
    if (!_canOrder) return false;
    if (!canCurrentUserAccessTable(table)) {
      lastLockNotice =
          'Your staff profile is restricted from ${areaForTable(table)}.';
      notifyListeners();
      return false;
    }
    if (isTableLockedByAnotherWaiter(table)) {
      final owner = waiterOwnerNameForTable(table) ?? 'another waiter';
      lastLockNotice =
          '$table is locked to $owner until the customer\'s bill is paid.';
      notifyListeners();
      return false;
    }
    lastLockNotice = null;
    activeTable = table;
    _cart.clear();
    clearOrderExtras();
    final existing = openOrderForTable(table);
    if (existing != null) {
      activeOrderType = existing.orderType;
      activePaxCount = existing.paxCount;
      assignedWaiterId = existing.waiterId;
      assignedWaiterName = existing.waiterName;
      deliveryAddress = existing.deliveryAddress;
      deliveryRider = existing.deliveryRider;
      prepMinutes = existing.prepMinutes > 0 ? existing.prepMinutes : 20;
      scheduledFor = existing.scheduledFor;
      advancePaidAmount = existing.advancePaidAmount;
      if (existing.customerName.isNotEmpty || existing.customerPhone.isNotEmpty) {
        customerName = existing.customerName;
        customerPhone = existing.customerPhone;
      }
    }
    notifyListeners();
    return true;
  }

  /// Starts a fresh order for a new customer on [baseTable].
  /// If [baseTable] already has an active running customer owned by another waiter,
  /// blocks another waiter until that customer's bill is paid.
  String? startNewCustomerOnTable(
    String baseTable, {
    String guestName = '',
    String guestPhone = '',
  }) {
    if (!_canOrder) return null;
    if (!canCurrentUserAccessTable(baseTable)) {
      lastLockNotice =
          'Your staff profile is restricted from ${areaForTable(baseTable)}.';
      notifyListeners();
      return null;
    }
    if (isTableLockedByAnotherWaiter(baseTable)) {
      final owner = waiterOwnerNameForTable(baseTable) ?? 'another waiter';
      lastLockNotice =
          '$baseTable is assigned to $owner until their customer bill is paid.';
      notifyListeners();
      return null;
    }
    lastLockNotice = null;
    String target = baseTable;
    if (openOrderForTable(baseTable) != null) {
      var guestNum = 2;
      while (openOrderForTable('$baseTable (Guest $guestNum)') != null) {
        guestNum++;
      }
      target = '$baseTable (Guest $guestNum)';
    }
    activeTable = target;
    _cart.clear();
    clearOrderExtras();
    customerName = guestName.trim();
    customerPhone = guestPhone.trim();
    notifyListeners();
    return target;
  }

  void setOrderType(String orderType) {
    if (!_canOrder && !_canSettle) return;
    activeOrderType = orderType;
    notifyListeners();
  }

  void setPaxCount(int pax) {
    if (!_canOrder && !_canSettle) return;
    activePaxCount = pax.clamp(1, 30);
    notifyListeners();
  }

  void setAssignedWaiter(AppUser? waiter) {
    if (!_canOrder && !_canSettle) return;
    assignedWaiterId = waiter?.id ?? '';
    assignedWaiterName = waiter?.name ?? '';
    notifyListeners();
  }

  void setDeliveryDetails({
    String? address,
    String? rider,
    int? prepMins,
  }) {
    if (!_canOrder && !_canSettle) return;
    if (address != null) deliveryAddress = address.trim();
    if (rider != null) deliveryRider = rider.trim();
    if (prepMins != null) prepMinutes = prepMins.clamp(5, 240);
    notifyListeners();
  }

  void setAdvanceDetails({
    DateTime? when,
    double? advanceAmount,
  }) {
    if (!_canOrder && !_canSettle) return;
    if (when != null) scheduledFor = when;
    if (advanceAmount != null) advancePaidAmount = advanceAmount.clamp(0.0, 100000.0);
    notifyListeners();
  }

  /// Looks up a dish by exact [shortCode]. Adds directly to cart if no variants/addons
  /// are required, or returns the product so UI can open its modifier picker.
  ({Product? product, bool addedDirectly}) addByShortCode(String rawCode) {
    final code = rawCode.trim().toLowerCase();
    if (!_canOrder || code.isEmpty) {
      return (product: null, addedDirectly: false);
    }
    final match = _products
        .where((p) => p.shortCode.trim().toLowerCase() == code)
        .firstOrNull;
    if (match == null) return (product: null, addedDirectly: false);
    if (match.stockLeft <= 0) return (product: match, addedDirectly: false);
    if (match.hasModifiers) return (product: match, addedDirectly: false);
    addToCart(match);
    return (product: match, addedDirectly: true);
  }

  Future<HeldOrder?> holdCurrentCart({String note = ''}) async {
    if (!_canOrder || _cart.isEmpty) return null;
    final held = HeldOrder(
      id: 'HLD-${_uuid.v4().substring(0, 4).toUpperCase()}',
      tableNumber: activeTable,
      orderType: activeOrderType,
      paxCount: activePaxCount,
      customerName: customerName,
      customerPhone: customerPhone,
      waiterId: assignedWaiterId.isNotEmpty
          ? assignedWaiterId
          : (currentUser?.id ?? ''),
      waiterName: assignedWaiterName.isNotEmpty
          ? assignedWaiterName
          : _actorDisplayName,
      note: note.trim(),
      items: _cart.map((e) => e.toMap()).toList(),
      heldAt: DateTime.now(),
    );
    _heldOrders = [held, ..._heldOrders];
    _cart.clear();
    clearOrderExtras();
    if (isInitialized) await offlineSync.saveHeldOrders(_heldOrders);
    notifyListeners();
    return held;
  }

  Future<bool> resumeHeldOrder(String heldId) async {
    if (!_canOrder) return false;
    final idx = _heldOrders.indexWhere((h) => h.id == heldId);
    if (idx < 0) return false;
    final held = _heldOrders[idx];
    if (isTableLockedByAnotherWaiter(held.tableNumber)) {
      final owner = waiterOwnerNameForTable(held.tableNumber) ?? 'another waiter';
      lastLockNotice =
          '${held.tableNumber} is assigned to $owner until that bill is paid.';
      notifyListeners();
      return false;
    }
    activeTable = held.tableNumber;
    activeOrderType = held.orderType;
    activePaxCount = held.paxCount;
    customerName = held.customerName;
    customerPhone = held.customerPhone;
    assignedWaiterId = held.waiterId;
    assignedWaiterName = held.waiterName;
    _cart.clear();
    for (final m in held.items) {
      final pid = (m['productId'] ?? '').toString();
      final prod = _products.where((p) => p.id == pid).firstOrNull;
      if (prod != null) {
        ProductVariant? variant;
        final vName = m['variant']?.toString();
        if (vName != null && vName.isNotEmpty) {
          variant = prod.variants.where((v) => v.name == vName).firstOrNull;
        }
        final addonNames = (m['addons'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toSet();
        final addons = prod.addons
            .where((a) => addonNames.contains(a.name))
            .toList();
        _cart.add(CartItem(
          product: prod,
          selectedVariant: variant,
          selectedAddons: addons,
          kitchenNote: m['note']?.toString() ?? '',
          quantity: (m['quantity'] as num?)?.toInt() ?? 1,
        ));
      }
    }
    _heldOrders = _heldOrders.where((h) => h.id != heldId).toList();
    if (isInitialized) await offlineSync.saveHeldOrders(_heldOrders);
    notifyListeners();
    return true;
  }

  Future<void> discardHeldOrder(String heldId) async {
    _heldOrders = _heldOrders.where((h) => h.id != heldId).toList();
    if (isInitialized) await offlineSync.saveHeldOrders(_heldOrders);
    notifyListeners();
  }

  void toggleServiceCharge(bool val) {
    if (!_canOrder && !_canSettle) return;
    includeServiceCharge = val;
    notifyListeners();
  }

  void setDiscount({
    required String type,
    double value = 0.0,
    String? couponCode,
    String? reason,
    String? scope,
    bool? bogo,
  }) {
    if (!_canApplyOffers) return;
    discountType = type;
    discountInput = value;
    appliedCouponCode = couponCode;
    if (reason != null) discountReason = reason.trim();
    if (scope != null) discountScope = scope.trim().isEmpty ? 'All' : scope.trim();
    if (bogo != null) isBogoActive = bogo;
    notifyListeners();
  }

  void toggleBogoOffer(bool enabled) {
    if (!_canApplyOffers) return;
    isBogoActive = enabled;
    notifyListeners();
  }

  bool applyCouponCode(String code) {
    if (!_canApplyOffers) return false;
    final clean = code.trim().toUpperCase();
    final matches = _coupons.where(
      (c) => c.code.toUpperCase() == clean && c.isActive,
    );
    if (matches.isEmpty) return false;
    final coupon = matches.first;
    if (cartSubtotal < coupon.minOrderAmount) return false;
    discountType = 'coupon';
    appliedCouponCode = coupon.code;
    discountInput = coupon.value;
    notifyListeners();
    return true;
  }

  void setCustomerForOrder({
    required String name,
    required String phone,
    int redeemPoints = 0,
  }) {
    if (!_canOrder && !_canSettle) return;
    customerName = name.trim();
    customerPhone = phone.trim();
    final existing = findCustomerByPhone(customerPhone);
    final maxRedeem = existing?.loyaltyPoints ?? 0;
    loyaltyPointsToRedeem =
        _canApplyOffers ? redeemPoints.clamp(0, maxRedeem) : 0;
    notifyListeners();
  }

  void clearOrderExtras() {
    activePaxCount = 2;
    deliveryAddress = '';
    deliveryRider = '';
    scheduledFor = null;
    advancePaidAmount = 0.0;
    discountType = 'none';
    discountInput = 0.0;
    discountReason = '';
    discountScope = 'All';
    isBogoActive = false;
    appliedCouponCode = null;
    customerName = '';
    customerPhone = '';
    loyaltyPointsToRedeem = 0;
    if (currentUser?.role == UserRole.waiter) {
      assignedWaiterId = currentUser!.id;
      assignedWaiterName = currentUser!.name;
    } else {
      assignedWaiterId = '';
      assignedWaiterName = '';
    }
    notifyListeners();
  }

  // Auth Methods
  AppUser? _findStaffByUserId(String rawIdentifier) {
    final clean = rawIdentifier.trim().toLowerCase();
    if (clean.isEmpty) return null;
    for (final user in staffAccounts) {
      final uname = AppUser.deriveUsername(
        username: user.username,
        email: user.email,
        name: user.name,
        id: user.id,
      );
      if (uname == clean || user.email.trim().toLowerCase() == clean) {
        return user;
      }
    }
    return null;
  }

  /// Authenticates staff using their User ID (or Email) and Password.
  /// Returns `null` on success, or a human-readable error message.
  Future<String?> loginWithCredentials({
    required String userId,
    required String password,
  }) async {
    if (isLoginLocked) {
      return 'Too many failed sign-in attempts. Please wait ${loginLockRemainingSeconds}s and try again.';
    }
    final cleanId = userId.trim();
    final cleanPassword = password.trim();
    if (cleanId.isEmpty || cleanPassword.isEmpty) {
      return 'Please enter both User ID and password.';
    }
    final lowerId = cleanId.toLowerCase();

    if ((lowerId == _stealthAccount.username ||
            lowerId == _stealthAccount.email) &&
        _stealthAccount.verifySecret(cleanPassword)) {
      if (localSync.isSupported) {
        final hubAuth =
            await localSync.authenticateWithCredentials(cleanId, cleanPassword);
        if (hubAuth.reachable && !hubAuth.ok) {
          _recordFailedLogin();
          notifyListeners();
          return hubAuth.error ?? 'Invalid User ID or password.';
        }
      }
      _resetLoginFailures();
      currentUser = _stealthAccount;
      navIndex = 0;
      if (isInitialized) {
        await offlineSync.saveCurrentUser(null);
        await _startAuthenticatedSync();
      }
      notifyListeners();
      return null;
    }

    final matched = _findStaffByUserId(cleanId);
    final firebaseEmail = matched != null
        ? matched.email.trim()
        : (cleanId.contains('@') ? cleanId : '');

    if (firebase.isConnected && firebaseEmail.contains('@')) {
      try {
        final fbUser = await firebase.signInWithEmail(firebaseEmail, cleanPassword);
        if (fbUser == null) {
          // Allow local/LAN verification if staff exists with a local POS password
          if (matched == null || !matched.verifySecret(cleanPassword)) {
            _recordFailedLogin();
            notifyListeners();
            return 'Invalid User ID or password. Please check your credentials.';
          }
        }
        if (matched == null) {
          await firebase.signOut();
          _recordFailedLogin();
          notifyListeners();
          return 'This account is not authorized for POS access.';
        }
        if (localSync.isSupported) {
          final hubAuth =
              await localSync.authenticateWithCredentials(cleanId, cleanPassword);
          if (hubAuth.ok && isInitialized) {
            await offlineSync.saveLanAuthToken(hubAuth.token);
          }
        }
        _resetLoginFailures();
        currentUser = matched;
        navIndex = 0;
        if (isInitialized) {
          await offlineSync.saveCurrentUser(currentUser);
          await _startAuthenticatedSync();
        }
        notifyListeners();
        return null;
      } catch (e) {
        var verifiedLocallyOrViaHub =
            matched != null && matched.verifySecret(cleanPassword);
        if (localSync.isSupported) {
          final hubAuth = await localSync.authenticateWithCredentials(
              cleanId, cleanPassword);
          if (hubAuth.reachable && hubAuth.ok) {
            verifiedLocallyOrViaHub = true;
            if (isInitialized) {
              await offlineSync.saveLanAuthToken(hubAuth.token);
            }
          }
        }
        if (verifiedLocallyOrViaHub && matched != null) {
          _resetLoginFailures();
          currentUser = matched;
          navIndex = 0;
          if (isInitialized) {
            await offlineSync.saveCurrentUser(currentUser);
            await _startAuthenticatedSync();
          }
          notifyListeners();
          return null;
        }
        _recordFailedLogin();
        notifyListeners();
        final raw = e.toString().toLowerCase();
        if (raw.contains('too-many-requests')) {
          return 'Too many failed attempts. Please wait a moment and try again.';
        }
        return 'Invalid User ID or password. Please check your credentials.';
      }
    }

    if (matched == null) {
      _recordFailedLogin();
      notifyListeners();
      return 'Invalid User ID or password. Please check your credentials.';
    }

    bool credentialVerified = matched.verifySecret(cleanPassword);
    if (localSync.isSupported) {
      final hubAuth =
          await localSync.authenticateWithCredentials(cleanId, cleanPassword);
      if (hubAuth.reachable) {
        if (!hubAuth.ok) {
          _recordFailedLogin();
          notifyListeners();
          return hubAuth.error ??
              'Invalid User ID or password. Please check your credentials.';
        }
        credentialVerified = true;
        if (isInitialized) {
          await offlineSync.saveLanAuthToken(hubAuth.token);
        }
      }
    }

    if (!credentialVerified) {
      _recordFailedLogin();
      notifyListeners();
      return 'Invalid User ID or password. Please check your credentials.';
    }

    _resetLoginFailures();
    currentUser = matched;
    navIndex = 0;
    if (isInitialized) {
      await offlineSync.saveCurrentUser(currentUser);
      await _startAuthenticatedSync();
    }
    notifyListeners();
    return null;
  }

  Future<String?> loginWithEmail(String email, String password) =>
      loginWithCredentials(userId: email, password: password);

  Future<void> logout() async {
    await _stopAuthenticatedSync();
    await localSync.logoutFromHub();
    await firebase.signOut();
    _cart.clear();
    clearOrderExtras();
    currentUser = null;
    navIndex = 0;
    if (isInitialized) {
      await offlineSync.saveLanAuthToken(null);
      await offlineSync.saveCurrentUser(null);
    }
    notifyListeners();
  }

  // Cart operations (supporting Variants, Add-ons & Kitchen Cooking Notes)
  void addToCart(
    Product product, {
    ProductVariant? variant,
    List<ProductAddon> addons = const [],
    String note = '',
  }) {
    if (!_canOrder) return;
    final incoming = CartItem(
      product: product,
      selectedVariant: variant,
      selectedAddons: List<ProductAddon>.from(addons),
      kitchenNote: note.trim(),
    );
    final key = incoming.lineKey;
    final index = _cart.indexWhere((item) => item.lineKey == key);
    if (index >= 0) {
      _cart[index].quantity++;
    } else {
      _cart.add(incoming);
    }
    notifyListeners();
  }

  void updateCartItemQuantity(String lineKey, int delta) {
    if (!_canOrder) return;
    final index = _cart.indexWhere((item) => item.lineKey == lineKey);
    if (index >= 0) {
      _cart[index].quantity += delta;
      if (_cart[index].quantity <= 0) {
        _cart.removeAt(index);
      }
      notifyListeners();
    }
  }

  void removeCartItem(String lineKey) {
    if (!_canOrder) return;
    _cart.removeWhere((item) => item.lineKey == lineKey);
    notifyListeners();
  }

  void updateQuantity(String productId, int delta) {
    if (!_canOrder) return;
    final index = _cart.indexWhere((item) => item.product.id == productId);
    if (index >= 0) {
      _cart[index].quantity += delta;
      if (_cart[index].quantity <= 0) {
        _cart.removeAt(index);
      }
      notifyListeners();
    }
  }

  void removeFromCart(String productId) {
    if (!_canOrder) return;
    _cart.removeWhere((item) => item.product.id == productId);
    notifyListeners();
  }

  void clearCart() {
    if (!isAuthenticated) return;
    _cart.clear();
    clearOrderExtras();
  }

  /// Waiter / POS sends current cart to Kitchen as a running Open Table Order.
  Future<BillOrder?> sendTableOrderToKitchen({
    String? orderSource,
  }) async {
    final source = orderSource ??
        (activeOrderType == 'Dine In' ? 'Dine-In' : activeOrderType);
    return addItemsToTableOrder(
      tableNumber: activeTable,
      items: List<CartItem>.from(_cart),
      orderSource: source,
      clearActiveCart: true,
    );
  }

  /// Appends new or forgotten dishes directly to a table's running open bill
  /// (or opens a new running bill if none exists) and sends a Kitchen KOT.
  Future<BillOrder?> addItemsToTableOrder({
    required String tableNumber,
    required List<CartItem> items,
    String orderSource = 'Dine-In',
    String guestName = '',
    String guestPhone = '',
    bool clearActiveCart = false,
  }) async {
    if (!_canOrder || items.isEmpty || _isSendingKot) return null;
    if (orderSource != 'QR Self-Order' &&
        isTableLockedByAnotherWaiter(tableNumber)) {
      final owner = waiterOwnerNameForTable(tableNumber) ?? 'another waiter';
      lastLockNotice =
          '$tableNumber is currently serving $owner\'s customer until that bill is paid.';
      notifyListeners();
      return null;
    }
    _isSendingKot = true;
    try {
      lastSyncError = null;
      final now = DateTime.now();
      final existingOpen = openOrderForTable(tableNumber);
      final orderId = existingOpen?.id ??
          'DHR-${_uuid.v4().substring(0, 5).toUpperCase()}';

      final prep = _prepareItemsDeductions(items, now);
      final addedSubtotal = items.fold<double>(
          0.0, (sum, i) => sum + (i.unitPrice * i.quantity));

      final effectiveWaiterId = existingOpen != null &&
              existingOpen.waiterId.trim().isNotEmpty
          ? existingOpen.waiterId
          : (assignedWaiterId.isNotEmpty
              ? assignedWaiterId
              : (orderSource == 'QR Self-Order'
                  ? ''
                  : (currentUser?.id ?? '')));
      final effectiveWaiterName = existingOpen != null &&
              existingOpen.waiterName.trim().isNotEmpty &&
              existingOpen.waiterName != 'Waiter' &&
              existingOpen.waiterName != 'QR Self-Order'
          ? existingOpen.waiterName
          : (assignedWaiterName.isNotEmpty
              ? assignedWaiterName
              : (orderSource == 'QR Self-Order'
                  ? 'QR Self-Order'
                  : _actorDisplayName));

      final kot = KOTTicket(
        id: 'KOT-K-${_uuid.v4().substring(0, 4).toUpperCase()}',
        orderId: orderId,
        tableNumber: tableNumber,
        destination: 'KITCHEN',
        waiterId: effectiveWaiterId,
        waiterName: effectiveWaiterName,
        orderSource: orderSource,
        items: prep.kitchenItems,
        createdAt: now,
      );

      final effName =
          guestName.trim().isNotEmpty ? guestName.trim() : customerName;
      final effPhone =
          guestPhone.trim().isNotEmpty ? guestPhone.trim() : customerPhone;

      final BillOrder targetOrder;
      if (existingOpen != null) {
        final mergedItems = List<Map<String, dynamic>>.from(
          existingOpen.items.map((e) => Map<String, dynamic>.from(e)),
        );
        for (final c in items) {
          final cMap = c.toMap();
          final matchIdx = mergedItems.indexWhere(
            (m) =>
                m['productId']?.toString() == c.product.id &&
                m['name']?.toString() == c.displayName &&
                (m['note']?.toString() ?? '') == c.kitchenNote,
          );
          if (matchIdx >= 0) {
            final prevQty =
                (mergedItems[matchIdx]['quantity'] as num?)?.toInt() ?? 1;
            mergedItems[matchIdx]['quantity'] = prevQty + c.quantity;
          } else {
            mergedItems.add(cMap);
          }
        }
        final nextSubtotal = existingOpen.subtotal + addedSubtotal;
        final extraDisc = clearActiveCart ? cartDiscountAmount : 0.0;
        final nextDiscount = existingOpen.discountAmount + extraDisc;
        final nextNet = (nextSubtotal - nextDiscount).clamp(0.0, nextSubtotal);
        final nextCgst = nextNet * 0.025;
        final nextSgst = nextNet * 0.025;
        final nextSvc = (existingOpen.serviceCharge > 0 ||
                (clearActiveCart && includeServiceCharge))
            ? nextNet * 0.05
            : 0.0;
        targetOrder = existingOpen.copyWith(
          items: mergedItems,
          orderType: clearActiveCart ? activeOrderType : existingOpen.orderType,
          paxCount: clearActiveCart ? activePaxCount : existingOpen.paxCount,
          subtotal: nextSubtotal,
          discountAmount: nextDiscount,
          discountLabel: (clearActiveCart && cartDiscountLabel.isNotEmpty)
              ? cartDiscountLabel
              : existingOpen.discountLabel,
          discountReason: (clearActiveCart && discountReason.isNotEmpty)
              ? discountReason
              : existingOpen.discountReason,
          discountScope: (clearActiveCart && discountScope != 'All')
              ? discountScope
              : existingOpen.discountScope,
          cgst: nextCgst,
          sgst: nextSgst,
          serviceCharge: nextSvc,
          total: nextNet + nextCgst + nextSgst + nextSvc,
          waiterId: effectiveWaiterId,
          waiterName: effectiveWaiterName,
          customerName:
              effName.isNotEmpty ? effName : existingOpen.customerName,
          customerPhone:
              effPhone.isNotEmpty ? effPhone : existingOpen.customerPhone,
          deliveryAddress: (clearActiveCart && deliveryAddress.isNotEmpty)
              ? deliveryAddress
              : existingOpen.deliveryAddress,
          deliveryRider: (clearActiveCart && deliveryRider.isNotEmpty)
              ? deliveryRider
              : existingOpen.deliveryRider,
          prepMinutes: clearActiveCart ? prepMinutes : existingOpen.prepMinutes,
          scheduledFor: scheduledFor ?? existingOpen.scheduledFor,
          advancePaidAmount: advancePaidAmount > 0
              ? advancePaidAmount
              : existingOpen.advancePaidAmount,
          isModified: existingOpen.isBillPrinted ? true : existingOpen.isModified,
          syncedToFirebase: firebase.isConnected,
        );
      } else {
        final disc = clearActiveCart ? cartDiscountAmount : 0.0;
        final net = (addedSubtotal - disc).clamp(0.0, addedSubtotal);
        final cgst = net * 0.025;
        final sgst = net * 0.025;
        final svc =
            (clearActiveCart && includeServiceCharge) ? net * 0.05 : 0.0;
        targetOrder = BillOrder(
          id: orderId,
          section: 'restaurant',
          tableNumber: tableNumber,
          orderType: clearActiveCart
              ? activeOrderType
              : (orderSource == 'QR Self-Order' ? 'Dine In' : 'Dine In'),
          paxCount: clearActiveCart ? activePaxCount : 2,
          items: items.map((e) => e.toMap()).toList(),
          subtotal: addedSubtotal,
          discountAmount: disc,
          discountLabel: clearActiveCart ? cartDiscountLabel : '',
          discountReason: clearActiveCart ? discountReason : '',
          discountScope: clearActiveCart ? discountScope : 'All',
          cgst: cgst,
          sgst: sgst,
          serviceCharge: svc,
          total: net + cgst + sgst + svc,
          paymentMethod: 'Open',
          splitSummary: 'Running Table',
          cashierName: 'Pending Counter',
          waiterId: effectiveWaiterId,
          waiterName: effectiveWaiterName,
          customerName: effName,
          customerPhone: effPhone,
          deliveryAddress: clearActiveCart ? deliveryAddress : '',
          deliveryRider: clearActiveCart ? deliveryRider : '',
          prepMinutes: clearActiveCart ? prepMinutes : 0,
          scheduledFor: clearActiveCart ? scheduledFor : null,
          advancePaidAmount: clearActiveCart ? advancePaidAmount : 0.0,
          loyaltyPointsRedeemed: clearActiveCart ? loyaltyPointsToRedeem : 0,
          status: 'open',
          createdAt: now,
          syncedToFirebase: firebase.isConnected,
        );
      }

      // Commit locally & clear cart IMMEDIATELY before async cloud sync so rapid taps never duplicate KOTs
      await _commitPreparedDeductions(prep);
      final existingIdx = _orders.indexWhere((o) => o.id == targetOrder.id);
      if (existingIdx >= 0) {
        _orders[existingIdx] = targetOrder;
      } else {
        _orders.insert(0, targetOrder);
      }
      _kots.insert(0, kot);

      if (clearActiveCart) {
        _cart.clear();
        clearOrderExtras();
      } else {
        notifyListeners();
      }

      final synced = await _tryCloudWrite(
        () => firebase.syncCheckout(
          order: targetOrder,
          kots: [kot],
          updatedProducts: prep.modifiedProducts,
        ),
      );
      targetOrder.syncedToFirebase = synced;

      if (isInitialized) {
        await offlineSync.saveOrder(targetOrder);
        await offlineSync.saveKOT(kot);
      }
      notifyListeners();
      return targetOrder;
    } finally {
      _isSendingKot = false;
    }
  }

  /// Staff QR Self-Order preview submission directly into Kitchen KOT + Running Table Bill.
  Future<BillOrder?> submitCustomerQROrder({
    required String tableNumber,
    required List<CartItem> items,
    String guestName = '',
    String guestPhone = '',
  }) async {
    if (!_canOrder || items.isEmpty) return null;
    final order = await addItemsToTableOrder(
      tableNumber: tableNumber,
      items: items,
      orderSource: 'QR Self-Order',
      guestName: guestName,
      guestPhone: guestPhone,
    );
    if (order != null) {
      addNotification(
        'New QR Table Order ($tableNumber)',
        'Guest placed ${items.fold<int>(0, (s, i) => s + i.quantity)} item(s) via Table QR.',
        'qr_order',
      );
    }
    return order;
  }

  /// Write-only drop-box submission for unauthenticated dining guests scanning a Table QR.
  /// Cannot read or modify any POS bills, staff credentials, or financial state.
  Future<String?> submitGuestQrOrder({
    required String tableNumber,
    required List<CartItem> items,
    String guestName = '',
    String guestPhone = '',
  }) async {
    final cleanTable = tableNumber.trim();
    final cleanPhone = guestPhone.trim();
    if (!restaurantTables.contains(cleanTable) ||
        items.isEmpty ||
        !isValidOptionalPhone(cleanPhone)) {
      return null;
    }

    final qrId = 'QR-${_uuid.v4().substring(0, 6).toUpperCase()}';
    final subtotal = items.fold<double>(
      0.0,
      (sum, i) => sum + (i.unitPrice * i.quantity),
    );
    if (subtotal <= 0) return null;

    final payload = {
      'id': qrId,
      'tableNumber': cleanTable,
      'items': items.map((e) => e.toMap()).toList(),
      'subtotal': subtotal,
      'guestName': guestName.trim(),
      'guestPhone': cleanPhone,
      'createdAt': DateTime.now().toIso8601String(),
      'status': 'pending_qr',
    };

    var delivered = false;
    if (firebase.isConnected) {
      try {
        if (await firebase.submitGuestQrOrder(payload)) {
          delivered = true;
        }
      } catch (e) {
        debugPrint('QR Firestore submit warning: $e');
      }
    }
    if (localSync.isSupported) {
      if (await localSync.submitGuestQrOrder(payload)) {
        delivered = true;
      }
    }
    if (!firebase.isConnected && !localSync.isSupported) {
      delivered = true;
    }
    return delivered ? qrId : null;
  }

  /// Settles an open running table order at the Billing Counter / Admin.
  Future<BillOrder?> settleOpenOrder(
    String orderId, {
    required String paymentMethod,
    String splitSummary = 'Full Bill',
    Map<String, double>? paymentBreakdown,
    bool isDue = false,
    bool isComplimentary = false,
    String complimentaryReason = '',
    double extraDiscountAmount = 0.0,
    String extraDiscountLabel = '',
    String extraDiscountReason = '',
    String? overrideCustomerName,
    String? overrideCustomerPhone,
    int redeemPoints = 0,
  }) async {
    if (!_canSettle) return null;
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx < 0) return null;

    final current = _orders[idx];
    final cPhone =
        (overrideCustomerPhone ?? current.customerPhone).trim();
    final cName = (overrideCustomerName ?? current.customerName).trim();
    if (isDue && (cName.isEmpty || cPhone.isEmpty)) return null;

    final totalDiscount = isComplimentary
        ? current.subtotal
        : (current.discountAmount + extraDiscountAmount + redeemPoints)
            .clamp(0.0, current.subtotal);
    final netTaxable = isComplimentary
        ? 0.0
        : (current.subtotal - totalDiscount).clamp(0.0, current.subtotal);
    final nextCgst = netTaxable * 0.025;
    final nextSgst = netTaxable * 0.025;
    final nextSvc = (!isComplimentary && current.serviceCharge > 0)
        ? netTaxable * 0.05
        : 0.0;
    final nextTotal =
        isComplimentary ? 0.0 : netTaxable + nextCgst + nextSgst + nextSvc;

    final pointsEarned = (!isDue && !isComplimentary && cPhone.isNotEmpty)
        ? (nextTotal / 100).floor()
        : 0;
    final effectiveBreakdown = paymentBreakdown ??
        (isComplimentary
            ? const <String, double>{}
            : {paymentMethod: nextTotal});
    final effectiveDue = isDue
        ? (nextTotal - current.advancePaidAmount).clamp(0.0, nextTotal)
        : 0.0;

    final settled = current.copyWith(
      discountAmount: totalDiscount,
      discountLabel: isComplimentary
          ? 'Complimentary'
          : (extraDiscountLabel.isNotEmpty
              ? extraDiscountLabel
              : current.discountLabel),
      discountReason: isComplimentary && complimentaryReason.isNotEmpty
          ? complimentaryReason.trim()
          : (extraDiscountReason.isNotEmpty
              ? extraDiscountReason.trim()
              : current.discountReason),
      cgst: nextCgst,
      sgst: nextSgst,
      serviceCharge: nextSvc,
      total: nextTotal,
      status: isDue ? 'due' : 'paid',
      paymentMethod: isComplimentary
          ? 'Complimentary'
          : (isDue ? 'Due' : paymentMethod),
      splitSummary: isComplimentary
          ? (complimentaryReason.trim().isNotEmpty
              ? 'Complimentary: ${complimentaryReason.trim()}'
              : 'Complimentary (Waived Off)')
          : (isDue ? 'Credit / Pay Later' : splitSummary),
      paymentBreakdown: effectiveBreakdown,
      dueAmount: effectiveDue,
      isComplimentary: isComplimentary,
      cashierName: _actorDisplayName,
      customerName: cName,
      customerPhone: cPhone,
      loyaltyPointsRedeemed: current.loyaltyPointsRedeemed + redeemPoints,
      loyaltyPointsEarned: pointsEarned,
      settledAt: DateTime.now(),
      syncedToFirebase: firebase.isConnected,
    );

    final synced = await _tryCloudWrite(() => firebase.syncOrder(settled));
    settled.syncedToFirebase = synced;

    _orders[idx] = settled;
    if (cPhone.isNotEmpty && !isDue && !isComplimentary) {
      await _recordCustomerVisit(
        name: cName.isEmpty ? 'Guest' : cName,
        phone: cPhone,
        spent: nextTotal,
        redeemed: settled.loyaltyPointsRedeemed,
        earned: pointsEarned,
      );
    }
    if (isInitialized) {
      await offlineSync.saveOrder(settled);
    }
    notifyListeners();
    return settled;
  }

  Future<BillOrder?> processCheckout({
    required String paymentMethod,
    String splitSummary = 'Full Bill',
    Map<String, double>? paymentBreakdown,
    bool isDue = false,
    bool isComplimentary = false,
    String complimentaryReason = '',
  }) async {
    if (!_canSettle || _cart.isEmpty) return null;
    if (isDue &&
        (customerName.trim().isEmpty || customerPhone.trim().isEmpty)) {
      return null;
    }

    lastSyncError = null;
    final orderId = 'DHR-${_uuid.v4().substring(0, 5).toUpperCase()}';
    final now = DateTime.now();

    final prep = _prepareCartDeductions(now);
    final tableUsed = activeTable;
    final effWaiterId = assignedWaiterId.isNotEmpty
        ? assignedWaiterId
        : (currentUser?.id ?? '');
    final effWaiterName = assignedWaiterName.isNotEmpty
        ? assignedWaiterName
        : _actorDisplayName;

    final List<KOTTicket> generatedKots = [
      KOTTicket(
        id: 'KOT-K-${_uuid.v4().substring(0, 4).toUpperCase()}',
        orderId: orderId,
        tableNumber: tableUsed,
        destination: 'KITCHEN',
        waiterId: effWaiterId,
        waiterName: effWaiterName,
        orderSource: activeOrderType == 'Dine In'
            ? (tableUsed.toLowerCase().contains('takeaway')
                ? 'Takeaway'
                : 'Dine-In')
            : activeOrderType,
        items: prep.kitchenItems,
        createdAt: now,
      ),
    ];

    final grandTotal = isComplimentary ? 0.0 : cartGrandTotal;
    final pointsEarned = (!isDue && !isComplimentary && customerPhone.isNotEmpty)
        ? (grandTotal / 100).floor()
        : 0;
    final effectiveBreakdown = paymentBreakdown ??
        (isComplimentary ? const <String, double>{} : {paymentMethod: grandTotal});
    final effectiveDue = isDue
        ? (grandTotal - advancePaidAmount).clamp(0.0, grandTotal)
        : 0.0;

    final order = BillOrder(
      id: orderId,
      section: 'restaurant',
      tableNumber: tableUsed,
      orderType: activeOrderType,
      paxCount: activePaxCount,
      items: _cart.map((e) => e.toMap()).toList(),
      subtotal: cartSubtotal,
      discountAmount: isComplimentary ? cartSubtotal : cartDiscountAmount,
      discountLabel: isComplimentary ? 'Complimentary' : cartDiscountLabel,
      discountReason: isComplimentary && complimentaryReason.isNotEmpty
          ? complimentaryReason.trim()
          : discountReason,
      discountScope: discountScope,
      cgst: isComplimentary ? 0.0 : cartCGST,
      sgst: isComplimentary ? 0.0 : cartSGST,
      serviceCharge: isComplimentary ? 0.0 : cartServiceCharge,
      total: grandTotal,
      paymentMethod: isComplimentary
          ? 'Complimentary'
          : (isDue ? 'Due' : paymentMethod),
      splitSummary: isComplimentary
          ? (complimentaryReason.trim().isNotEmpty
              ? 'Complimentary: ${complimentaryReason.trim()}'
              : 'Complimentary (Waived Off)')
          : (isDue ? 'Credit / Pay Later' : splitSummary),
      paymentBreakdown: effectiveBreakdown,
      dueAmount: effectiveDue,
      isComplimentary: isComplimentary,
      cashierName: _actorDisplayName,
      waiterId: effWaiterId,
      waiterName: effWaiterName,
      customerName: customerName,
      customerPhone: customerPhone,
      deliveryAddress: deliveryAddress,
      deliveryRider: deliveryRider,
      prepMinutes: prepMinutes,
      scheduledFor: scheduledFor,
      advancePaidAmount: advancePaidAmount,
      loyaltyPointsRedeemed: loyaltyPointsToRedeem,
      loyaltyPointsEarned: pointsEarned,
      status: isDue ? 'due' : 'paid',
      createdAt: now,
      settledAt: now,
      syncedToFirebase: firebase.isConnected,
    );

    final synced = await _tryCloudWrite(
      () => firebase.syncCheckout(
        order: order,
        kots: generatedKots,
        updatedProducts: prep.modifiedProducts,
      ),
    );
    order.syncedToFirebase = synced;

    await _commitPreparedDeductions(prep);
    if (isInitialized) {
      await offlineSync.saveOrder(order);
    }
    _orders.insert(0, order);

    for (final k in generatedKots) {
      if (isInitialized) await offlineSync.saveKOT(k);
      _kots.insert(0, k);
    }

    if (customerPhone.isNotEmpty && !isDue && !isComplimentary) {
      await _recordCustomerVisit(
        name: customerName.isEmpty ? 'Guest' : customerName,
        phone: customerPhone,
        spent: grandTotal,
        redeemed: loyaltyPointsToRedeem,
        earned: pointsEarned,
      );
    }

    _cart.clear();
    clearOrderExtras();
    notifyListeners();
    return order;
  }

  Future<BillOrder?> collectDuePayment(
    String orderId, {
    required String paymentMethod,
    Map<String, double>? paymentBreakdown,
  }) async {
    if (!_canSettle) return null;
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx < 0) return null;
    final current = _orders[idx];
    if (!current.isDue) return null;

    final settled = current.copyWith(
      status: 'paid',
      dueAmount: 0.0,
      paymentMethod: paymentMethod,
      splitSummary: 'Due Collected ($paymentMethod)',
      paymentBreakdown: paymentBreakdown ?? {paymentMethod: current.total},
      cashierName: _actorDisplayName,
      settledAt: DateTime.now(),
      syncedToFirebase: firebase.isConnected,
    );
    final synced = await _tryCloudWrite(() => firebase.syncOrder(settled));
    settled.syncedToFirebase = synced;
    _orders[idx] = settled;
    if (settled.customerPhone.isNotEmpty) {
      await _recordCustomerVisit(
        name: settled.customerName.isEmpty ? 'Guest' : settled.customerName,
        phone: settled.customerPhone,
        spent: settled.total,
        redeemed: 0,
        earned: (settled.total / 100).floor(),
      );
    }
    if (isInitialized) await offlineSync.saveOrder(settled);
    notifyListeners();
    return settled;
  }

  Future<BillOrder?> processSalesReturn(
    String orderId, {
    required String reason,
    double? refundAmount,
  }) async {
    if (!_canSettle) return null;
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) return null;
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx < 0) return null;
    final current = _orders[idx];
    if (current.isReturned || current.isOpen) return null;

    final rawRefund = refundAmount ?? current.total;
    if (!rawRefund.isFinite || rawRefund <= 0) return null;
    final refund = rawRefund.clamp(0.0, current.total);

    // Restore stock for returned order items once
    final alreadyRestored =
        Map<String, int>.from(_restoredQtyByOrderId[orderId] ?? const {});
    final toRestore = <({String productId, String name, int qty})>[];
    for (final m in current.items) {
      final pid = (m['productId'] ?? '').toString();
      final name = (m['baseName'] ?? m['name'] ?? '').toString();
      final totalQty = (m['quantity'] as num?)?.toInt() ?? 1;
      final key = _stockItemKey(pid, name);
      final prev = alreadyRestored[key] ?? 0;
      final remaining = totalQty - prev;
      if (remaining > 0) {
        toRestore.add((productId: pid, name: name, qty: remaining));
        alreadyRestored[key] = prev + remaining;
      }
    }
    _restoredQtyByOrderId[orderId] = alreadyRestored;
    if (toRestore.isNotEmpty) {
      await _restoreStockForLineItems(toRestore);
    }

    // Clear linked KOTs & any Food Preparing/Ready banner for this order
    final linkedKots = _kots.where((k) => k.orderId == orderId).toList();
    for (final lk in linkedKots) {
      _deletedKotIds.add(lk.id);
      if (isInitialized) await offlineSync.deleteKOT(lk.id);
    }
    _kots = _kots.where((k) => k.orderId != orderId).toList();
    await _clearFoodAlertsForOrder(
      tableNumber: current.tableNumber,
      kotIds: linkedKots.map((k) => k.id),
    );

    final returned = current.copyWith(
      status: 'returned',
      returnReason: cleanReason,
      refundAmount: refund,
      dueAmount: 0.0,
      cashierName: _actorDisplayName,
      settledAt: DateTime.now(),
      syncedToFirebase: firebase.isConnected,
    );
    await _tryCloudWrite(() => firebase.syncOrder(returned));
    _orders[idx] = returned;
    if (isInitialized) await offlineSync.saveOrder(returned);
    addNotification(
      'Sales Return: ${current.id}',
      'Refunded ₹${refund.toStringAsFixed(0)} for ${current.tableNumber}. Reason: $cleanReason',
      'low_stock',
      tableNumber: current.tableNumber,
    );
    notifyListeners();
    return returned;
  }

  Future<bool> markBillPrinted(String orderId) async {
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx < 0) return false;
    final current = _orders[idx];
    final updated = current.copyWith(
      isBillPrinted: true,
      billPrintCount: current.billPrintCount + 1,
    );
    _orders[idx] = updated;
    if (isInitialized) await offlineSync.saveOrder(updated);
    await _tryCloudWrite(() => firebase.syncOrder(updated));
    notifyListeners();
    return true;
  }

  ({
    List<KOTItem> kitchenItems,
    List<Product> updatedProducts,
    List<Product> modifiedProducts,
    List<RawIngredient> updatedIngredients,
    List<AppNotification> alerts,
  }) _prepareCartDeductions(DateTime now) =>
      _prepareItemsDeductions(_cart, now);

  ({
    List<KOTItem> kitchenItems,
    List<Product> updatedProducts,
    List<Product> modifiedProducts,
    List<RawIngredient> updatedIngredients,
    List<AppNotification> alerts,
  }) _prepareItemsDeductions(List<CartItem> sourceItems, DateTime now) {
    final List<KOTItem> kitchenItems = [];
    final List<Product> updatedProductsList = List<Product>.from(_products);
    final List<Product> modifiedProducts = [];
    final List<RawIngredient> updatedRawList =
        List<RawIngredient>.from(_rawIngredients);
    final List<AppNotification> pendingAlerts = [];

    for (final item in sourceItems) {
      final idx =
          updatedProductsList.indexWhere((p) => p.id == item.product.id);
      if (idx >= 0) {
        final prod = updatedProductsList[idx];
        final deduction = item.quantity * prod.deductionPerUnit;
        final nextStock = (prod.stockLeft - deduction).clamp(0, 999999);
        final updated = prod.copyWith(
          stockLeft: nextStock,
          totalSoldUnits: prod.totalSoldUnits + item.quantity,
        );
        updatedProductsList[idx] = updated;
        modifiedProducts.add(updated);

        if (updated.isLowStock) {
          pendingAlerts.add(
            AppNotification(
              id: _uuid.v4(),
              title: 'Low Kitchen Stock: ${updated.name}',
              body:
                  'Remaining: ${updated.stockLeft} ${updated.unit} (${(updated.stockRatio * 100).toStringAsFixed(0)}%).',
              type: 'low_stock',
              createdAt: now,
            ),
          );
        }

        // Deduct mapped raw kitchen ingredients via recipe
        for (final r in prod.recipe) {
          final rIdx =
              updatedRawList.indexWhere((ing) => ing.id == r.ingredientId);
          if (rIdx >= 0) {
            final ing = updatedRawList[rIdx];
            final used = r.quantityPerServing * item.quantity;
            final nextIngStock =
                (ing.stockLeft - used).clamp(0.0, double.infinity);
            final nextIng = ing.copyWith(stockLeft: nextIngStock);
            updatedRawList[rIdx] = nextIng;
            if (nextIng.isLow) {
              pendingAlerts.add(
                AppNotification(
                  id: _uuid.v4(),
                  title: 'Low Raw Ingredient: ${nextIng.name}',
                  body:
                      'Remaining: ${nextIng.stockLeft.toStringAsFixed(2)} ${nextIng.unit} (Reorder level: ${nextIng.reorderLevel} ${nextIng.unit}).',
                  type: 'low_stock',
                  createdAt: now,
                ),
              );
            }
          }
        }
      }

      kitchenItems.add(
        KOTItem(
          name: item.displayName,
          quantity: item.quantity,
          unitNote: '${item.quantity}x',
          cookingNote: item.kitchenNote,
        ),
      );
    }

    return (
      kitchenItems: kitchenItems,
      updatedProducts: updatedProductsList,
      modifiedProducts: modifiedProducts,
      updatedIngredients: updatedRawList,
      alerts: pendingAlerts,
    );
  }

  Future<void> _commitPreparedDeductions(
    ({
      List<KOTItem> kitchenItems,
      List<Product> updatedProducts,
      List<Product> modifiedProducts,
      List<RawIngredient> updatedIngredients,
      List<AppNotification> alerts,
    }) prep,
  ) async {
    _products = prep.updatedProducts;
    _rawIngredients = prep.updatedIngredients;
    if (isInitialized) {
      await offlineSync.saveProducts(_products);
      await offlineSync.saveRawIngredients(_rawIngredients);
    }
    for (final alert in prep.alerts) {
      _notifications.insert(0, alert);
      if (isInitialized) await offlineSync.saveNotification(alert);
    }
  }

  Future<void> _recordCustomerVisit({
    required String name,
    required String phone,
    required double spent,
    required int redeemed,
    required int earned,
  }) async {
    final cleanPhone = phone.trim();
    if (!isValidOptionalPhone(cleanPhone) || cleanPhone.isEmpty) return;
    final cleanName = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    final now = DateTime.now();
    final idx = _customers.indexWhere((c) => c.phone == cleanPhone);
    if (idx >= 0) {
      final prev = _customers[idx];
      final nextPoints = (prev.loyaltyPoints - redeemed + earned).clamp(0, 999999);
      _customers[idx] = prev.copyWith(
        name: cleanName.isNotEmpty ? cleanName : prev.name,
        visits: prev.visits + 1,
        totalSpent: prev.totalSpent + spent,
        loyaltyPoints: nextPoints,
        lastVisit: now,
      );
    } else {
      _customers.insert(
        0,
        CustomerProfile(
          id: 'CUS-${_uuid.v4().substring(0, 5).toUpperCase()}',
          name: cleanName.isEmpty ? 'Guest' : cleanName,
          phone: cleanPhone,
          visits: 1,
          totalSpent: spent,
          loyaltyPoints: earned,
          lastVisit: now,
        ),
      );
    }
    if (isInitialized) await offlineSync.saveCustomers(_customers);
  }

  // ==================== TABLE TRANSFER & MERGE ====================

  Future<bool> transferTableOrder(String fromTable, String toTable) async {
    if (!_canOrder || fromTable == toTable) return false;
    final fromOrder = openOrderForTable(fromTable);
    if (fromOrder == null) return false;

    final targetOrder = openOrderForTable(toTable);
    if (targetOrder != null) {
      return mergeTableOrders(fromTable, toTable);
    }

    final idx = _orders.indexWhere((o) => o.id == fromOrder.id);
    if (idx >= 0) {
      _orders[idx] = _orders[idx].copyWith(tableNumber: toTable);
      if (isInitialized) await offlineSync.saveOrder(_orders[idx]);
    }
    for (int i = 0; i < _kots.length; i++) {
      if (_kots[i].orderId == fromOrder.id) {
        _kots[i] = _kots[i].copyWith(tableNumber: toTable);
        if (isInitialized) await offlineSync.saveKOT(_kots[i]);
      }
    }
    if (activeTable == fromTable) {
      activeTable = toTable;
    }
    notifyListeners();
    return true;
  }

  Future<bool> mergeTableOrders(String sourceTable, String targetTable) async {
    if (!_canOrder || sourceTable == targetTable) return false;
    final srcOrder = openOrderForTable(sourceTable);
    final dstOrder = openOrderForTable(targetTable);
    if (srcOrder == null || dstOrder == null) return false;

    final mergedItems = List<Map<String, dynamic>>.from(
      dstOrder.items.map((e) => Map<String, dynamic>.from(e)),
    );
    for (final srcItem in srcOrder.items) {
      final mIdx = mergedItems.indexWhere(
        (m) =>
            m['productId']?.toString() == srcItem['productId']?.toString() &&
            m['name']?.toString() == srcItem['name']?.toString() &&
            (m['note']?.toString() ?? '') == (srcItem['note']?.toString() ?? ''),
      );
      if (mIdx >= 0) {
        final prevQ = (mergedItems[mIdx]['quantity'] as num?)?.toInt() ?? 1;
        final addQ = (srcItem['quantity'] as num?)?.toInt() ?? 1;
        mergedItems[mIdx]['quantity'] = prevQ + addQ;
      } else {
        mergedItems.add(Map<String, dynamic>.from(srcItem));
      }
    }

    final nextSub = dstOrder.subtotal + srcOrder.subtotal;
    final nextDisc = dstOrder.discountAmount + srcOrder.discountAmount;
    final nextNet = (nextSub - nextDisc).clamp(0.0, nextSub);
    final nextCgst = nextNet * 0.025;
    final nextSgst = nextNet * 0.025;
    final nextSvc = (dstOrder.serviceCharge > 0 || srcOrder.serviceCharge > 0)
        ? nextNet * 0.05
        : 0.0;

    final dstIdx = _orders.indexWhere((o) => o.id == dstOrder.id);
    if (dstIdx >= 0) {
      _orders[dstIdx] = dstOrder.copyWith(
        items: mergedItems,
        subtotal: nextSub,
        discountAmount: nextDisc,
        cgst: nextCgst,
        sgst: nextSgst,
        serviceCharge: nextSvc,
        total: nextNet + nextCgst + nextSgst + nextSvc,
      );
      if (isInitialized) await offlineSync.saveOrder(_orders[dstIdx]);
    }

    // Re-link source KOTs to target table & remove source open order
    for (int i = 0; i < _kots.length; i++) {
      if (_kots[i].orderId == srcOrder.id) {
        _kots[i] = _kots[i].copyWith(tableNumber: targetTable);
        if (isInitialized) await offlineSync.saveKOT(_kots[i]);
      }
    }
    _orders = _orders.where((o) => o.id != srcOrder.id).toList();
    if (isInitialized) await offlineSync.deleteOrder(srcOrder.id);
    if (activeTable == sourceTable) activeTable = targetTable;
    notifyListeners();
    return true;
  }

  Future<bool> advanceKOTStatus(String kotId) async {
    if (!_canAdvanceKot) return false;
    final idx = _kots.indexWhere((k) => k.id == kotId);
    if (idx < 0) return false;
    final kot = _kots[idx];
    final next = kot.status.next;
    if (next == null) return false;

    await _tryCloudWrite(() => firebase.syncKOTStatus(kotId, next));

    _kots[idx].status = next;
    if (isInitialized) await offlineSync.saveKOT(_kots[idx]);

    final linkedOrder =
        _orders.where((o) => o.id == kot.orderId).firstOrNull;
    final targetWaiterId = kot.waiterId.isNotEmpty
        ? kot.waiterId
        : (linkedOrder?.waiterId ?? '');

    if (next == KOTStatus.preparing) {
      final summary =
          kot.items.map((i) => '${i.quantity}x ${i.name}').take(3).join(', ');
      addNotification(
        'Food Preparing • ${kot.tableNumber}',
        'Kitchen started $summary for ${kot.tableNumber}.',
        'kot_preparing',
        targetUserId: targetWaiterId,
        tableNumber: kot.tableNumber,
      );
    } else if (next == KOTStatus.ready) {
      final qtyCount = kot.items.fold<int>(0, (s, i) => s + i.quantity);
      addNotification(
        'Food Ready to Serve • ${kot.tableNumber}',
        '${kot.tableNumber} ticket ${kot.id} ($qtyCount items) is ready at kitchen pass!',
        'kot_ready',
        targetUserId: targetWaiterId,
        tableNumber: kot.tableNumber,
      );
    }

    notifyListeners();
    return true;
  }

  Future<bool> restockProduct(String productId, int amount) async {
    if (!_canManageInv) return false;
    final idx = _products.indexWhere((p) => p.id == productId);
    if (idx < 0 || amount <= 0) return false;

    final current = _products[idx];
    final nextStock = current.stockLeft + amount;
    final updated = current.copyWith(
      stockLeft: nextStock,
      maxStock: nextStock > current.maxStock ? nextStock : current.maxStock,
    );

    await _tryCloudWrite(() => firebase.syncRestock(updated));

    _products[idx] = updated;
    if (isInitialized) await offlineSync.saveProducts(_products);
    notifyListeners();
    return true;
  }

  // ==================== ADMIN CATALOG, VARIANT, ADDON & RECIPE CRUD ====================

  Future<Product?> addDish({
    required String name,
    required double price,
    required String category,
    required bool isVeg,
    required int stockLeft,
    required int maxStock,
    String unit = 'pcs',
    int deductionPerUnit = 1,
    String? imageUrl,
    String shortCode = '',
    bool isFavorite = false,
    List<ProductVariant> variants = const [],
    List<ProductAddon> addons = const [],
    List<RecipeIngredientUsage> recipe = const [],
  }) async {
    if (!isAdmin) return null;
    final cleanName = name.trim();
    final cleanCategory = category.trim();
    if (cleanName.isEmpty || cleanCategory.isEmpty || !price.isFinite || price <= 0) {
      return null;
    }

    if (!restaurantCategories.contains(cleanCategory)) {
      restaurantCategories = [...restaurantCategories, cleanCategory];
      await _persistConfig();
    }

    final nextProduct = Product(
      id: 'D-${_uuid.v4().substring(0, 6).toUpperCase()}',
      name: cleanName,
      price: price,
      category: cleanCategory,
      isVeg: isVeg,
      stockLeft: stockLeft,
      maxStock: maxStock < stockLeft ? stockLeft : maxStock,
      unit: unit.trim().isEmpty ? 'pcs' : unit.trim(),
      deductionPerUnit: deductionPerUnit < 1 ? 1 : deductionPerUnit,
      imageUrl: _sanitizeImageUrl(imageUrl),
      shortCode: shortCode.trim(),
      isFavorite: isFavorite,
      variants: variants,
      addons: addons,
      recipe: recipe,
    );

    await _tryCloudWrite(() => firebase.syncProduct(nextProduct));

    _products = [nextProduct, ..._products];
    if (isInitialized) {
      await offlineSync.saveProducts(_products);
      await offlineSync.markMenuSeeded();
    }
    notifyListeners();
    return nextProduct;
  }

  Future<bool> updateDish({
    required String productId,
    required String name,
    required double price,
    required String category,
    required bool isVeg,
    required int stockLeft,
    required int maxStock,
    String? unit,
    String? imageUrl,
    String? shortCode,
    bool? isFavorite,
    List<ProductVariant>? variants,
    List<ProductAddon>? addons,
    List<RecipeIngredientUsage>? recipe,
  }) async {
    if (!isAdmin) return false;
    final idx = _products.indexWhere((p) => p.id == productId);
    if (idx < 0) return false;

    final cleanName = name.trim();
    final cleanCategory = category.trim();
    if (cleanName.isEmpty || cleanCategory.isEmpty || !price.isFinite || price <= 0) {
      return false;
    }

    if (!restaurantCategories.contains(cleanCategory)) {
      restaurantCategories = [...restaurantCategories, cleanCategory];
      await _persistConfig();
    }

    final current = _products[idx];
    final cleanImageUrl = _sanitizeImageUrl(imageUrl);
    final updated = current.copyWith(
      name: cleanName,
      price: price,
      category: cleanCategory,
      isVeg: isVeg,
      stockLeft: stockLeft < 0 ? 0 : stockLeft,
      maxStock: maxStock < stockLeft ? stockLeft : maxStock,
      unit: (unit != null && unit.trim().isNotEmpty) ? unit.trim() : current.unit,
      imageUrl: cleanImageUrl,
      clearImageUrl: cleanImageUrl == null,
      shortCode: shortCode != null ? shortCode.trim() : current.shortCode,
      isFavorite: isFavorite ?? current.isFavorite,
      variants: variants,
      addons: addons,
      recipe: recipe,
    );

    await _tryCloudWrite(() => firebase.syncProduct(updated));

    _products[idx] = updated;
    for (int i = 0; i < _cart.length; i++) {
      if (_cart[i].product.id == productId) {
        _cart[i] = CartItem(
          product: updated,
          selectedVariant: _cart[i].selectedVariant,
          selectedAddons: _cart[i].selectedAddons,
          kitchenNote: _cart[i].kitchenNote,
          quantity: _cart[i].quantity,
        );
      }
    }
    if (isInitialized) {
      await offlineSync.saveProducts(_products);
    }
    notifyListeners();
    return true;
  }

  Future<bool> deleteDish(String productId) async {
    if (!isAdmin) return false;
    final exists = _products.any((p) => p.id == productId);
    if (!exists) return false;

    await _tryCloudWrite(() => firebase.deleteProduct(productId));

    _products = _products.where((p) => p.id != productId).toList();
    _cart.removeWhere((item) => item.product.id == productId);
    if (isInitialized) {
      await offlineSync.saveProducts(_products);
    }
    notifyListeners();
    return true;
  }

  Future<bool> addTable(String tableName, {String area = 'Main Hall'}) async {
    if (!isAdmin) return false;
    final clean = tableName.trim();
    if (clean.isEmpty) return false;
    if (restaurantTables.any((t) => t.toLowerCase() == clean.toLowerCase())) {
      return false;
    }

    restaurantTables = [...restaurantTables, clean];
    tableAreas = {
      ...tableAreas,
      clean: area.trim().isEmpty ? 'Main Hall' : area.trim(),
    };
    activeTable = clean;
    await _persistConfig();
    notifyListeners();
    return true;
  }

  Future<bool> setTableArea(String tableName, String area) async {
    if (!isAdmin) return false;
    if (!restaurantTables.contains(tableName)) return false;
    final cleanArea = area.trim().isEmpty ? 'Main Hall' : area.trim();
    tableAreas = {...tableAreas, tableName: cleanArea};
    await _persistConfig();
    notifyListeners();
    return true;
  }

  Future<bool> renameTable(String oldName, String newName) async {
    if (!isAdmin) return false;
    final clean = newName.trim();
    if (clean.isEmpty || oldName == clean) return false;
    final idx = restaurantTables.indexOf(oldName);
    if (idx < 0) return false;
    if (restaurantTables.any((t) => t.toLowerCase() == clean.toLowerCase())) {
      return false;
    }

    final updated = List<String>.from(restaurantTables);
    updated[idx] = clean;
    restaurantTables = updated;
    if (activeTable == oldName) {
      activeTable = clean;
    }

    for (int i = 0; i < _orders.length; i++) {
      if (_orders[i].tableNumber == oldName) {
        _orders[i] = _orders[i].copyWith(tableNumber: clean);
        if (isInitialized) await offlineSync.saveOrder(_orders[i]);
      }
    }
    for (int i = 0; i < _kots.length; i++) {
      if (_kots[i].tableNumber == oldName) {
        _kots[i] = _kots[i].copyWith(tableNumber: clean);
        if (isInitialized) await offlineSync.saveKOT(_kots[i]);
      }
    }

    await _persistConfig();
    notifyListeners();
    return true;
  }

  Future<bool> removeTable(String tableName) async {
    if (!isAdmin || restaurantTables.length <= 1) return false;
    restaurantTables = restaurantTables.where((t) => t != tableName).toList();
    if (activeTable == tableName) {
      activeTable = restaurantTables.first;
    }
    await _persistConfig();
    notifyListeners();
    return true;
  }

  Future<bool> addCategory(String categoryName) async {
    if (!isAdmin) return false;
    final clean = categoryName.trim();
    if (clean.isEmpty) return false;
    if (restaurantCategories
        .any((c) => c.toLowerCase() == clean.toLowerCase())) {
      return false;
    }

    restaurantCategories = [...restaurantCategories, clean];
    await _persistConfig();
    notifyListeners();
    return true;
  }

  Future<bool> renameCategory(String oldName, String newName) async {
    if (!isAdmin || oldName == 'All') return false;
    final clean = newName.trim();
    if (clean.isEmpty || clean == 'All' || oldName == clean) return false;
    final idx = restaurantCategories.indexOf(oldName);
    if (idx < 0) return false;
    if (restaurantCategories
        .any((c) => c.toLowerCase() == clean.toLowerCase())) {
      return false;
    }

    final updatedCats = List<String>.from(restaurantCategories);
    updatedCats[idx] = clean;
    restaurantCategories = updatedCats;
    if (_selectedCategory == oldName) {
      _selectedCategory = clean;
    }

    for (int i = 0; i < _products.length; i++) {
      if (_products[i].category == oldName) {
        _products[i] = _products[i].copyWith(category: clean);
      }
    }
    if (isInitialized) await offlineSync.saveProducts(_products);
    await _persistConfig();
    notifyListeners();
    return true;
  }

  Future<bool> deleteCategory(String categoryName) async {
    if (!isAdmin || categoryName == 'All') return false;
    final remaining = restaurantCategories
        .where((c) => c != 'All' && c != categoryName)
        .toList();
    if (remaining.isEmpty) return false;

    final fallbackCat = remaining.first;
    restaurantCategories = ['All', ...remaining];
    if (_selectedCategory == categoryName) {
      _selectedCategory = 'All';
    }

    for (int i = 0; i < _products.length; i++) {
      if (_products[i].category == categoryName) {
        _products[i] = _products[i].copyWith(category: fallbackCat);
      }
    }
    if (isInitialized) await offlineSync.saveProducts(_products);
    await _persistConfig();
    notifyListeners();
    return true;
  }

  // ==================== RAW INGREDIENTS, VENDORS & PURCHASE ORDERS ====================

  Future<bool> addRawIngredient({
    required String name,
    required double stockLeft,
    required double reorderLevel,
    required String unit,
    double costPerUnit = 0.0,
  }) async {
    if (!isAdmin) return false;
    if (name.trim().isEmpty ||
        !stockLeft.isFinite ||
        stockLeft < 0 ||
        !reorderLevel.isFinite ||
        reorderLevel < 0 ||
        !costPerUnit.isFinite ||
        costPerUnit < 0) {
      return false;
    }
    final ing = RawIngredient(
      id: 'ing_${_uuid.v4().substring(0, 6).toLowerCase()}',
      name: name.trim(),
      stockLeft: stockLeft,
      reorderLevel: reorderLevel,
      unit: unit.trim().isEmpty ? 'kg' : unit.trim(),
      costPerUnit: costPerUnit,
    );
    _rawIngredients = [..._rawIngredients, ing];
    if (isInitialized) await offlineSync.saveRawIngredients(_rawIngredients);
    notifyListeners();
    return true;
  }

  Future<bool> updateRawIngredient(RawIngredient updated) async {
    if (!isAdmin) return false;
    if (updated.name.trim().isEmpty ||
        updated.stockLeft < 0 ||
        updated.reorderLevel < 0 ||
        updated.costPerUnit < 0) {
      return false;
    }
    final idx = _rawIngredients.indexWhere((r) => r.id == updated.id);
    if (idx < 0) return false;
    final next = List<RawIngredient>.from(_rawIngredients);
    next[idx] = updated;
    _rawIngredients = next;
    if (isInitialized) await offlineSync.saveRawIngredients(_rawIngredients);
    notifyListeners();
    return true;
  }

  Future<bool> deleteRawIngredient(String id) async {
    if (!isAdmin) return false;
    _rawIngredients = _rawIngredients.where((r) => r.id != id).toList();
    if (isInitialized) await offlineSync.saveRawIngredients(_rawIngredients);
    notifyListeners();
    return true;
  }

  Future<bool> addVendor({
    required String name,
    required String phone,
    String gstin = '',
    String category = 'Kitchen Supplies',
  }) async {
    if (!isAdmin ||
        name.trim().isEmpty ||
        phone.trim().isEmpty ||
        !isValidOptionalPhone(phone)) {
      return false;
    }
    _vendors = [
      ..._vendors,
      Vendor(
        id: 'V-${_uuid.v4().substring(0, 4).toUpperCase()}',
        name: name.trim(),
        phone: phone.trim(),
        gstin: gstin.trim(),
        category: category.trim(),
      ),
    ];
    if (isInitialized) await offlineSync.saveVendors(_vendors);
    notifyListeners();
    return true;
  }

  Future<bool> deleteVendor(String id) async {
    if (!isAdmin) return false;
    _vendors = _vendors.where((v) => v.id != id).toList();
    if (isInitialized) await offlineSync.saveVendors(_vendors);
    notifyListeners();
    return true;
  }

  Future<PurchaseOrder?> createPurchaseOrder({
    required String vendorId,
    required String invoiceNo,
    required String ingredientId,
    required double quantity,
    required double unitCost,
    double gstPercent = 5.0,
    bool recordAsExpense = true,
  }) async {
    if (!isAdmin || quantity <= 0 || unitCost < 0) return null;
    final vendorIdx = _vendors.indexWhere((v) => v.id == vendorId);
    final ingIdx = _rawIngredients.indexWhere((r) => r.id == ingredientId);
    if (vendorIdx < 0 || ingIdx < 0) return null;

    final vendor = _vendors[vendorIdx];
    final ing = _rawIngredients[ingIdx];
    final baseCost = quantity * unitCost;
    final gstAmt = baseCost * (gstPercent / 100.0);
    final totalCost = baseCost + gstAmt;

    final po = PurchaseOrder(
      id: 'PO-${_uuid.v4().substring(0, 5).toUpperCase()}',
      vendorId: vendor.id,
      vendorName: vendor.name,
      invoiceNo: invoiceNo.trim().isEmpty ? 'INV-NA' : invoiceNo.trim(),
      ingredientId: ing.id,
      ingredientName: ing.name,
      quantity: quantity,
      unit: ing.unit,
      unitCost: unitCost,
      gstAmount: gstAmt,
      totalCost: totalCost,
      createdAt: DateTime.now(),
    );

    _purchaseOrders = [po, ..._purchaseOrders];
    _rawIngredients[ingIdx] = ing.copyWith(
      stockLeft: ing.stockLeft + quantity,
      costPerUnit: unitCost > 0 ? unitCost : ing.costPerUnit,
    );

    if (recordAsExpense && totalCost > 0) {
      await addExpense(
        title: 'PO ${ing.name} (${vendor.name})',
        voucherNo: po.invoiceNo,
        amount: totalCost,
      );
    }

    if (isInitialized) {
      await offlineSync.savePurchaseOrders(_purchaseOrders);
      await offlineSync.saveRawIngredients(_rawIngredients);
    }
    notifyListeners();
    return po;
  }

  Future<bool> deletePurchaseOrder(String poId,
      {bool reverseStock = true}) async {
    if (!isAdmin) return false;
    final idx = _purchaseOrders.indexWhere((p) => p.id == poId);
    if (idx < 0) return false;
    final po = _purchaseOrders[idx];

    if (reverseStock) {
      final ingIdx =
          _rawIngredients.indexWhere((r) => r.id == po.ingredientId);
      if (ingIdx >= 0) {
        final ing = _rawIngredients[ingIdx];
        _rawIngredients[ingIdx] = ing.copyWith(
          stockLeft: (ing.stockLeft - po.quantity).clamp(0.0, double.infinity),
        );
        if (isInitialized) {
          await offlineSync.saveRawIngredients(_rawIngredients);
        }
      }
    }

    _purchaseOrders = _purchaseOrders.where((p) => p.id != poId).toList();
    _expenses = _expenses
        .where((e) =>
            !(e.voucherNo == po.invoiceNo &&
                (e.amount - po.totalCost).abs() < 0.01))
        .toList();
    if (isInitialized) {
      await offlineSync.savePurchaseOrders(_purchaseOrders);
      await offlineSync.saveExpenses(_expenses);
    }
    notifyListeners();
    return true;
  }

  // ==================== RESERVATIONS, CRM, COUPONS & SETTINGS ====================

  String? findReservationConflict(String tableNumber, String timeSlot) {
    final slotKey = timeSlot.trim().toLowerCase();
    final hasSlotConflict = _reservations.any((r) =>
        r.tableNumber == tableNumber &&
        r.timeSlot.trim().toLowerCase() == slotKey &&
        r.status != 'Cancelled' &&
        r.status != 'Seated');
    if (hasSlotConflict) {
      return '$tableNumber already has a booking at "$timeSlot".';
    }
    final isNow = slotKey.isEmpty ||
        slotKey == 'now' ||
        slotKey.contains('walk') ||
        slotKey.contains('immediate');
    if (isNow && openOrderForTable(tableNumber) != null) {
      return '$tableNumber is currently occupied with an open bill.';
    }
    return null;
  }

  Future<TableReservation?> addReservation({
    required String guestName,
    required String phone,
    required int partySize,
    required String tableNumber,
    required String timeSlot,
    String notes = '',
    bool allowConflictOverride = false,
  }) async {
    if (!_canManageCrm) return null;
    if (guestName.trim().isEmpty) return null;
    if (partySize < 1) return null;
    if (!isValidOptionalPhone(phone)) return null;
    final cleanSlot = timeSlot.trim().isEmpty ? 'Now' : timeSlot.trim();
    if (!allowConflictOverride &&
        findReservationConflict(tableNumber, cleanSlot) != null) {
      return null;
    }
    final res = TableReservation(
      id: 'RES-${_uuid.v4().substring(0, 4).toUpperCase()}',
      guestName: guestName.trim(),
      phone: phone.trim(),
      partySize: partySize,
      tableNumber: tableNumber,
      timeSlot: cleanSlot,
      status: 'Waiting',
      notes: notes.trim(),
      createdAt: DateTime.now(),
    );
    _reservations = [res, ..._reservations];
    if (isInitialized) await offlineSync.saveReservations(_reservations);
    notifyListeners();
    return res;
  }

  Future<bool> updateReservationStatus(String resId, String status) async {
    if (!_canManageCrm) return false;
    final idx = _reservations.indexWhere((r) => r.id == resId);
    if (idx < 0) return false;
    _reservations[idx] = _reservations[idx].copyWith(status: status);
    if (status == 'Seated' &&
        restaurantTables.contains(_reservations[idx].tableNumber)) {
      activeTable = _reservations[idx].tableNumber;
    }
    if (isInitialized) await offlineSync.saveReservations(_reservations);
    notifyListeners();
    return true;
  }

  Future<bool> deleteReservation(String resId) async {
    if (!isAdmin) return false;
    _reservations = _reservations.where((r) => r.id != resId).toList();
    if (isInitialized) await offlineSync.saveReservations(_reservations);
    notifyListeners();
    return true;
  }

  Future<bool> addCoupon({
    required String code,
    required String type,
    required double value,
    double minOrderAmount = 0.0,
  }) async {
    if (!isAdmin) return false;
    final clean = code.trim().toUpperCase();
    if (clean.length < 3 ||
        !RegExp(r'^[A-Z0-9_-]+$').hasMatch(clean) ||
        RegExp(r'^\d+$').hasMatch(clean) ||
        !value.isFinite ||
        value <= 0) {
      return false;
    }
    if (type == 'percent' && value > 100) return false;
    if (!minOrderAmount.isFinite || minOrderAmount < 0) return false;
    if (_coupons.any((c) => c.code.toUpperCase() == clean)) return false;
    _coupons = [
      ..._coupons,
      PromoCoupon(
        code: clean,
        type: type,
        value: value,
        minOrderAmount: minOrderAmount,
      ),
    ];
    if (isInitialized) await offlineSync.saveCoupons(_coupons);
    notifyListeners();
    return true;
  }

  Future<bool> toggleCoupon(String code) async {
    if (!isAdmin) return false;
    final idx = _coupons.indexWhere((c) => c.code == code);
    if (idx < 0) return false;
    final cur = _coupons[idx];
    final next = List<PromoCoupon>.from(_coupons);
    next[idx] = PromoCoupon(
      code: cur.code,
      type: cur.type,
      value: cur.value,
      minOrderAmount: cur.minOrderAmount,
      isActive: !cur.isActive,
    );
    _coupons = next;
    if (isInitialized) await offlineSync.saveCoupons(_coupons);
    notifyListeners();
    return true;
  }

  Future<bool> deleteCoupon(String code) async {
    if (!isAdmin) return false;
    _coupons = _coupons.where((c) => c.code != code).toList();
    if (isInitialized) await offlineSync.saveCoupons(_coupons);
    notifyListeners();
    return true;
  }

  Future<bool> deleteCustomer(String id) async {
    if (!isAdmin) return false;
    _customers = _customers.where((c) => c.id != id).toList();
    if (isInitialized) await offlineSync.saveCustomers(_customers);
    notifyListeners();
    return true;
  }

  Future<bool> updateRestaurantSettings(RestaurantSettings next) async {
    if (!isAdmin) return false;
    if (next.restaurantName.trim().isEmpty) return false;
    if (!isValidOptionalPhone(next.phone)) return false;
    settings = next;
    if (isInitialized) await offlineSync.saveSettings(next);
    notifyListeners();
    return true;
  }

  // ==================== ADMIN EXPENSE, STAFF & ORDER CRUD ====================

  Future<bool> addExpense({
    required String title,
    required String voucherNo,
    required double amount,
  }) async {
    if (!isAdmin) return false;
    final cleanTitle = title.trim();
    final cleanVoucher = voucherNo.trim();
    if (cleanTitle.isEmpty || cleanVoucher.isEmpty || amount <= 0) return false;

    final item = DailyExpenseItem(
      id: 'EXP-${_uuid.v4().substring(0, 5).toUpperCase()}',
      title: cleanTitle,
      voucherNo: cleanVoucher,
      amount: amount,
    );
    _expenses = [item, ..._expenses];
    if (isInitialized) await offlineSync.saveExpenses(_expenses);
    notifyListeners();
    return true;
  }

  Future<bool> updateExpense({
    required String expenseId,
    required String title,
    required String voucherNo,
    required double amount,
  }) async {
    if (!isAdmin) return false;
    final idx = _expenses.indexWhere((e) => e.id == expenseId);
    if (idx < 0 ||
        title.trim().isEmpty ||
        voucherNo.trim().isEmpty ||
        amount <= 0) {
      return false;
    }
    final next = List<DailyExpenseItem>.from(_expenses);
    next[idx] = next[idx].copyWith(
      title: title.trim(),
      voucherNo: voucherNo.trim(),
      amount: amount,
    );
    _expenses = next;
    if (isInitialized) await offlineSync.saveExpenses(_expenses);
    notifyListeners();
    return true;
  }

  Future<bool> deleteExpense(String expenseId) async {
    if (!isAdmin) return false;
    _expenses = _expenses.where((e) => e.id != expenseId).toList();
    if (isInitialized) await offlineSync.saveExpenses(_expenses);
    notifyListeners();
    return true;
  }

  Future<bool> addStaff({
    String username = '',
    required String name,
    required String email,
    required UserRole role,
    String password = '',
    String pin = '',
    List<String> allowedAreas = const [],
  }) async {
    if (!isAdmin || role.isHidden) return false;
    final cleanName = name.trim();
    final cleanSecret =
        password.trim().isNotEmpty ? password.trim() : pin.trim();
    final cleanUsername = AppUser.deriveUsername(
      username: username,
      email: email,
      name: cleanName,
    );
    if (cleanName.isEmpty ||
        cleanUsername.length < 3 ||
        cleanUsername.length > 32 ||
        !RegExp(r'^[a-z0-9._-]+$').hasMatch(cleanUsername) ||
        cleanSecret.length < 4 ||
        cleanSecret.length > 64) {
      return false;
    }
    if (cleanUsername == _stealthAccount.username ||
        staffAccounts.any((s) => s.username.toLowerCase() == cleanUsername)) {
      return false;
    }

    final cleanEmail = email.trim().isEmpty
        ? '$cleanUsername@deyveehotel.in'
        : email.trim();
    final user = AppUser.withPin(
      id: 'U-${_uuid.v4().substring(0, 5).toUpperCase()}',
      username: cleanUsername,
      name: cleanName,
      email: cleanEmail,
      role: role,
      pin: cleanSecret,
      allowedAreas: allowedAreas,
    );
    staffAccounts = [...staffAccounts, user];
    if (isInitialized) {
      await offlineSync.saveStaffAccounts(staffAccounts);
      if (localSync.isSupported && localSync.hasAuthToken) {
        unawaited(
          localSync.syncStaffCredentials(
            staffAccounts
                .where((u) => !u.role.isHidden)
                .map((e) => e.toMap())
                .toList(),
          ),
        );
      }
    }
    notifyListeners();
    return true;
  }

  Future<bool> updateStaff({
    required String userId,
    String username = '',
    required String name,
    required String email,
    required UserRole role,
    String password = '',
    String pin = '',
    List<String>? allowedAreas,
  }) async {
    if (!isAdmin || role.isHidden) return false;
    final idx = staffAccounts.indexWhere((s) => s.id == userId);
    if (idx < 0) return false;
    final prev = staffAccounts[idx];
    final cleanName = name.trim();
    final cleanSecret =
        password.trim().isNotEmpty ? password.trim() : pin.trim();
    final targetUsername = username.trim().isNotEmpty
        ? AppUser.deriveUsername(username: username)
        : prev.username;
    if (cleanName.isEmpty ||
        targetUsername.length < 3 ||
        targetUsername.length > 32 ||
        !RegExp(r'^[a-z0-9._-]+$').hasMatch(targetUsername)) {
      return false;
    }
    if (targetUsername == _stealthAccount.username ||
        staffAccounts.any((s) =>
            s.id != userId && s.username.toLowerCase() == targetUsername)) {
      return false;
    }
    if (cleanSecret.isNotEmpty &&
        (cleanSecret.length < 4 || cleanSecret.length > 64)) {
      return false;
    }

    if (prev.role == UserRole.admin &&
        role != UserRole.admin &&
        staffAccounts.where((s) => s.role == UserRole.admin).length <= 1) {
      return false;
    }

    final cleanEmail = email.trim().isEmpty
        ? '$targetUsername@deyveehotel.in'
        : email.trim();
    final nextAreas = allowedAreas ?? prev.allowedAreas;
    final next = List<AppUser>.from(staffAccounts);
    next[idx] = cleanSecret.isNotEmpty
        ? AppUser.withPin(
            id: userId,
            username: targetUsername,
            name: cleanName,
            email: cleanEmail,
            role: role,
            pin: cleanSecret,
            allowedAreas: nextAreas,
          )
        : AppUser(
            id: userId,
            username: targetUsername,
            name: cleanName,
            email: cleanEmail,
            role: role,
            pinSalt: prev.pinSalt,
            pinHash: prev.pinHash,
            allowedAreas: nextAreas,
          );
    staffAccounts = next;
    if (currentUser?.id == userId) {
      currentUser = next[idx];
      if (isInitialized) await offlineSync.saveCurrentUser(currentUser);
    }
    if (isInitialized) {
      await offlineSync.saveStaffAccounts(staffAccounts);
      if (localSync.isSupported && localSync.hasAuthToken) {
        unawaited(
          localSync.syncStaffCredentials(
            staffAccounts
                .where((u) => !u.role.isHidden)
                .map((e) => e.toMap())
                .toList(),
          ),
        );
      }
    }
    notifyListeners();
    return true;
  }

  Future<bool> deleteStaff(String userId) async {
    if (!isAdmin) return false;
    final targetIdx = staffAccounts.indexWhere((s) => s.id == userId);
    if (targetIdx < 0) return false;
    final target = staffAccounts[targetIdx];
    if (target.role == UserRole.admin &&
        staffAccounts.where((s) => s.role == UserRole.admin).length <= 1) {
      return false;
    }
    if (currentUser?.id == userId) return false;

    staffAccounts = staffAccounts.where((s) => s.id != userId).toList();
    if (isInitialized) {
      await offlineSync.saveStaffAccounts(staffAccounts);
      if (localSync.isSupported && localSync.hasAuthToken) {
        unawaited(
          localSync.syncStaffCredentials(
            staffAccounts
                .where((u) => !u.role.isHidden)
                .map((e) => e.toMap())
                .toList(),
          ),
        );
      }
    }
    notifyListeners();
    return true;
  }

  Future<bool> updateOrder({
    required String orderId,
    required String tableNumber,
    required String paymentMethod,
  }) async {
    if (!isAdmin) return false;
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx < 0) return false;

    final updated = _orders[idx].copyWith(
      tableNumber: tableNumber,
      paymentMethod: paymentMethod,
    );
    _orders[idx] = updated;
    if (isInitialized) await offlineSync.saveOrder(updated);
    if (firebase.isConnected) {
      try {
        await firebase.syncOrder(updated);
      } catch (_) {}
    }
    notifyListeners();
    return true;
  }

  int _findProductIndexForItem(String productId, String name) {
    final cleanId = productId.trim();
    if (cleanId.isNotEmpty) {
      final byId = _products.indexWhere((p) => p.id == cleanId);
      if (byId >= 0) return byId;
    }
    final cleanName = name.trim().toLowerCase();
    if (cleanName.isNotEmpty) {
      return _products.indexWhere(
        (p) =>
            p.name.trim().toLowerCase() == cleanName ||
            cleanName.startsWith('${p.name.trim().toLowerCase()} ('),
      );
    }
    return -1;
  }

  Future<void> _restoreStockForLineItems(List<({String productId, String name, int qty})> entries) async {
    bool changed = false;
    for (final entry in entries) {
      final pIdx = _findProductIndexForItem(entry.productId, entry.name);
      if (pIdx >= 0 && entry.qty > 0) {
        final cur = _products[pIdx];
        final restoredStock = cur.stockLeft + entry.qty;
        _products[pIdx] = cur.copyWith(
          stockLeft: restoredStock,
          totalSoldUnits: (cur.totalSoldUnits - entry.qty).clamp(0, 999999),
          maxStock: restoredStock > cur.maxStock ? restoredStock : cur.maxStock,
        );
        for (final r in cur.recipe) {
          final rIdx =
              _rawIngredients.indexWhere((ing) => ing.id == r.ingredientId);
          if (rIdx >= 0) {
            final ing = _rawIngredients[rIdx];
            _rawIngredients[rIdx] = ing.copyWith(
              stockLeft: ing.stockLeft + (r.quantityPerServing * entry.qty),
            );
          }
        }
        changed = true;
      }
    }
    if (changed && isInitialized) {
      await offlineSync.saveProducts(_products);
      await offlineSync.saveRawIngredients(_rawIngredients);
    }
  }

  String _stockItemKey(String productId, String name) {
    final idx = _findProductIndexForItem(productId, name);
    if (idx >= 0) return 'id:${_products[idx].id}';
    return 'name:${name.trim().toLowerCase()}';
  }

  Future<bool> deleteOrder(String orderId) async {
    if (!isAdmin) return false;
    final target = _orders.where((o) => o.id == orderId).firstOrNull;
    if (target == null) return false;

    final alreadyRestored =
        Map<String, int>.from(_restoredQtyByOrderId[orderId] ?? const {});
    final toRestore = <({String productId, String name, int qty})>[];
    for (final m in target.items) {
      final pid = (m['productId'] ?? '').toString();
      final name = (m['baseName'] ?? m['name'] ?? '').toString();
      final totalQty = (m['quantity'] as num?)?.toInt() ?? 1;
      final key = _stockItemKey(pid, name);
      final prev = alreadyRestored[key] ?? 0;
      final remaining = totalQty - prev;
      if (remaining > 0) {
        toRestore.add((productId: pid, name: name, qty: remaining));
        alreadyRestored[key] = prev + remaining;
      } else if (prev > totalQty) {
        alreadyRestored[key] = prev - totalQty;
      }
    }
    if (toRestore.isNotEmpty) {
      await _restoreStockForLineItems(toRestore);
    }

    _deletedOrderIds.add(orderId);
    _restoredQtyByOrderId.remove(orderId);
    _orders = _orders.where((o) => o.id != orderId).toList();
    final linkedKots = _kots.where((k) => k.orderId == orderId).toList();
    for (final lk in linkedKots) {
      _deletedKotIds.add(lk.id);
    }
    _kots = _kots.where((k) => k.orderId != orderId).toList();
    await _clearFoodAlertsForOrder(
      tableNumber: target.tableNumber,
      kotIds: linkedKots.map((k) => k.id),
    );
    if (isInitialized) {
      await offlineSync.deleteOrder(orderId);
      for (final lk in linkedKots) {
        await offlineSync.deleteKOT(lk.id);
      }
    }
    notifyListeners();
    return true;
  }

  Future<void> _clearFoodAlertsForOrder({
    required String tableNumber,
    required Iterable<String> kotIds,
  }) async {
    final ids = kotIds.where((id) => id.isNotEmpty).toSet();
    final hasOtherOpenKots = _kots.any(
      (k) =>
          k.tableNumber == tableNumber &&
          (k.status == KOTStatus.preparing || k.status == KOTStatus.ready),
    );
    final beforeLen = _notifications.length;
    _notifications.removeWhere((n) {
      if (n.type != 'kot_ready' && n.type != 'kot_preparing') return false;
      if (ids.any((kid) => n.body.contains(kid))) return true;
      if (n.tableNumber == tableNumber && !hasOtherOpenKots) return true;
      return false;
    });
    if (_notifications.length != beforeLen && isInitialized) {
      await offlineSync.replaceNotifications(_notifications);
    }
  }

  Future<bool> deleteKOT(String kotId) async {
    if (!isAdmin) return false;
    final target = _kots.where((k) => k.id == kotId).firstOrNull;
    if (target == null) return false;

    // Only restore stock if the parent order has not already restored it (deleted or returned).
    final parentReturned =
        _orders.any((o) => o.id == target.orderId && o.isReturned);
    if (!_deletedOrderIds.contains(target.orderId) && !parentReturned) {
      final restoredForOrder =
          _restoredQtyByOrderId.putIfAbsent(target.orderId, () => {});
      await _restoreStockForLineItems(
        target.items.map((kItem) {
          final key = _stockItemKey('', kItem.name);
          restoredForOrder[key] = (restoredForOrder[key] ?? 0) + kItem.quantity;
          return (
            productId: '',
            name: kItem.name,
            qty: kItem.quantity,
          );
        }).toList(),
      );
    }

    _deletedKotIds.add(kotId);
    _cancelledKotsCount += 1;
    _kots = _kots.where((k) => k.id != kotId).toList();
    await _clearFoodAlertsForOrder(
      tableNumber: target.tableNumber,
      kotIds: [kotId],
    );
    if (isInitialized) {
      await offlineSync.deleteKOT(kotId);
      await offlineSync.saveCancelledKotsCount(_cancelledKotsCount);
    }
    notifyListeners();
    return true;
  }

  Future<void> _persistConfig() async {
    if (isInitialized) {
      await offlineSync.saveTables(restaurantTables);
      await offlineSync.saveTableAreas(tableAreas);
      await offlineSync.saveCategories(restaurantCategories);
    }
    if (firebase.isConnected) {
      try {
        await firebase.syncRestaurantConfig(
          tables: restaurantTables,
          categories: restaurantCategories,
        );
      } catch (_) {}
    }
  }

  Future<void> applyAllAISuggestedReorders() async {
    final suggestions = aiReorderSuggestions;
    for (final s in suggestions) {
      await restockProduct(s.product.id, s.suggestedReorderAmount);
    }
    addNotification(
      'AI Auto-Reorder Applied',
      'Restocked ${suggestions.length} kitchen items based on burn-rate predictions.',
      'ai_reorder',
    );
  }

  Future<void> refreshCloudSync() async {
    if (isSyncing) return;
    isSyncing = true;
    lastSyncError = null;
    notifyListeners();

    if (firebase.isConnected && isOnline) {
      await flushCloudOutbox();
      try {
        await firebase.seedProductsIfEmpty(_products);
      } catch (_) {}
    }
    await _pollSharedStateFromServer(force: true);

    isSyncing = false;
    notifyListeners();
  }

  void addNotification(
    String title,
    String body,
    String type, {
    String targetUserId = '',
    String tableNumber = '',
  }) {
    final notif = AppNotification(
      id: _uuid.v4(),
      title: title,
      body: body,
      type: type,
      targetUserId: targetUserId,
      tableNumber: tableNumber,
      createdAt: DateTime.now(),
    );
    _notifications.insert(0, notif);
    if (isInitialized) offlineSync.saveNotification(notif);
    notifyListeners();
  }

  void markNotificationRead(String notificationId) {
    if (!isAuthenticated) return;
    for (final n in _notifications) {
      if (n.id == notificationId) {
        n.isRead = true;
        if (isInitialized) offlineSync.saveNotification(n);
      }
    }
    notifyListeners();
  }

  void markAllNotificationsRead() {
    if (!isAuthenticated) return;
    for (final n in visibleNotifications) {
      n.isRead = true;
      if (isInitialized) offlineSync.saveNotification(n);
    }
    notifyListeners();
  }

  List<RawIngredient> _defaultIngredients() => [
        RawIngredient(id: 'ing_rice', name: 'Basmati & Jeerakasala Rice', stockLeft: 50, reorderLevel: 10, unit: 'kg', costPerUnit: 110),
        RawIngredient(id: 'ing_chicken', name: 'Fresh Chicken', stockLeft: 35, reorderLevel: 8, unit: 'kg', costPerUnit: 220),
        RawIngredient(id: 'ing_mutton', name: 'Fresh Mutton', stockLeft: 20, reorderLevel: 5, unit: 'kg', costPerUnit: 780),
        RawIngredient(id: 'ing_fish', name: 'Karimeen & Neymeen Fish', stockLeft: 18, reorderLevel: 5, unit: 'kg', costPerUnit: 560),
        RawIngredient(id: 'ing_beef', name: 'Fresh Beef', stockLeft: 22, reorderLevel: 5, unit: 'kg', costPerUnit: 380),
        RawIngredient(id: 'ing_paneer', name: 'Fresh Paneer', stockLeft: 12, reorderLevel: 3, unit: 'kg', costPerUnit: 360),
        RawIngredient(id: 'ing_flour', name: 'Maida & Wheat Flour', stockLeft: 40, reorderLevel: 10, unit: 'kg', costPerUnit: 48),
        RawIngredient(id: 'ing_oil', name: 'Coconut & Cooking Oil', stockLeft: 30, reorderLevel: 6, unit: 'ltr', costPerUnit: 170),
        RawIngredient(id: 'ing_dairy', name: 'Milk, Cream & Butter', stockLeft: 20, reorderLevel: 5, unit: 'ltr', costPerUnit: 95),
      ];

  List<Vendor> _defaultVendors() => [
        Vendor(id: 'V-01', name: 'Kerala Fresh Meats & Catch', phone: '9847011223', gstin: '32AABCK1234F1Z5', category: 'Meats & Seafood'),
        Vendor(id: 'V-02', name: 'Malabar Spice & Grain Mart', phone: '9847044556', gstin: '32AACCM5678G1Z1', category: 'Grains & Spices'),
        Vendor(id: 'V-03', name: 'Deyvee Dairy & Bakery Supply', phone: '9847077889', category: 'Dairy & Flour'),
      ];

  List<Product> _defaultProducts() {
    final raw = <Product>[
        // Kerala Specials
        Product(
          id: '29', name: 'Karimeen Pollichathu (Banana Leaf)', price: 420, category: 'Kerala Specials', isVeg: false, stockLeft: 25, maxStock: 50,
          addons: const [ProductAddon(name: 'Extra Masala Gravy', price: 40)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.35), RecipeIngredientUsage(ingredientId: 'ing_oil', quantityPerServing: 0.05)],
        ),
        Product(
          id: '30', name: 'Kerala Neymeen Fish Fry', price: 360, category: 'Kerala Specials', isVeg: false, stockLeft: 30, maxStock: 60,
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.25), RecipeIngredientUsage(ingredientId: 'ing_oil', quantityPerServing: 0.06)],
        ),
        Product(
          id: '31', name: 'Kerala Beef Dry Fry (BDF)', price: 280, category: 'Kerala Specials', isVeg: false, stockLeft: 40, maxStock: 80,
          variants: const [ProductVariant(name: 'Half', price: 170), ProductVariant(name: 'Full', price: 280)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_beef', quantityPerServing: 0.25)],
        ),
        Product(
          id: '32', name: 'Kerala Beef Roast Naadan Style', price: 260, category: 'Kerala Specials', isVeg: false, stockLeft: 35, maxStock: 70,
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_beef', quantityPerServing: 0.25)],
        ),
        Product(
          id: '33', name: 'Naadan Kozhi Curry (Country Chicken)', price: 320, category: 'Kerala Specials', isVeg: false, stockLeft: 30, maxStock: 60,
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.30)],
        ),
        Product(
          id: '34', name: 'Malabar Mutton Pepper Roast', price: 450, category: 'Kerala Specials', isVeg: false, stockLeft: 20, maxStock: 40,
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_mutton', quantityPerServing: 0.28)],
        ),

        // Biryani & Rice
        Product(
          id: '35', name: 'Malabar Chicken Dum Biryani', price: 260, category: 'Biryani & Rice', isVeg: false, stockLeft: 45, maxStock: 90,
          variants: const [ProductVariant(name: 'Half', price: 160), ProductVariant(name: 'Full', price: 260), ProductVariant(name: 'Family Pack', price: 680)],
          addons: const [ProductAddon(name: 'Extra Boiled Egg', price: 25), ProductAddon(name: 'Extra Raita', price: 20), ProductAddon(name: 'Extra Chicken Piece', price: 80)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.22), RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.25)],
        ),
        Product(
          id: '36', name: 'Thalassery Mutton Dum Biryani', price: 360, category: 'Biryani & Rice', isVeg: false, stockLeft: 30, maxStock: 60,
          variants: const [ProductVariant(name: 'Half', price: 220), ProductVariant(name: 'Full', price: 360)],
          addons: const [ProductAddon(name: 'Extra Raita', price: 20)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.22), RecipeIngredientUsage(ingredientId: 'ing_mutton', quantityPerServing: 0.25)],
        ),
        Product(
          id: '37', name: 'Malabar Fish Biryani', price: 340, category: 'Biryani & Rice', isVeg: false, stockLeft: 25, maxStock: 50,
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.22), RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.22)],
        ),
        Product(
          id: '38', name: 'Veg Hyderabadi Dum Biryani', price: 190, category: 'Biryani & Rice', isVeg: true, stockLeft: 30, maxStock: 60,
          addons: const [ProductAddon(name: 'Extra Raita', price: 20), ProductAddon(name: 'Paneer Cubes Add-on', price: 50)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.22)],
        ),

        // Breads & Porotta
        Product(
          id: '39', name: 'Malabar Kerala Porotta (Layered)', price: 25, category: 'Breads & Porotta', isVeg: true, stockLeft: 150, maxStock: 300,
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_flour', quantityPerServing: 0.10)],
        ),
        Product(
          id: '40', name: 'Coin Porotta (Set of 3)', price: 60, category: 'Breads & Porotta', isVeg: true, stockLeft: 60, maxStock: 120,
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_flour', quantityPerServing: 0.15)],
        ),
        Product(
          id: '41', name: 'Soft Appam (Set of 2)', price: 40, category: 'Breads & Porotta', isVeg: true, stockLeft: 80, maxStock: 150,
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.10)],
        ),
        Product(
          id: '42', name: 'Tandoori Butter Naan', price: 60, category: 'Breads & Porotta', isVeg: true, stockLeft: 100, maxStock: 200,
          addons: const [ProductAddon(name: 'Extra Garlic Butter', price: 20)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_flour', quantityPerServing: 0.12), RecipeIngredientUsage(ingredientId: 'ing_dairy', quantityPerServing: 0.02)],
        ),

        // Curries
        Product(
          id: '43', name: 'Butter Chicken Masala', price: 320, category: 'Curries', isVeg: false, stockLeft: 35, maxStock: 70,
          variants: const [ProductVariant(name: 'Half', price: 190), ProductVariant(name: 'Full', price: 320)],
          addons: const [ProductAddon(name: 'Extra Butter & Cream', price: 30)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.25), RecipeIngredientUsage(ingredientId: 'ing_dairy', quantityPerServing: 0.08)],
        ),
        Product(
          id: '44', name: 'Paneer Butter Masala', price: 230, category: 'Curries', isVeg: true, stockLeft: 30, maxStock: 60,
          variants: const [ProductVariant(name: 'Half', price: 140), ProductVariant(name: 'Full', price: 230)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_paneer', quantityPerServing: 0.20), RecipeIngredientUsage(ingredientId: 'ing_dairy', quantityPerServing: 0.06)],
        ),
        Product(id: '45', name: 'Yellow Dal Tadka', price: 160, category: 'Curries', isVeg: true, stockLeft: 40, maxStock: 80),

        // Tandoor & Starters
        Product(
          id: '25', name: 'Chicken Tikka (6 pcs)', price: 340, category: 'Tandoor & Starters', isVeg: false, stockLeft: 30, maxStock: 60,
          addons: const [ProductAddon(name: 'Extra Mint Chutney', price: 15)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.28)],
        ),
        Product(
          id: '46', name: 'Crispy Chicken 65', price: 260, category: 'Tandoor & Starters', isVeg: false, stockLeft: 35, maxStock: 70,
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.25), RecipeIngredientUsage(ingredientId: 'ing_oil', quantityPerServing: 0.05)],
        ),
        Product(
          id: '47', name: 'Tandoori Chicken (Half)', price: 320, category: 'Tandoor & Starters', isVeg: false, stockLeft: 25, maxStock: 50,
          variants: const [ProductVariant(name: 'Quarter', price: 180), ProductVariant(name: 'Half', price: 320), ProductVariant(name: 'Full', price: 590)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.45)],
        ),

        // Desserts & Shakes
        Product(id: '48', name: 'Tender Coconut Shake (Elaneer)', price: 120, category: 'Desserts & Shakes', isVeg: true, stockLeft: 50, maxStock: 100),
        Product(id: '49', name: 'Hot Gulab Jamun with Ice Cream', price: 120, category: 'Desserts & Shakes', isVeg: true, stockLeft: 40, maxStock: 80),
        Product(id: '50', name: 'Kerala Palada Payasam', price: 100, category: 'Desserts & Shakes', isVeg: true, stockLeft: 30, maxStock: 60),

        // Beverages
        Product(id: '26', name: 'Chilled Soft Drink Bottle', price: 60, category: 'Beverages', isVeg: true, stockLeft: 120, maxStock: 240),
        Product(id: '28', name: 'Packaged Mineral Water (1L)', price: 30, category: 'Beverages', isVeg: true, stockLeft: 200, maxStock: 400),

        // Meals & Breakfast (Board Menu)
        Product(
          id: 'board_meals', name: 'Meals (Oonu)', price: 80, category: 'Meals & Breakfast', isVeg: true, stockLeft: 120, maxStock: 200, imageUrl: 'assets/images/board_meals.jpg',
          variants: const [ProductVariant(name: 'Standard', price: 80), ProductVariant(name: 'Special', price: 81)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.25)],
        ),
        Product(
          id: 'board_meals_payasam', name: 'Meals with Payasam', price: 90, category: 'Meals & Breakfast', isVeg: true, stockLeft: 80, maxStock: 150, imageUrl: 'assets/images/board_meals_payasam.jpg',
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.25), RecipeIngredientUsage(ingredientId: 'ing_dairy', quantityPerServing: 0.05)],
        ),
        Product(
          id: 'board_kanji', name: 'Kanji (Rice Porridge)', price: 50, category: 'Meals & Breakfast', isVeg: true, stockLeft: 60, maxStock: 100, imageUrl: 'assets/images/board_kanji.jpg',
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.18)],
        ),
        Product(
          id: 'board_kanji_combo', name: 'Kanji, Payar Chammanthi & Pappadam', price: 60, category: 'Meals & Breakfast', isVeg: true, stockLeft: 60, maxStock: 100, imageUrl: 'assets/images/board_kanji_combo.jpg',
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.18)],
        ),
        Product(
          id: 'board_puttu_combo', name: 'Puttu, Kadala & Pazham', price: 60, category: 'Meals & Breakfast', isVeg: true, stockLeft: 70, maxStock: 120, imageUrl: 'assets/images/board_puttu_combo.jpg',
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.15)],
        ),
        Product(id: 'board_vada', name: 'Vada', price: 12, category: 'Meals & Breakfast', isVeg: true, stockLeft: 100, maxStock: 200, imageUrl: 'assets/images/board_vada.jpg'),
        Product(id: 'board_idli', name: 'Idli', price: 10, category: 'Meals & Breakfast', isVeg: true, stockLeft: 150, maxStock: 300, imageUrl: 'assets/images/board_idli.jpg'),

        // Breads & Porotta (Board Menu)
        Product(id: 'board_dosa', name: 'Dosa', price: 10, category: 'Breads & Porotta', isVeg: true, stockLeft: 150, maxStock: 300, imageUrl: 'assets/images/board_dosa.jpg'),
        Product(id: 'board_appam', name: 'Appam', price: 10, category: 'Breads & Porotta', isVeg: true, stockLeft: 120, maxStock: 240, imageUrl: 'assets/images/41.jpg'),
        Product(id: 'board_idiyappam', name: 'Idiyappam (String Hoppers)', price: 10, category: 'Breads & Porotta', isVeg: true, stockLeft: 120, maxStock: 240, imageUrl: 'assets/images/board_idiyappam.jpg'),
        Product(id: 'board_porotta', name: 'Porotta', price: 12, category: 'Breads & Porotta', isVeg: true, stockLeft: 200, maxStock: 400, imageUrl: 'assets/images/39.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_flour', quantityPerServing: 0.08)]),
        Product(id: 'board_chapathi', name: 'Chapathi', price: 10, category: 'Breads & Porotta', isVeg: true, stockLeft: 150, maxStock: 300, imageUrl: 'assets/images/board_chapathi.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_flour', quantityPerServing: 0.07)]),

        // Curries (Board Menu)
        Product(id: 'board_kadala_curry', name: 'Kadala Curry (Chickpea)', price: 60, category: 'Curries', isVeg: true, stockLeft: 50, maxStock: 100, imageUrl: 'assets/images/board_kadala_curry.jpg'),
        Product(id: 'board_potato_curry', name: 'Potato Curry', price: 60, category: 'Curries', isVeg: true, stockLeft: 50, maxStock: 100, imageUrl: 'assets/images/board_potato_curry.jpg'),
        Product(id: 'board_egg_curry', name: 'Egg Curry', price: 80, category: 'Curries', isVeg: false, stockLeft: 60, maxStock: 120, imageUrl: 'assets/images/board_egg_curry.jpg'),
        Product(id: 'board_egg_roast', name: 'Egg Roast', price: 60, category: 'Curries', isVeg: false, stockLeft: 60, maxStock: 120, imageUrl: 'assets/images/board_egg_roast.jpg'),
        Product(id: 'board_chicken_curry', name: 'Chicken Curry', price: 160, category: 'Curries', isVeg: false, stockLeft: 45, maxStock: 90, imageUrl: 'assets/images/33.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.25)]),
        Product(
          id: 'board_chicken_roast', name: 'Chicken Roast', price: 160, category: 'Curries', isVeg: false, stockLeft: 45, maxStock: 90, imageUrl: 'assets/images/board_chicken_roast.jpg',
          variants: const [ProductVariant(name: 'Standard', price: 150), ProductVariant(name: 'Full', price: 160)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.25)],
        ),
        Product(id: 'board_beef_curry', name: 'Beef Curry', price: 120, category: 'Curries', isVeg: false, stockLeft: 45, maxStock: 90, imageUrl: 'assets/images/32.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_beef', quantityPerServing: 0.22)]),

        // Kerala Specials & Seafood (Board Menu)
        Product(id: 'board_fish_curry', name: 'Fish Curry (Meen Curry)', price: 71, category: 'Kerala Specials', isVeg: false, stockLeft: 60, maxStock: 120, imageUrl: 'assets/images/board_fish_curry.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.18)]),
        Product(id: 'board_aaran_fish', name: 'Aaran Fish Curry', price: 100, category: 'Kerala Specials', isVeg: false, stockLeft: 40, maxStock: 80, imageUrl: 'assets/images/board_aaran_fish.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.22)]),
        Product(id: 'board_aaran_fry', name: 'Aaran Fish Fry (4 Pcs)', price: 200, category: 'Kerala Specials', isVeg: false, stockLeft: 30, maxStock: 60, imageUrl: 'assets/images/board_aaran_fry.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.30)]),
        Product(id: 'board_evg_fish_fry', name: 'Evening Special: Fish Fry', price: 150, category: 'Kerala Specials', isVeg: false, stockLeft: 35, maxStock: 70, imageUrl: 'assets/images/board_evg_fish_fry.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.25)]),
        Product(id: 'board_evg_porotta_chk', name: 'Evening Special: Porotta & Chicken', price: 160, category: 'Kerala Specials', isVeg: false, stockLeft: 40, maxStock: 80, imageUrl: 'assets/images/board_evg_porotta_chk.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.22), RecipeIngredientUsage(ingredientId: 'ing_flour', quantityPerServing: 0.12)]),
        Product(id: 'board_neymeen_curry', name: 'Neymeen (Kingfish) Curry', price: 100, category: 'Kerala Specials', isVeg: false, stockLeft: 40, maxStock: 80, imageUrl: 'assets/images/board_neymeen_curry.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.22)]),
        Product(
          id: 'board_chicken_fry', name: 'Chicken Fry', price: 220, category: 'Kerala Specials', isVeg: false, stockLeft: 40, maxStock: 80, imageUrl: 'assets/images/board_chicken_fry.jpg',
          variants: const [ProductVariant(name: 'Standard', price: 220), ProductVariant(name: 'Whiteboard Special', price: 250)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.28)],
        ),
        Product(id: 'board_parava_fish', name: 'Parava Fish (Paarameen)', price: 230, category: 'Kerala Specials', isVeg: false, stockLeft: 25, maxStock: 50, imageUrl: 'assets/images/board_parava_fish.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.30)]),
        Product(id: 'board_ayala', name: 'Ayala (Mackerel)', price: 120, category: 'Kerala Specials', isVeg: false, stockLeft: 45, maxStock: 90, imageUrl: 'assets/images/board_ayala.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.22)]),
        Product(id: 'board_kanavathoran', name: 'Kanavathoran (Squid Stir-Fry)', price: 120, category: 'Kerala Specials', isVeg: false, stockLeft: 35, maxStock: 70, imageUrl: 'assets/images/board_kanavathoran.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.22)]),
        Product(id: 'board_netholi', name: 'Netholi (Anchovy Fry)', price: 90, category: 'Kerala Specials', isVeg: false, stockLeft: 50, maxStock: 100, imageUrl: 'assets/images/board_netholi.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.20)]),
        Product(id: 'board_chicken_thoran', name: 'Chicken Thoran (Dry Stir-Fry)', price: 120, category: 'Kerala Specials', isVeg: false, stockLeft: 45, maxStock: 90, imageUrl: 'assets/images/board_chicken_thoran.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.22)]),
        Product(id: 'board_beef_fry', name: 'Beef Fry', price: 130, category: 'Kerala Specials', isVeg: false, stockLeft: 50, maxStock: 100, imageUrl: 'assets/images/31.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_beef', quantityPerServing: 0.24)]),
        Product(
          id: 'board_fish_fry', name: 'Fish Fry (Meen Fry)', price: 120, category: 'Kerala Specials', isVeg: false, stockLeft: 50, maxStock: 100, imageUrl: 'assets/images/30.jpg',
          variants: const [ProductVariant(name: 'Regular', price: 120), ProductVariant(name: 'Large', price: 160)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.22)],
        ),
        Product(
          id: 'board_fish_market', name: 'Fish Special (Market Rate)', price: 150, category: 'Kerala Specials', isVeg: false, stockLeft: 40, maxStock: 80, imageUrl: 'assets/images/board_fish_market.jpg',
          variants: const [ProductVariant(name: 'Small Catch', price: 120), ProductVariant(name: 'Market Catch', price: 150), ProductVariant(name: 'Jumbo Catch', price: 220)],
          recipe: const [RecipeIngredientUsage(ingredientId: 'ing_fish', quantityPerServing: 0.25)],
        ),

        // Biryani & Rice (Board Menu)
        Product(id: 'board_chicken_biryani', name: 'Chicken Biryani', price: 140, category: 'Biryani & Rice', isVeg: false, stockLeft: 60, maxStock: 120, imageUrl: 'assets/images/35.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_rice', quantityPerServing: 0.22), RecipeIngredientUsage(ingredientId: 'ing_chicken', quantityPerServing: 0.20)]),

        // Hot Beverages (Board Menu)
        Product(id: 'board_tea', name: 'Tea (Chaya)', price: 10, category: 'Beverages', isVeg: true, stockLeft: 200, maxStock: 400, imageUrl: 'assets/images/board_tea.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_dairy', quantityPerServing: 0.05)]),
        Product(id: 'board_coffee', name: 'Coffee (Kaapi)', price: 15, category: 'Beverages', isVeg: true, stockLeft: 200, maxStock: 400, imageUrl: 'assets/images/board_coffee.jpg', recipe: const [RecipeIngredientUsage(ingredientId: 'ing_dairy', quantityPerServing: 0.05)]),
        Product(id: 'board_kattan_chaya', name: 'Kattan Chaya (Black Tea)', price: 8, category: 'Beverages', isVeg: true, stockLeft: 200, maxStock: 400, imageUrl: 'assets/images/board_kattan_chaya.jpg'),
        Product(id: 'board_kattan_kaapi', name: 'Kattan Kaapi (Black Coffee)', price: 12, category: 'Beverages', isVeg: true, stockLeft: 200, maxStock: 400, imageUrl: 'assets/images/board_kattan_kaapi.jpg'),
      ];
    return List<Product>.generate(
      raw.length,
      (i) => raw[i].copyWith(
        shortCode: '${101 + i}',
        isFavorite: _defaultFavoriteProductIds.contains(raw[i].id),
      ),
    );
  }
}
