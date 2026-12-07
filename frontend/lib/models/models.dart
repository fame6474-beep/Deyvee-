import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

class CredentialSecurity {
  static const int hashRounds = 1000;
  static final Random _rng = Random.secure();

  static String generateSalt([int byteLength = 16]) {
    final bytes = List<int>.generate(byteLength, (_) => _rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String hashSecret(String secret, String salt) {
    var current = secret.trim();
    for (var i = 0; i < hashRounds; i++) {
      current = sha256.convert(utf8.encode('$salt:$current')).toString();
    }
    return current;
  }

  static bool constantTimeEquals(String a, String b) {
    final ab = utf8.encode(a);
    final bb = utf8.encode(b);
    var diff = ab.length ^ bb.length;
    final maxLen = ab.length > bb.length ? ab.length : bb.length;
    for (var i = 0; i < maxLen; i++) {
      final ca = i < ab.length ? ab[i] : 0;
      final cb = i < bb.length ? bb[i] : 0;
      diff |= ca ^ cb;
    }
    return diff == 0;
  }
}

enum UserRole { waiter, kitchen, billing, admin, superAdmin }

extension UserRoleExt on UserRole {
  String get label {
    switch (this) {
      case UserRole.waiter:
        return 'Waiter';
      case UserRole.kitchen:
        return 'Kitchen';
      case UserRole.billing:
        return 'Billing Counter';
      case UserRole.admin:
        return 'Admin / Owner';
      case UserRole.superAdmin:
        return 'System Control';
    }
  }

  bool get isHidden => this == UserRole.superAdmin;

  bool get canTakeOrders =>
      this == UserRole.waiter ||
      this == UserRole.billing ||
      this == UserRole.admin ||
      this == UserRole.superAdmin;

  bool get canSettleBills =>
      this == UserRole.billing ||
      this == UserRole.admin ||
      this == UserRole.superAdmin;

  bool get canApplyOffers => canSettleBills;

  bool get canViewKOT =>
      this == UserRole.waiter ||
      this == UserRole.kitchen ||
      this == UserRole.billing ||
      this == UserRole.admin ||
      this == UserRole.superAdmin;

  bool get canAdvanceKOT =>
      this == UserRole.kitchen ||
      this == UserRole.admin ||
      this == UserRole.superAdmin;

  bool get canManageInventory =>
      this == UserRole.kitchen ||
      this == UserRole.admin ||
      this == UserRole.superAdmin;

  bool get canManageCatalog =>
      this == UserRole.admin || this == UserRole.superAdmin;

  bool get canViewAnalytics =>
      this == UserRole.admin || this == UserRole.superAdmin;

  bool get canManageSettings =>
      this == UserRole.admin || this == UserRole.superAdmin;

  bool get canManageReservationsAndCRM =>
      this == UserRole.waiter ||
      this == UserRole.billing ||
      this == UserRole.admin ||
      this == UserRole.superAdmin;
}

class AppUser {
  final String id;
  final String username;
  final String name;
  final String email;
  final UserRole role;
  final String pinSalt;
  final String pinHash;
  final List<String> allowedAreas; // Empty = all zones allowed

  const AppUser({
    required this.id,
    this.username = '',
    required this.name,
    required this.email,
    required this.role,
    this.pinSalt = '',
    this.pinHash = '',
    this.allowedAreas = const [],
  });

  static String deriveUsername({
    String username = '',
    String email = '',
    String name = '',
    String id = '',
  }) {
    final explicit = username.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
    if (explicit.isNotEmpty) return explicit;
    if (email.contains('@')) {
      final prefix = email.split('@').first.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
      if (prefix.isNotEmpty) return prefix;
    }
    final fromName = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
    if (fromName.isNotEmpty) return fromName;
    return id.trim().toLowerCase();
  }

  factory AppUser.withPin({
    required String id,
    String username = '',
    required String name,
    required String email,
    required UserRole role,
    required String pin,
    String? salt,
    List<String> allowedAreas = const [],
  }) {
    final s = (salt != null && salt.isNotEmpty)
        ? salt
        : CredentialSecurity.generateSalt();
    return AppUser(
      id: id,
      username: deriveUsername(username: username, email: email, name: name, id: id),
      name: name,
      email: email,
      role: role,
      pinSalt: s,
      pinHash: CredentialSecurity.hashSecret(pin, s),
      allowedAreas: List<String>.unmodifiable(allowedAreas),
    );
  }

  bool canAccessArea(String area) {
    if (allowedAreas.isEmpty || area.trim().isEmpty) return true;
    return allowedAreas.any((a) => a.toLowerCase() == area.trim().toLowerCase());
  }

  bool verifyPin(String candidatePin) {
    final clean = candidatePin.trim();
    if (clean.isEmpty || pinSalt.isEmpty || pinHash.isEmpty) return false;
    final candidateHash = CredentialSecurity.hashSecret(clean, pinSalt);
    return CredentialSecurity.constantTimeEquals(candidateHash, pinHash);
  }

  bool verifySecret(String candidateSecret) => verifyPin(candidateSecret);

  /// Serializes user metadata with salted credential hash (never plaintext password/PIN).
  Map<String, dynamic> toMap() => {
        'id': id,
        'username': deriveUsername(username: username, email: email, name: name, id: id),
        'name': name,
        'email': email,
        'role': role.name,
        'pinSalt': pinSalt,
        'pinHash': pinHash,
        if (allowedAreas.isNotEmpty) 'allowedAreas': allowedAreas,
      };

  /// Serializes non-sensitive user profile without credential fields.
  Map<String, dynamic> toPublicMap() => {
        'id': id,
        'username': deriveUsername(username: username, email: email, name: name, id: id),
        'name': name,
        'email': email,
        'role': role.name,
        if (allowedAreas.isNotEmpty) 'allowedAreas': allowedAreas,
      };

  factory AppUser.fromMap(Map<String, dynamic> map) {
    final id = map['id']?.toString() ?? '';
    final name = map['name']?.toString() ?? 'Staff';
    final email = map['email']?.toString() ?? '';
    final username = deriveUsername(
      username: map['username']?.toString() ?? '',
      email: email,
      name: name,
      id: id,
    );
    final role = UserRole.values.firstWhere(
      (r) => r.name == map['role'],
      orElse: () => UserRole.waiter,
    );
    final areas = (map['allowedAreas'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final salt = map['pinSalt']?.toString() ?? '';
    final hash = map['pinHash']?.toString() ?? '';
    if (salt.isNotEmpty && hash.isNotEmpty) {
      return AppUser(
        id: id,
        username: username,
        name: name,
        email: email,
        role: role,
        pinSalt: salt,
        pinHash: hash,
        allowedAreas: areas,
      );
    }
    final legacyPin = map['pin']?.toString().trim() ?? '';
    if (legacyPin.isNotEmpty && legacyPin != '0000') {
      return AppUser.withPin(
        id: id,
        username: username,
        name: name,
        email: email,
        role: role,
        pin: legacyPin,
        allowedAreas: areas,
      );
    }
    return AppUser(
      id: id,
      username: username,
      name: name,
      email: email,
      role: role,
      allowedAreas: areas,
    );
  }
}

class ProductVariant {
  final String name;
  final double price;

  const ProductVariant({required this.name, required this.price});

  Map<String, dynamic> toMap() => {'name': name, 'price': price};

  factory ProductVariant.fromMap(Map<String, dynamic> map) => ProductVariant(
        name: map['name']?.toString() ?? 'Regular',
        price: (map['price'] as num?)?.toDouble() ?? 0.0,
      );
}

class ProductAddon {
  final String name;
  final double price;

  const ProductAddon({required this.name, required this.price});

  Map<String, dynamic> toMap() => {'name': name, 'price': price};

  factory ProductAddon.fromMap(Map<String, dynamic> map) => ProductAddon(
        name: map['name']?.toString() ?? 'Addon',
        price: (map['price'] as num?)?.toDouble() ?? 0.0,
      );
}

class RecipeIngredientUsage {
  final String ingredientId;
  final double quantityPerServing;

  const RecipeIngredientUsage({
    required this.ingredientId,
    required this.quantityPerServing,
  });

  Map<String, dynamic> toMap() => {
        'ingredientId': ingredientId,
        'quantityPerServing': quantityPerServing,
      };

  factory RecipeIngredientUsage.fromMap(Map<String, dynamic> map) =>
      RecipeIngredientUsage(
        ingredientId: map['ingredientId']?.toString() ?? '',
        quantityPerServing:
            (map['quantityPerServing'] as num?)?.toDouble() ?? 0.0,
      );
}

class Product {
  final String id;
  final String name;
  final double price;
  final String category;
  final String section; // 'restaurant'
  final String type; // 'kitchen'
  final bool isVeg;
  int stockLeft;
  int maxStock;
  final String unit; // 'pcs' | 'plates' | 'bowls'
  final int deductionPerUnit;
  final int totalSoldUnits;
  final String? imageUrl;
  final String shortCode;
  final bool isFavorite;
  final List<ProductVariant> variants;
  final List<ProductAddon> addons;
  final List<RecipeIngredientUsage> recipe;

  Product({
    required this.id,
    required this.name,
    required this.price,
    required this.category,
    this.section = 'restaurant',
    this.type = 'kitchen',
    this.isVeg = false,
    required this.stockLeft,
    required this.maxStock,
    this.unit = 'pcs',
    this.deductionPerUnit = 1,
    this.totalSoldUnits = 0,
    this.imageUrl,
    this.shortCode = '',
    this.isFavorite = false,
    this.variants = const [],
    this.addons = const [],
    this.recipe = const [],
  });

  double get stockRatio {
    if (maxStock <= 0) return 0.0;
    return (stockLeft / maxStock).clamp(0.0, 1.0);
  }

  bool get isLowStock => stockRatio <= 0.25;
  bool get hasModifiers => variants.isNotEmpty || addons.isNotEmpty;

  Product copyWith({
    String? name,
    double? price,
    String? category,
    bool? isVeg,
    int? stockLeft,
    int? maxStock,
    String? unit,
    int? deductionPerUnit,
    int? totalSoldUnits,
    String? imageUrl,
    bool clearImageUrl = false,
    String? shortCode,
    bool? isFavorite,
    List<ProductVariant>? variants,
    List<ProductAddon>? addons,
    List<RecipeIngredientUsage>? recipe,
  }) {
    return Product(
      id: id,
      name: name ?? this.name,
      price: price ?? this.price,
      category: category ?? this.category,
      section: section,
      type: type,
      isVeg: isVeg ?? this.isVeg,
      stockLeft: stockLeft ?? this.stockLeft,
      maxStock: maxStock ?? this.maxStock,
      unit: unit ?? this.unit,
      deductionPerUnit: deductionPerUnit ?? this.deductionPerUnit,
      totalSoldUnits: totalSoldUnits ?? this.totalSoldUnits,
      imageUrl: clearImageUrl ? null : (imageUrl ?? this.imageUrl),
      shortCode: shortCode ?? this.shortCode,
      isFavorite: isFavorite ?? this.isFavorite,
      variants: variants ?? this.variants,
      addons: addons ?? this.addons,
      recipe: recipe ?? this.recipe,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'price': price,
        'category': category,
        'section': section,
        'type': type,
        'isVeg': isVeg,
        'stockLeft': stockLeft,
        'maxStock': maxStock,
        'unit': unit,
        'deductionPerUnit': deductionPerUnit,
        'totalSoldUnits': totalSoldUnits,
        if (imageUrl != null && imageUrl!.isNotEmpty) 'imageUrl': imageUrl,
        if (shortCode.isNotEmpty) 'shortCode': shortCode,
        'isFavorite': isFavorite,
        'variants': variants.map((v) => v.toMap()).toList(),
        'addons': addons.map((a) => a.toMap()).toList(),
        'recipe': recipe.map((r) => r.toMap()).toList(),
      };

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'].toString(),
      name: map['name'] ?? '',
      price: (map['price'] as num?)?.toDouble() ?? 0.0,
      category: map['category'] ?? 'Kerala Specials',
      section: 'restaurant',
      type: 'kitchen',
      isVeg: map['isVeg'] ?? false,
      stockLeft: (map['stockLeft'] as num?)?.toInt() ?? 0,
      maxStock: (map['maxStock'] as num?)?.toInt() ?? 100,
      unit: map['unit'] ?? 'pcs',
      deductionPerUnit: (map['deductionPerUnit'] as num?)?.toInt() ?? 1,
      totalSoldUnits: (map['totalSoldUnits'] as num?)?.toInt() ?? 0,
      imageUrl: map['imageUrl']?.toString(),
      shortCode: map['shortCode']?.toString() ?? '',
      isFavorite: map['isFavorite'] ?? false,
      variants: (map['variants'] as List<dynamic>? ?? [])
          .map((e) => ProductVariant.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      addons: (map['addons'] as List<dynamic>? ?? [])
          .map((e) => ProductAddon.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      recipe: (map['recipe'] as List<dynamic>? ?? [])
          .map((e) => RecipeIngredientUsage.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class CartItem {
  final Product product;
  final ProductVariant? selectedVariant;
  final List<ProductAddon> selectedAddons;
  final String kitchenNote;
  int quantity;

  CartItem({
    required this.product,
    this.selectedVariant,
    this.selectedAddons = const [],
    this.kitchenNote = '',
    this.quantity = 1,
  });

  String get lineKey {
    final vName = selectedVariant?.name ?? '';
    final aNames = selectedAddons.map((a) => a.name).toList()..sort();
    return '${product.id}|$vName|${aNames.join(",")}|${kitchenNote.trim()}';
  }

  double get unitPrice {
    final base = selectedVariant?.price ?? product.price;
    final addonsTotal =
        selectedAddons.fold<double>(0.0, (sum, a) => sum + a.price);
    return base + addonsTotal;
  }

  String get displayName {
    final v = selectedVariant != null ? ' (${selectedVariant!.name})' : '';
    final a = selectedAddons.isNotEmpty
        ? ' + ${selectedAddons.map((e) => e.name).join(", ")}'
        : '';
    return '${product.name}$v$a';
  }

  Map<String, dynamic> toMap() => {
        'productId': product.id,
        'name': displayName,
        'baseName': product.name,
        if (selectedVariant != null) 'variant': selectedVariant!.name,
        if (selectedAddons.isNotEmpty)
          'addons': selectedAddons.map((e) => e.name).toList(),
        if (kitchenNote.trim().isNotEmpty) 'note': kitchenNote.trim(),
        'price': unitPrice,
        'type': product.type,
        'category': product.category,
        'isVeg': product.isVeg,
        'unit': product.unit,
        'deductionPerUnit': product.deductionPerUnit,
        'quantity': quantity,
      };
}

enum KOTStatus { pending, preparing, ready, served }

extension KOTStatusExt on KOTStatus {
  String get label {
    switch (this) {
      case KOTStatus.pending:
        return 'PENDING';
      case KOTStatus.preparing:
        return 'PREPARING';
      case KOTStatus.ready:
        return 'READY';
      case KOTStatus.served:
        return 'SERVED';
    }
  }

  String get actionLabel {
    switch (this) {
      case KOTStatus.pending:
        return 'Start Preparing';
      case KOTStatus.preparing:
        return 'Mark Preparing';
      case KOTStatus.ready:
        return 'Mark Ready';
      case KOTStatus.served:
        return 'Mark Served';
    }
  }

  KOTStatus? get next {
    switch (this) {
      case KOTStatus.pending:
        return KOTStatus.preparing;
      case KOTStatus.preparing:
        return KOTStatus.ready;
      case KOTStatus.ready:
        return KOTStatus.served;
      case KOTStatus.served:
        return null;
    }
  }
}

class KOTItem {
  final String name;
  final int quantity;
  final String unitNote;
  final String cookingNote;

  KOTItem({
    required this.name,
    required this.quantity,
    this.unitNote = '',
    this.cookingNote = '',
  });

  Map<String, dynamic> toMap() => {
        'name': name,
        'quantity': quantity,
        'unitNote': unitNote,
        if (cookingNote.isNotEmpty) 'cookingNote': cookingNote,
      };

  factory KOTItem.fromMap(Map<String, dynamic> map) => KOTItem(
        name: map['name'] ?? '',
        quantity: (map['quantity'] as num?)?.toInt() ?? 1,
        unitNote: map['unitNote'] ?? '',
        cookingNote: map['cookingNote'] ?? '',
      );
}

class KOTTicket {
  final String id;
  final String orderId;
  final String tableNumber;
  final String destination; // 'KITCHEN'
  final String waiterId;
  final String waiterName;
  final String orderSource; // 'Dine-In' | 'Delivery' | 'Pick Up' | 'Advance Order' | 'QR Self-Order'
  final List<KOTItem> items;
  KOTStatus status;
  final DateTime createdAt;

  KOTTicket({
    required this.id,
    required this.orderId,
    required this.tableNumber,
    this.destination = 'KITCHEN',
    this.waiterId = '',
    this.waiterName = 'Staff',
    this.orderSource = 'Dine-In',
    required this.items,
    this.status = KOTStatus.pending,
    required this.createdAt,
  });

  KOTTicket copyWith({
    String? tableNumber,
    String? waiterId,
    String? waiterName,
    KOTStatus? status,
  }) {
    return KOTTicket(
      id: id,
      orderId: orderId,
      tableNumber: tableNumber ?? this.tableNumber,
      destination: destination,
      waiterId: waiterId ?? this.waiterId,
      waiterName: waiterName ?? this.waiterName,
      orderSource: orderSource,
      items: items,
      status: status ?? this.status,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'orderId': orderId,
        'tableNumber': tableNumber,
        'destination': destination,
        if (waiterId.isNotEmpty) 'waiterId': waiterId,
        'waiterName': waiterName,
        'orderSource': orderSource,
        'items': items.map((e) => e.toMap()).toList(),
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory KOTTicket.fromMap(Map<String, dynamic> map) => KOTTicket(
        id: map['id'] ?? '',
        orderId: map['orderId'] ?? '',
        tableNumber: map['tableNumber'] ?? 'Table 1',
        destination: 'KITCHEN',
        waiterId: map['waiterId']?.toString() ?? '',
        waiterName: map['waiterName'] ?? 'Staff',
        orderSource: map['orderSource'] ?? 'Dine-In',
        items: (map['items'] as List<dynamic>? ?? [])
            .map((e) => KOTItem.fromMap(Map<String, dynamic>.from(e)))
            .toList(),
        status: KOTStatus.values.firstWhere(
          (s) => s.name == map['status'],
          orElse: () => KOTStatus.pending,
        ),
        createdAt: DateTime.tryParse(map['createdAt'] ?? '') ?? DateTime.now(),
      );
}

class HeldOrder {
  final String id;
  final String tableNumber;
  final String orderType;
  final int paxCount;
  final String customerName;
  final String customerPhone;
  final String waiterId;
  final String waiterName;
  final String note;
  final List<Map<String, dynamic>> items;
  final DateTime heldAt;

  HeldOrder({
    required this.id,
    required this.tableNumber,
    this.orderType = 'Dine In',
    this.paxCount = 2,
    this.customerName = '',
    this.customerPhone = '',
    this.waiterId = '',
    this.waiterName = 'Staff',
    this.note = '',
    required this.items,
    required this.heldAt,
  });

  double get estimatedTotal => items.fold<double>(
        0.0,
        (s, e) =>
            s +
            ((e['price'] as num?)?.toDouble() ?? 0.0) *
                ((e['quantity'] as num?)?.toInt() ?? 1),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'tableNumber': tableNumber,
        'orderType': orderType,
        'paxCount': paxCount,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'waiterId': waiterId,
        'waiterName': waiterName,
        'note': note,
        'items': items,
        'heldAt': heldAt.toIso8601String(),
      };

  factory HeldOrder.fromMap(Map<String, dynamic> map) => HeldOrder(
        id: map['id']?.toString() ?? '',
        tableNumber: map['tableNumber']?.toString() ?? 'Table 1',
        orderType: map['orderType']?.toString() ?? 'Dine In',
        paxCount: (map['paxCount'] as num?)?.toInt() ?? 2,
        customerName: map['customerName']?.toString() ?? '',
        customerPhone: map['customerPhone']?.toString() ?? '',
        waiterId: map['waiterId']?.toString() ?? '',
        waiterName: map['waiterName']?.toString() ?? 'Staff',
        note: map['note']?.toString() ?? '',
        items: (map['items'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
        heldAt: DateTime.tryParse(map['heldAt']?.toString() ?? '') ??
            DateTime.now(),
      );
}

class BillOrder {
  final String id;
  final String section; // 'restaurant'
  final String tableNumber;
  final String orderType; // 'Dine In' | 'Delivery' | 'Pick Up' | 'Advance Order'
  final int paxCount;
  final List<Map<String, dynamic>> items;
  final double subtotal;
  final double discountAmount;
  final String discountLabel;
  final String discountReason;
  final String discountScope; // 'All' | <category> | 'BOGO'
  final double cgst;
  final double sgst;
  final double serviceCharge;
  final double total;
  final String paymentMethod; // 'Open' | 'Cash' | 'UPI' | 'Card' | 'Part' | 'Split' | 'Due' | 'Complimentary'
  final String splitSummary;
  final Map<String, double> paymentBreakdown;
  final double dueAmount;
  final String cashierName;
  final String waiterId;
  final String waiterName;
  final String customerName;
  final String customerPhone;
  final String deliveryAddress;
  final String deliveryRider;
  final int prepMinutes;
  final DateTime? scheduledFor;
  final double advancePaidAmount;
  final int loyaltyPointsRedeemed;
  final int loyaltyPointsEarned;
  final bool isBillPrinted;
  final int billPrintCount;
  final bool isModified;
  final bool isComplimentary;
  final String returnReason;
  final double refundAmount;
  final String status; // 'open' | 'paid' | 'due' | 'returned'
  final DateTime createdAt;
  final DateTime? settledAt;
  bool syncedToFirebase;

  BillOrder({
    required this.id,
    this.section = 'restaurant',
    required this.tableNumber,
    this.orderType = 'Dine In',
    this.paxCount = 2,
    required this.items,
    required this.subtotal,
    this.discountAmount = 0.0,
    this.discountLabel = '',
    this.discountReason = '',
    this.discountScope = 'All',
    required this.cgst,
    required this.sgst,
    required this.serviceCharge,
    required this.total,
    required this.paymentMethod,
    this.splitSummary = 'Full Bill',
    this.paymentBreakdown = const {},
    this.dueAmount = 0.0,
    required this.cashierName,
    this.waiterId = '',
    this.waiterName = 'Waiter',
    this.customerName = '',
    this.customerPhone = '',
    this.deliveryAddress = '',
    this.deliveryRider = '',
    this.prepMinutes = 0,
    this.scheduledFor,
    this.advancePaidAmount = 0.0,
    this.loyaltyPointsRedeemed = 0,
    this.loyaltyPointsEarned = 0,
    this.isBillPrinted = false,
    this.billPrintCount = 0,
    this.isModified = false,
    this.isComplimentary = false,
    this.returnReason = '',
    this.refundAmount = 0.0,
    this.status = 'paid',
    required this.createdAt,
    this.settledAt,
    this.syncedToFirebase = false,
  });

  bool get isOpen => status == 'open';
  bool get isDue => status == 'due' || dueAmount > 0.01;
  bool get isReturned => status == 'returned';
  bool get isPaid => status == 'paid';

  BillOrder copyWith({
    String? tableNumber,
    String? orderType,
    int? paxCount,
    List<Map<String, dynamic>>? items,
    double? subtotal,
    double? discountAmount,
    String? discountLabel,
    String? discountReason,
    String? discountScope,
    double? cgst,
    double? sgst,
    double? serviceCharge,
    double? total,
    String? paymentMethod,
    String? splitSummary,
    Map<String, double>? paymentBreakdown,
    double? dueAmount,
    String? cashierName,
    String? waiterId,
    String? waiterName,
    String? customerName,
    String? customerPhone,
    String? deliveryAddress,
    String? deliveryRider,
    int? prepMinutes,
    DateTime? scheduledFor,
    double? advancePaidAmount,
    int? loyaltyPointsRedeemed,
    int? loyaltyPointsEarned,
    bool? isBillPrinted,
    int? billPrintCount,
    bool? isModified,
    bool? isComplimentary,
    String? returnReason,
    double? refundAmount,
    String? status,
    DateTime? settledAt,
    bool? syncedToFirebase,
  }) {
    return BillOrder(
      id: id,
      section: section,
      tableNumber: tableNumber ?? this.tableNumber,
      orderType: orderType ?? this.orderType,
      paxCount: paxCount ?? this.paxCount,
      items: items ?? this.items,
      subtotal: subtotal ?? this.subtotal,
      discountAmount: discountAmount ?? this.discountAmount,
      discountLabel: discountLabel ?? this.discountLabel,
      discountReason: discountReason ?? this.discountReason,
      discountScope: discountScope ?? this.discountScope,
      cgst: cgst ?? this.cgst,
      sgst: sgst ?? this.sgst,
      serviceCharge: serviceCharge ?? this.serviceCharge,
      total: total ?? this.total,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      splitSummary: splitSummary ?? this.splitSummary,
      paymentBreakdown: paymentBreakdown ?? this.paymentBreakdown,
      dueAmount: dueAmount ?? this.dueAmount,
      cashierName: cashierName ?? this.cashierName,
      waiterId: waiterId ?? this.waiterId,
      waiterName: waiterName ?? this.waiterName,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      deliveryAddress: deliveryAddress ?? this.deliveryAddress,
      deliveryRider: deliveryRider ?? this.deliveryRider,
      prepMinutes: prepMinutes ?? this.prepMinutes,
      scheduledFor: scheduledFor ?? this.scheduledFor,
      advancePaidAmount: advancePaidAmount ?? this.advancePaidAmount,
      loyaltyPointsRedeemed:
          loyaltyPointsRedeemed ?? this.loyaltyPointsRedeemed,
      loyaltyPointsEarned: loyaltyPointsEarned ?? this.loyaltyPointsEarned,
      isBillPrinted: isBillPrinted ?? this.isBillPrinted,
      billPrintCount: billPrintCount ?? this.billPrintCount,
      isModified: isModified ?? this.isModified,
      isComplimentary: isComplimentary ?? this.isComplimentary,
      returnReason: returnReason ?? this.returnReason,
      refundAmount: refundAmount ?? this.refundAmount,
      status: status ?? this.status,
      createdAt: createdAt,
      settledAt: settledAt ?? this.settledAt,
      syncedToFirebase: syncedToFirebase ?? this.syncedToFirebase,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'section': section,
        'tableNumber': tableNumber,
        'orderType': orderType,
        'paxCount': paxCount,
        'items': items,
        'subtotal': subtotal,
        'discountAmount': discountAmount,
        'discountLabel': discountLabel,
        if (discountReason.isNotEmpty) 'discountReason': discountReason,
        'discountScope': discountScope,
        'cgst': cgst,
        'sgst': sgst,
        'serviceCharge': serviceCharge,
        'total': total,
        'paymentMethod': paymentMethod,
        'splitSummary': splitSummary,
        if (paymentBreakdown.isNotEmpty) 'paymentBreakdown': paymentBreakdown,
        if (dueAmount > 0) 'dueAmount': dueAmount,
        'cashierName': cashierName,
        if (waiterId.isNotEmpty) 'waiterId': waiterId,
        'waiterName': waiterName,
        'customerName': customerName,
        'customerPhone': customerPhone,
        if (deliveryAddress.isNotEmpty) 'deliveryAddress': deliveryAddress,
        if (deliveryRider.isNotEmpty) 'deliveryRider': deliveryRider,
        if (prepMinutes > 0) 'prepMinutes': prepMinutes,
        if (scheduledFor != null)
          'scheduledFor': scheduledFor!.toIso8601String(),
        if (advancePaidAmount > 0) 'advancePaidAmount': advancePaidAmount,
        'loyaltyPointsRedeemed': loyaltyPointsRedeemed,
        'loyaltyPointsEarned': loyaltyPointsEarned,
        'isBillPrinted': isBillPrinted,
        'billPrintCount': billPrintCount,
        'isModified': isModified,
        'isComplimentary': isComplimentary,
        if (returnReason.isNotEmpty) 'returnReason': returnReason,
        if (refundAmount > 0) 'refundAmount': refundAmount,
        'status': status,
        'createdAt': createdAt.toIso8601String(),
        if (settledAt != null) 'settledAt': settledAt!.toIso8601String(),
        'syncedToFirebase': syncedToFirebase,
      };

  factory BillOrder.fromMap(Map<String, dynamic> map) {
    final rawBreakdown = map['paymentBreakdown'];
    final breakdown = <String, double>{};
    if (rawBreakdown is Map) {
      rawBreakdown.forEach((k, v) {
        breakdown[k.toString()] = (v as num?)?.toDouble() ?? 0.0;
      });
    }
    return BillOrder(
      id: map['id'] ?? '',
      section: 'restaurant',
      tableNumber: map['tableNumber'] ?? 'Table 1',
      orderType: map['orderType']?.toString() ?? 'Dine In',
      paxCount: (map['paxCount'] as num?)?.toInt() ?? 2,
      items: (map['items'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
      subtotal: (map['subtotal'] as num?)?.toDouble() ?? 0.0,
      discountAmount: (map['discountAmount'] as num?)?.toDouble() ?? 0.0,
      discountLabel: map['discountLabel']?.toString() ?? '',
      discountReason: map['discountReason']?.toString() ?? '',
      discountScope: map['discountScope']?.toString() ?? 'All',
      cgst: (map['cgst'] as num?)?.toDouble() ?? 0.0,
      sgst: (map['sgst'] as num?)?.toDouble() ?? 0.0,
      serviceCharge: (map['serviceCharge'] as num?)?.toDouble() ?? 0.0,
      total: (map['total'] as num?)?.toDouble() ?? 0.0,
      paymentMethod: map['paymentMethod'] ?? 'Cash',
      splitSummary: map['splitSummary'] ?? 'Full Bill',
      paymentBreakdown: breakdown,
      dueAmount: (map['dueAmount'] as num?)?.toDouble() ?? 0.0,
      cashierName: map['cashierName'] ?? 'Staff',
      waiterId: map['waiterId']?.toString() ?? '',
      waiterName: map['waiterName'] ?? map['cashierName'] ?? 'Waiter',
      customerName: map['customerName']?.toString() ?? '',
      customerPhone: map['customerPhone']?.toString() ?? '',
      deliveryAddress: map['deliveryAddress']?.toString() ?? '',
      deliveryRider: map['deliveryRider']?.toString() ?? '',
      prepMinutes: (map['prepMinutes'] as num?)?.toInt() ?? 0,
      scheduledFor: map['scheduledFor'] != null
          ? DateTime.tryParse(map['scheduledFor'].toString())
          : null,
      advancePaidAmount: (map['advancePaidAmount'] as num?)?.toDouble() ?? 0.0,
      loyaltyPointsRedeemed:
          (map['loyaltyPointsRedeemed'] as num?)?.toInt() ?? 0,
      loyaltyPointsEarned: (map['loyaltyPointsEarned'] as num?)?.toInt() ?? 0,
      isBillPrinted: map['isBillPrinted'] ?? false,
      billPrintCount: (map['billPrintCount'] as num?)?.toInt() ?? 0,
      isModified: map['isModified'] ?? false,
      isComplimentary: map['isComplimentary'] ?? false,
      returnReason: map['returnReason']?.toString() ?? '',
      refundAmount: (map['refundAmount'] as num?)?.toDouble() ?? 0.0,
      status: map['status'] ?? 'paid',
      createdAt: DateTime.tryParse(map['createdAt'] ?? '') ?? DateTime.now(),
      settledAt: map['settledAt'] != null
          ? DateTime.tryParse(map['settledAt'])
          : null,
      syncedToFirebase: map['syncedToFirebase'] ?? false,
    );
  }
}

class RawIngredient {
  final String id;
  final String name;
  final double stockLeft;
  final double reorderLevel;
  final String unit; // 'kg' | 'ltr' | 'pcs'
  final double costPerUnit;

  RawIngredient({
    required this.id,
    required this.name,
    required this.stockLeft,
    required this.reorderLevel,
    required this.unit,
    this.costPerUnit = 0.0,
  });

  bool get isLow => stockLeft <= reorderLevel;

  bool get isLowStock => stockLeft <= reorderLevel;

  RawIngredient copyWith({
    String? name,
    double? stockLeft,
    double? reorderLevel,
    String? unit,
    double? costPerUnit,
  }) =>
      RawIngredient(
        id: id,
        name: name ?? this.name,
        stockLeft: stockLeft ?? this.stockLeft,
        reorderLevel: reorderLevel ?? this.reorderLevel,
        unit: unit ?? this.unit,
        costPerUnit: costPerUnit ?? this.costPerUnit,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'stockLeft': stockLeft,
        'reorderLevel': reorderLevel,
        'unit': unit,
        'costPerUnit': costPerUnit,
      };

  factory RawIngredient.fromMap(Map<String, dynamic> map) => RawIngredient(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        stockLeft: (map['stockLeft'] as num?)?.toDouble() ?? 0.0,
        reorderLevel: (map['reorderLevel'] as num?)?.toDouble() ?? 5.0,
        unit: map['unit']?.toString() ?? 'kg',
        costPerUnit: (map['costPerUnit'] as num?)?.toDouble() ?? 0.0,
      );
}

class Vendor {
  final String id;
  final String name;
  final String phone;
  final String gstin;
  final String category;

  Vendor({
    required this.id,
    required this.name,
    required this.phone,
    this.gstin = '',
    this.category = 'Kitchen Supplies',
  });

  Vendor copyWith({
    String? name,
    String? phone,
    String? gstin,
    String? category,
  }) =>
      Vendor(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        gstin: gstin ?? this.gstin,
        category: category ?? this.category,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'gstin': gstin,
        'category': category,
      };

  factory Vendor.fromMap(Map<String, dynamic> map) => Vendor(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? '',
        phone: map['phone']?.toString() ?? '',
        gstin: map['gstin']?.toString() ?? '',
        category: map['category']?.toString() ?? 'Kitchen Supplies',
      );
}

class PurchaseOrder {
  final String id;
  final String vendorId;
  final String vendorName;
  final String invoiceNo;
  final String ingredientId;
  final String ingredientName;
  final double quantity;
  final String unit;
  final double unitCost;
  final double gstAmount;
  final double totalCost;
  final DateTime createdAt;

  PurchaseOrder({
    required this.id,
    required this.vendorId,
    required this.vendorName,
    required this.invoiceNo,
    required this.ingredientId,
    required this.ingredientName,
    required this.quantity,
    required this.unit,
    required this.unitCost,
    required this.gstAmount,
    required this.totalCost,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'vendorId': vendorId,
        'vendorName': vendorName,
        'invoiceNo': invoiceNo,
        'ingredientId': ingredientId,
        'ingredientName': ingredientName,
        'quantity': quantity,
        'unit': unit,
        'unitCost': unitCost,
        'gstAmount': gstAmount,
        'totalCost': totalCost,
        'createdAt': createdAt.toIso8601String(),
      };

  factory PurchaseOrder.fromMap(Map<String, dynamic> map) => PurchaseOrder(
        id: map['id']?.toString() ?? '',
        vendorId: map['vendorId']?.toString() ?? '',
        vendorName: map['vendorName']?.toString() ?? '',
        invoiceNo: map['invoiceNo']?.toString() ?? '',
        ingredientId: map['ingredientId']?.toString() ?? '',
        ingredientName: map['ingredientName']?.toString() ?? '',
        quantity: (map['quantity'] as num?)?.toDouble() ?? 0.0,
        unit: map['unit']?.toString() ?? 'kg',
        unitCost: (map['unitCost'] as num?)?.toDouble() ?? 0.0,
        gstAmount: (map['gstAmount'] as num?)?.toDouble() ?? 0.0,
        totalCost: (map['totalCost'] as num?)?.toDouble() ?? 0.0,
        createdAt: DateTime.tryParse(map['createdAt'] ?? '') ?? DateTime.now(),
      );
}

class CustomerProfile {
  final String id;
  final String name;
  final String phone;
  final int visits;
  final double totalSpent;
  final int loyaltyPoints;
  final DateTime lastVisit;

  CustomerProfile({
    required this.id,
    required this.name,
    required this.phone,
    this.visits = 0,
    this.totalSpent = 0.0,
    this.loyaltyPoints = 0,
    required this.lastVisit,
  });

  CustomerProfile copyWith({
    String? name,
    String? phone,
    int? visits,
    double? totalSpent,
    int? loyaltyPoints,
    DateTime? lastVisit,
  }) =>
      CustomerProfile(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        visits: visits ?? this.visits,
        totalSpent: totalSpent ?? this.totalSpent,
        loyaltyPoints: loyaltyPoints ?? this.loyaltyPoints,
        lastVisit: lastVisit ?? this.lastVisit,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'visits': visits,
        'totalSpent': totalSpent,
        'loyaltyPoints': loyaltyPoints,
        'lastVisit': lastVisit.toIso8601String(),
      };

  factory CustomerProfile.fromMap(Map<String, dynamic> map) => CustomerProfile(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? 'Guest',
        phone: map['phone']?.toString() ?? '',
        visits: (map['visits'] as num?)?.toInt() ?? 0,
        totalSpent: (map['totalSpent'] as num?)?.toDouble() ?? 0.0,
        loyaltyPoints: (map['loyaltyPoints'] as num?)?.toInt() ?? 0,
        lastVisit: DateTime.tryParse(map['lastVisit'] ?? '') ?? DateTime.now(),
      );
}

class PromoCoupon {
  final String code;
  final String type; // 'percent' | 'flat'
  final double value;
  final double minOrderAmount;
  final bool isActive;

  const PromoCoupon({
    required this.code,
    required this.type,
    required this.value,
    this.minOrderAmount = 0.0,
    this.isActive = true,
  });

  Map<String, dynamic> toMap() => {
        'code': code,
        'type': type,
        'value': value,
        'minOrderAmount': minOrderAmount,
        'isActive': isActive,
      };

  factory PromoCoupon.fromMap(Map<String, dynamic> map) => PromoCoupon(
        code: map['code']?.toString() ?? '',
        type: map['type']?.toString() ?? 'percent',
        value: (map['value'] as num?)?.toDouble() ?? 0.0,
        minOrderAmount: (map['minOrderAmount'] as num?)?.toDouble() ?? 0.0,
        isActive: map['isActive'] ?? true,
      );
}

class TableReservation {
  final String id;
  final String guestName;
  final String phone;
  final int partySize;
  final String tableNumber;
  final String timeSlot;
  final String status; // 'Waiting' | 'Confirmed' | 'Seated' | 'Cancelled'
  final String notes;
  final DateTime createdAt;

  TableReservation({
    required this.id,
    required this.guestName,
    required this.phone,
    required this.partySize,
    required this.tableNumber,
    required this.timeSlot,
    this.status = 'Waiting',
    this.notes = '',
    required this.createdAt,
  });

  TableReservation copyWith({
    String? guestName,
    String? phone,
    int? partySize,
    String? tableNumber,
    String? timeSlot,
    String? status,
    String? notes,
  }) =>
      TableReservation(
        id: id,
        guestName: guestName ?? this.guestName,
        phone: phone ?? this.phone,
        partySize: partySize ?? this.partySize,
        tableNumber: tableNumber ?? this.tableNumber,
        timeSlot: timeSlot ?? this.timeSlot,
        status: status ?? this.status,
        notes: notes ?? this.notes,
        createdAt: createdAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'guestName': guestName,
        'phone': phone,
        'partySize': partySize,
        'tableNumber': tableNumber,
        'timeSlot': timeSlot,
        'status': status,
        'notes': notes,
        'createdAt': createdAt.toIso8601String(),
      };

  factory TableReservation.fromMap(Map<String, dynamic> map) =>
      TableReservation(
        id: map['id']?.toString() ?? '',
        guestName: map['guestName']?.toString() ?? '',
        phone: map['phone']?.toString() ?? '',
        partySize: (map['partySize'] as num?)?.toInt() ?? 2,
        tableNumber: map['tableNumber']?.toString() ?? 'Unassigned',
        timeSlot: map['timeSlot']?.toString() ?? 'Now',
        status: map['status']?.toString() ?? 'Waiting',
        notes: map['notes']?.toString() ?? '',
        createdAt: DateTime.tryParse(map['createdAt'] ?? '') ?? DateTime.now(),
      );
}

class RestaurantSettings {
  final String restaurantName;
  final String tagline;
  final String address;
  final String phone;
  final String gstin;
  final String upiId;
  final String upiPayeeName;

  const RestaurantSettings({
    this.restaurantName = 'DEYVEE HOTEL',
    this.tagline = 'Family Dining | Dine-In & Takeaway',
    this.address = 'M.G. Road, Kochi, Kerala 682016',
    this.phone = '+91 484 235 8899',
    this.gstin = '32AABCD7890E1Z2',
    this.upiId = 'deyveehotel@upi',
    this.upiPayeeName = 'Deyvee Hotel Restaurant',
  });

  RestaurantSettings copyWith({
    String? restaurantName,
    String? tagline,
    String? address,
    String? phone,
    String? gstin,
    String? upiId,
    String? upiPayeeName,
  }) =>
      RestaurantSettings(
        restaurantName: restaurantName ?? this.restaurantName,
        tagline: tagline ?? this.tagline,
        address: address ?? this.address,
        phone: phone ?? this.phone,
        gstin: gstin ?? this.gstin,
        upiId: upiId ?? this.upiId,
        upiPayeeName: upiPayeeName ?? this.upiPayeeName,
      );

  Map<String, dynamic> toMap() => {
        'restaurantName': restaurantName,
        'tagline': tagline,
        'address': address,
        'phone': phone,
        'gstin': gstin,
        'upiId': upiId,
        'upiPayeeName': upiPayeeName,
      };

  factory RestaurantSettings.fromMap(Map<String, dynamic> map) =>
      RestaurantSettings(
        restaurantName: map['restaurantName']?.toString() ?? 'DEYVEE HOTEL',
        tagline:
            map['tagline']?.toString() ?? 'Family Dining | Dine-In & Takeaway',
        address: map['address']?.toString() ?? '',
        phone: map['phone']?.toString() ?? '',
        gstin: map['gstin']?.toString() ?? '',
        upiId: map['upiId']?.toString() ?? 'deyveehotel@upi',
        upiPayeeName:
            map['upiPayeeName']?.toString() ?? 'Deyvee Hotel Restaurant',
      );
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final String type; // 'low_stock' | 'ai_reorder' | 'kot' | 'kot_preparing' | 'kot_ready' | 'sync' | 'qr_order'
  final String targetUserId; // Non-empty = targeted to specific waiter/staff member
  final String tableNumber;
  final DateTime createdAt;
  bool isRead;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.targetUserId = '',
    this.tableNumber = '',
    required this.createdAt,
    this.isRead = false,
  });

  bool isVisibleTo(AppUser? user) {
    if (user == null) return false;
    if (user.role == UserRole.admin ||
        user.role == UserRole.superAdmin ||
        user.role == UserRole.billing) {
      return true;
    }
    if (targetUserId.isNotEmpty) {
      return targetUserId == user.id;
    }
    return true;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'body': body,
        'type': type,
        if (targetUserId.isNotEmpty) 'targetUserId': targetUserId,
        if (tableNumber.isNotEmpty) 'tableNumber': tableNumber,
        'createdAt': createdAt.toIso8601String(),
        'isRead': isRead,
      };

  factory AppNotification.fromMap(Map<String, dynamic> map) => AppNotification(
        id: map['id'] ?? '',
        title: map['title'] ?? '',
        body: map['body'] ?? '',
        type: map['type'] ?? 'low_stock',
        targetUserId: map['targetUserId']?.toString() ?? '',
        tableNumber: map['tableNumber']?.toString() ?? '',
        createdAt: DateTime.tryParse(map['createdAt'] ?? '') ?? DateTime.now(),
        isRead: map['isRead'] ?? false,
      );
}

class DailyExpenseItem {
  final String id;
  final String title;
  final String voucherNo;
  final double amount;
  final DateTime createdAt;

  DailyExpenseItem({
    String? id,
    required this.title,
    required this.voucherNo,
    required this.amount,
    DateTime? createdAt,
  })  : id = id ?? voucherNo,
        createdAt = createdAt ?? DateTime.now();

  DailyExpenseItem copyWith({
    String? title,
    String? voucherNo,
    double? amount,
    DateTime? createdAt,
  }) {
    return DailyExpenseItem(
      id: id,
      title: title ?? this.title,
      voucherNo: voucherNo ?? this.voucherNo,
      amount: amount ?? this.amount,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'voucherNo': voucherNo,
        'amount': amount,
        'createdAt': createdAt.toIso8601String(),
      };

  factory DailyExpenseItem.fromMap(Map<String, dynamic> map) => DailyExpenseItem(
        id: map['id']?.toString(),
        title: map['title'] ?? '',
        voucherNo: map['voucherNo'] ?? '',
        amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
        createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? ''),
      );
}

class DailySettlementSheet {
  final DateTime date;
  final double openingBalance;
  final double dineInFoodSales;
  final double takeawaySales;
  final double beveragesDessertsSales;
  final double discountsTotal;
  final double taxAndServiceCollected;
  final double cardReceived;
  final double gpayReceived;
  final double complimentaryNC;
  final List<DailyExpenseItem> expenses;

  DailySettlementSheet({
    required this.date,
    this.openingBalance = 15000.00,
    required this.dineInFoodSales,
    required this.takeawaySales,
    required this.beveragesDessertsSales,
    this.discountsTotal = 0.00,
    this.taxAndServiceCollected = 0.00,
    required this.cardReceived,
    required this.gpayReceived,
    this.complimentaryNC = 0.00,
    required this.expenses,
  });

  double get netFoodSales =>
      (dineInFoodSales + takeawaySales + beveragesDessertsSales - discountsTotal)
          .clamp(0.0, double.infinity);

  double get totalRevenue => netFoodSales + taxAndServiceCollected;

  double get totalNonCash => cardReceived + gpayReceived + complimentaryNC;

  double get totalExpenses => expenses.fold(0.0, (sum, e) => sum + e.amount);

  double get netCashCollected =>
      (totalRevenue - totalNonCash).clamp(0, double.infinity);

  double get closingBalance =>
      openingBalance + netCashCollected - totalExpenses;
}

class ReorderSuggestion {
  final Product product;
  final double estimatedDaysLeft;
  final int suggestedReorderAmount;
  final String urgency; // 'CRITICAL' | 'LOW' | 'WATCH'
  final String reason;

  ReorderSuggestion({
    required this.product,
    required this.estimatedDaysLeft,
    required this.suggestedReorderAmount,
    required this.urgency,
    required this.reason,
  });
}

// ==================== DETAILED ADMIN ANALYTICS MODELS ====================

class DishSalesStat {
  final String name;
  final String category;
  final bool isVeg;
  final int unitsSold;
  final double revenue;

  DishSalesStat({
    required this.name,
    required this.category,
    required this.isVeg,
    required this.unitsSold,
    required this.revenue,
  });
}

class CategorySalesStat {
  final String category;
  final int unitsSold;
  final double revenue;
  final double sharePercent;

  CategorySalesStat({
    required this.category,
    required this.unitsSold,
    required this.revenue,
    required this.sharePercent,
  });
}

class TableSalesStat {
  final String tableNumber;
  final int orderCount;
  final int openOrdersCount;
  final double totalRevenue;
  final double averageBill;
  final bool hasOpenOrder;
  final double openAmount;
  final double netSales;
  final double discountsTotal;
  final double cgstTotal;
  final double sgstTotal;
  final double serviceChargeTotal;
  final double upiTotal;
  final double cashTotal;
  final double cardTotal;
  final double splitTotal;
  final double vegRevenue;
  final double nonVegRevenue;
  final int totalItemsSold;
  final List<DishSalesStat> dishes;
  final List<StaffSalesStat> staffBreakdown;
  final List<BillOrder> orders;

  TableSalesStat({
    required this.tableNumber,
    required this.orderCount,
    this.openOrdersCount = 0,
    required this.totalRevenue,
    required this.averageBill,
    required this.hasOpenOrder,
    required this.openAmount,
    this.netSales = 0.0,
    this.discountsTotal = 0.0,
    this.cgstTotal = 0.0,
    this.sgstTotal = 0.0,
    this.serviceChargeTotal = 0.0,
    this.upiTotal = 0.0,
    this.cashTotal = 0.0,
    this.cardTotal = 0.0,
    this.splitTotal = 0.0,
    this.vegRevenue = 0.0,
    this.nonVegRevenue = 0.0,
    this.totalItemsSold = 0,
    this.dishes = const [],
    this.staffBreakdown = const [],
    this.orders = const [],
  });

  double get totalTax => cgstTotal + sgstTotal;
  double get combinedExposure => totalRevenue + openAmount;
}

class StaffSalesStat {
  final String staffName;
  final int ordersHandled;
  final double totalBilled;

  StaffSalesStat({
    required this.staffName,
    required this.ordersHandled,
    required this.totalBilled,
  });
}

class TimeBucketStat {
  final String label;
  final double revenue;
  final int orderCount;

  TimeBucketStat({
    required this.label,
    required this.revenue,
    required this.orderCount,
  });
}

class DetailedAnalyticsReport {
  final String rangeLabel;
  final int totalOrders;
  final int paidOrdersCount;
  final int openOrdersCount;
  final double openOrdersTotal;
  final double grossRevenue;
  final double netSales;
  final double totalDiscounts;
  final double cgstTotal;
  final double sgstTotal;
  final double serviceChargeTotal;
  final double purchaseSpendTotal;
  final double averageOrderValue;
  final double dineInRevenue;
  final double takeawayRevenue;
  final double deliveryRevenue;
  final double pickupRevenue;
  final double advanceRevenue;
  final double qrRevenue;
  final double duePendingTotal;
  final int dueOrdersCount;
  final double returnsTotal;
  final int returnedOrdersCount;
  final double complimentaryTotal;
  final int complimentaryOrdersCount;
  final int reprintedBillsCount;
  final int modifiedBillsCount;
  final int cancelledKotsCount;
  final int avgTurnaroundMinutes;
  final double vegRevenue;
  final double nonVegRevenue;
  final double upiTotal;
  final double cashTotal;
  final double cardTotal;
  final double splitTotal;
  final List<DishSalesStat> topDishes;
  final List<CategorySalesStat> categoryBreakdown;
  final List<TableSalesStat> tablePerformance;
  final List<StaffSalesStat> staffPerformance;
  final List<TimeBucketStat> timeSeries;

  DetailedAnalyticsReport({
    required this.rangeLabel,
    required this.totalOrders,
    required this.paidOrdersCount,
    required this.openOrdersCount,
    required this.openOrdersTotal,
    required this.grossRevenue,
    required this.netSales,
    this.totalDiscounts = 0.0,
    required this.cgstTotal,
    required this.sgstTotal,
    required this.serviceChargeTotal,
    this.purchaseSpendTotal = 0.0,
    required this.averageOrderValue,
    required this.dineInRevenue,
    required this.takeawayRevenue,
    this.deliveryRevenue = 0.0,
    this.pickupRevenue = 0.0,
    this.advanceRevenue = 0.0,
    this.qrRevenue = 0.0,
    this.duePendingTotal = 0.0,
    this.dueOrdersCount = 0,
    this.returnsTotal = 0.0,
    this.returnedOrdersCount = 0,
    this.complimentaryTotal = 0.0,
    this.complimentaryOrdersCount = 0,
    this.reprintedBillsCount = 0,
    this.modifiedBillsCount = 0,
    this.cancelledKotsCount = 0,
    this.avgTurnaroundMinutes = 0,
    required this.vegRevenue,
    required this.nonVegRevenue,
    required this.upiTotal,
    required this.cashTotal,
    required this.cardTotal,
    required this.splitTotal,
    required this.topDishes,
    required this.categoryBreakdown,
    required this.tablePerformance,
    required this.staffPerformance,
    required this.timeSeries,
  });
}
