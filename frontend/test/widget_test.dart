import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:deviyee_hotel_restaurant/main.dart';
import 'package:deviyee_hotel_restaurant/models/models.dart';
import 'package:deviyee_hotel_restaurant/screens/billing_screen.dart';
import 'package:deviyee_hotel_restaurant/screens/crm_vendors_screen.dart';
import 'package:deviyee_hotel_restaurant/screens/inventory_screen.dart';
import 'package:deviyee_hotel_restaurant/screens/login_screen.dart';
import 'package:deviyee_hotel_restaurant/screens/pos_screen.dart';
import 'package:deviyee_hotel_restaurant/screens/reports_screen.dart';
import 'package:deviyee_hotel_restaurant/screens/settings_screen.dart';
import 'package:deviyee_hotel_restaurant/screens/settlement_screen.dart';
import 'package:deviyee_hotel_restaurant/services/pdf_export_service.dart';
import 'package:deviyee_hotel_restaurant/state/pos_store.dart';
import 'package:deviyee_hotel_restaurant/widgets/petpooja_dialogs.dart';
import 'package:deviyee_hotel_restaurant/widgets/receipt_dialog.dart';

void main() {
  test('POSStore exposes 5 default staff accounts (waiter1/waiter2/kitchen1/billing1/admin) and hides Super Admin',
      () async {
    final store = POSStore();

    expect(store.staffAccounts.length, 5);
    expect(store.staffAccounts.any((u) => u.role.isHidden), isFalse);
    expect(
      store.staffAccounts.map((u) => u.username).toSet(),
      {'waiter1', 'waiter2', 'kitchen1', 'billing1', 'admin'},
    );
    expect(
      store.staffAccounts.map((u) => u.role).toSet(),
      {UserRole.waiter, UserRole.kitchen, UserRole.billing, UserRole.admin},
    );

    final err = await store.loginWithCredentials(
      userId: 'root',
      password: '778899',
    );
    expect(err, isNull);
    expect(store.isSuperAdmin, isTrue);
    expect(store.currentUser?.role, UserRole.superAdmin);
  });

  test('Admin-only CRUD covers tables, dishes, pictures, categories, expenses, staff, and orders',
      () async {
    final store = POSStore();
    expect(
      await store.loginWithCredentials(userId: 'admin', password: 'Admin@123'),
      isNull,
    );

    // Dish CRUD + picture file path
    final dish = await store.addDish(
      name: 'Malabar Prawn Roast',
      price: 480,
      category: 'Seafood Specials',
      isVeg: false,
      stockLeft: 20,
      maxStock: 40,
      imageUrl: '/dish_images/malabar_prawn.jpg',
    );
    expect(dish, isNotNull);
    expect(dish!.imageUrl, '/dish_images/malabar_prawn.jpg');

    // Place an open table order on Table 2
    store.setTable('Table 2');
    store.addToCart(dish);
    final openOrder = await store.sendTableOrderToKitchen();
    expect(openOrder, isNotNull);

    // Rename Table 2 -> VIP Table 201 updates table list, activeTable, order & KOT
    expect(await store.renameTable('Table 2', 'VIP Table 201'), isTrue);
    expect(store.restaurantTables, contains('VIP Table 201'));
    expect(store.activeTable, 'VIP Table 201');
    expect(store.orders.first.tableNumber, 'VIP Table 201');
    expect(store.kots.first.tableNumber, 'VIP Table 201');

    // Rename & delete category
    expect(await store.renameCategory('Seafood Specials', 'Coastal Catch'),
        isTrue);
    expect(store.allProducts.first.category, 'Coastal Catch');
    expect(await store.deleteCategory('Coastal Catch'), isTrue);
    expect(store.allProducts.first.category, isNot('Coastal Catch'));

    // Edit dish name, price & picture
    expect(
      await store.updateDish(
        productId: dish.id,
        name: 'Royal Prawn Roast',
        price: 550,
        category: 'Kerala Specials',
        isVeg: false,
        stockLeft: 18,
        maxStock: 40,
        imageUrl: 'https://example.com/prawn.jpg',
      ),
      isTrue,
    );
    expect(store.allProducts.first.name, 'Royal Prawn Roast');
    expect(store.allProducts.first.price, 550);
    expect(store.allProducts.first.imageUrl, 'https://example.com/prawn.jpg');

    // Expense CRUD
    final initialExpCount = store.expenses.length;
    expect(
      await store.addExpense(
          title: 'Banana Leaves Bulk', voucherNo: 'V 200', amount: 450),
      isTrue,
    );
    expect(store.expenses.length, initialExpCount + 1);
    final addedExp = store.expenses.first;
    expect(
      await store.updateExpense(
        expenseId: addedExp.id,
        title: 'Banana Leaves & Spices',
        voucherNo: 'V 200',
        amount: 600,
      ),
      isTrue,
    );
    expect(store.expenses.first.amount, 600);
    expect(await store.deleteExpense(addedExp.id), isTrue);
    expect(store.expenses.length, initialExpCount);

    // Staff CRUD (User ID + Password, cannot use reserved root ID or delete last Admin)
    expect(
      await store.addStaff(
        username: 'waiter3',
        name: 'Third Waiter',
        email: 'waiter3@deyveehotel.in',
        role: UserRole.waiter,
        password: 'Waiter3@123',
      ),
      isTrue,
    );
    final thirdWaiter =
        store.staffAccounts.firstWhere((u) => u.username == 'waiter3');
    expect(thirdWaiter.verifySecret('Waiter3@123'), isTrue);
    expect(
      await store.updateStaff(
        userId: thirdWaiter.id,
        username: 'waiter3',
        name: 'Senior Waiter',
        email: 'waiter3@deyveehotel.in',
        role: UserRole.waiter,
        password: 'Waiter3@456',
      ),
      isTrue,
    );
    expect(
      store.staffAccounts
          .firstWhere((u) => u.id == thirdWaiter.id)
          .verifySecret('Waiter3@456'),
      isTrue,
    );
    expect(await store.deleteStaff(thirdWaiter.id), isTrue);

    // Order & KOT delete (deleting an order also removes its linked KOT cleanly)
    expect(await store.deleteOrder(openOrder!.id), isTrue);
    expect(store.orders, isEmpty);
    expect(store.kots, isEmpty);
  });

  test('Non-admin staff (Waiter, Kitchen, Billing) cannot perform Admin CRUD',
      () async {
    final store = POSStore();
    for (final creds in const [
      ('waiter1', 'Waiter1@123'),
      ('kitchen1', 'Kitchen@123'),
      ('billing1', 'Billing@123'),
    ]) {
      expect(
        await store.loginWithCredentials(
          userId: creds.$1,
          password: creds.$2,
        ),
        isNull,
      );
      expect(store.isAdmin, isFalse);
      expect(await store.addTable('X1'), isFalse);
      expect(await store.renameTable('Table 1', 'X1'), isFalse);
      expect(await store.removeTable('Table 1'), isFalse);
      expect(await store.addCategory('XCat'), isFalse);
      expect(await store.renameCategory('Curries', 'XCat'), isFalse);
      expect(
        await store.addDish(
          name: 'Blocked',
          price: 100,
          category: 'Curries',
          isVeg: true,
          stockLeft: 10,
          maxStock: 20,
        ),
        isNull,
      );
      expect(
        await store.addExpense(title: 'X', voucherNo: 'V', amount: 10),
        isFalse,
      );
      expect(
        await store.addStaff(
          name: 'X',
          email: 'x@x.in',
          role: UserRole.waiter,
          pin: '9898',
        ),
        isFalse,
      );
    }
  });

  test('Receipt & Detailed Analytics PDFs generate non-empty bytes', () async {
    final store = POSStore();
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');
    final report = store.buildAnalyticsReport('Today');
    final reportPdf = await PdfExportService.generateAnalyticsReportPdf(report);
    expect(reportPdf, isNotEmpty);

    final order = BillOrder(
      id: 'DHR-10001',
      tableNumber: 'Table 1',
      items: [
        {'name': 'Malabar Chicken Dum Biryani', 'quantity': 2, 'price': 260.0},
      ],
      subtotal: 520.0,
      cgst: 13.0,
      sgst: 13.0,
      serviceCharge: 0.0,
      total: 546.0,
      paymentMethod: 'UPI',
      cashierName: 'Billing Counter',
      createdAt: DateTime(2026, 12, 3, 14, 0),
    );
    final receiptPdf = await PdfExportService.generateReceiptPdf(
      order,
      settings: store.settings,
      upiUri: store.buildUpiPaymentUri(order.total),
    );
    expect(receiptPdf, isNotEmpty);

    final qrPosterPdf = await PdfExportService.generateTableQrPosterPdf(
      tableNumber: 'Table 1',
      qrData: 'https://deyveehotel.menu/?table=Table%201',
      settings: store.settings,
    );
    expect(qrPosterPdf, isNotEmpty);

    final kotPdf = await PdfExportService.generateKotPdf(
      KOTTicket(
        id: 'KOT-99',
        orderId: 'ORD-99',
        tableNumber: 'Table 1',
        waiterName: 'Waiter',
        orderSource: 'QR Self-Order',
        items: [
          KOTItem(
            name: 'Appam & Stew (Full)',
            quantity: 2,
            cookingNote: 'Less Spicy',
          ),
        ],
        createdAt: DateTime(2026, 12, 3, 14, 15),
      ),
    );
    expect(kotPdf, isNotEmpty);
  });

  test('Petpooja features: variants, addons, coupons, CRM loyalty, recipes, PO & transfer/merge',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');

    // Add raw ingredient + dish with variants, addons & recipe
    expect(
      await store.addRawIngredient(
        name: 'Fresh Seer Fish',
        stockLeft: 10.0,
        reorderLevel: 2.0,
        unit: 'kg',
        costPerUnit: 600,
      ),
      isTrue,
    );
    final fishIng = store.rawIngredients
        .firstWhere((r) => r.name == 'Fresh Seer Fish');

    final dish = await store.addDish(
      name: 'Seer Fish Tawa Fry',
      price: 420,
      category: 'Kerala Specials',
      isVeg: false,
      stockLeft: 25,
      maxStock: 50,
      variants: const [
        ProductVariant(name: 'Regular', price: 420),
        ProductVariant(name: 'Jumbo', price: 620),
      ],
      addons: const [
        ProductAddon(name: 'Extra Curry Leaves Tadka', price: 30),
      ],
      recipe: [
        RecipeIngredientUsage(ingredientId: fishIng.id, quantityPerServing: 0.4),
      ],
    );
    expect(dish, isNotNull);

    // Purchase order stocks up raw ingredient
    final po = await store.createPurchaseOrder(
      vendorId: store.vendors.first.id,
      invoiceNo: 'INV-900',
      ingredientId: fishIng.id,
      quantity: 5.0,
      unitCost: 580,
    );
    expect(po, isNotNull);
    final updatedFish =
        store.rawIngredients.firstWhere((r) => r.id == fishIng.id);
    expect(updatedFish.stockLeft, 15.0);

    // Add customized item with variant + addon + note and apply coupon + guest CRM
    store.setTable('Table 4');
    store.addToCart(
      dish!,
      variant: dish.variants.last, // 620
      addons: dish.addons, // +30 => 650 unit price
      note: 'Less Spicy',
    );
    expect(store.cartSubtotal, 650.0);
    expect(store.applyCouponCode('DEYVEE10'), isTrue); // 10% off => 65
    expect(store.cartDiscountAmount, 65.0);
    store.setCustomerForOrder(name: 'Arun Kumar', phone: '9847099999');

    final settled = await store.processCheckout(paymentMethod: 'UPI');
    expect(settled, isNotNull);
    expect(settled!.discountAmount, 65.0);
    expect(settled.loyaltyPointsEarned, greaterThan(0));
    final arun = store.findCustomerByPhone('9847099999');
    expect(arun, isNotNull);
    expect(arun!.visits, 1);

    // Raw ingredient deducted by 0.4 kg
    final afterFish =
        store.rawIngredients.firstWhere((r) => r.id == fishIng.id);
    expect(afterFish.stockLeft, closeTo(14.6, 0.001));

    // QR Self-order on Table 6, then Transfer Table 6 -> Table 7, and Merge with Table 8
    final qrOrder = await store.submitCustomerQROrder(
      tableNumber: 'Table 6',
      items: [CartItem(product: dish, quantity: 1)],
      guestName: 'Meera',
      guestPhone: '9847012345',
    );
    expect(qrOrder, isNotNull);
    expect(await store.transferTableOrder('Table 6', 'Table 7'), isTrue);
    expect(store.openOrderForTable('Table 6'), isNull);
    expect(store.openOrderForTable('Table 7'), isNotNull);

    store.setTable('Table 8');
    store.addToCart(dish);
    await store.sendTableOrderToKitchen();
    expect(await store.mergeTableOrders('Table 8', 'Table 7'), isTrue);
    expect(store.openOrderForTable('Table 8'), isNull);
    expect(store.openOrderForTable('Table 7')!.items.first['quantity'], 2);

    // Reservation queue
    final res = await store.addReservation(
      guestName: 'Suresh',
      phone: '9847000001',
      partySize: 4,
      tableNumber: 'AC Table 1',
      timeSlot: '8:30 PM',
    );
    expect(res, isNotNull);
    expect(await store.updateReservationStatus(res!.id, 'Seated'), isTrue);
    expect(store.activeTable, 'AC Table 1');
  });

  test('Shared snapshot sync transfers Waiter orders & KOTs to Kitchen store without overriding role',
      () async {
    final waiterStore = POSStore();
    waiterStore.seedDefaultsForTesting();
    await waiterStore.loginWithCredentials(
        userId: 'waiter1', password: 'Waiter1@123');

    waiterStore.setTable('Table 1');
    waiterStore.addToCart(waiterStore.allProducts.first);
    final sentOrder = await waiterStore.sendTableOrderToKitchen();
    expect(sentOrder, isNotNull);
    expect(waiterStore.kots.length, 1);

    // Kitchen opens on a separate browser instance and pulls snapshot
    final kitchenStore = POSStore();
    await kitchenStore.loginWithCredentials(
        userId: 'kitchen1', password: 'Kitchen@123');
    expect(kitchenStore.kots, isEmpty);

    await kitchenStore.applySharedSnapshot(
      waiterStore.exportSharedSnapshot(),
      revision: 1,
    );
    expect(kitchenStore.currentUser?.role, UserRole.kitchen);
    expect(kitchenStore.kots.length, 1);
    expect(kitchenStore.openOrders.length, 1);

    // Kitchen advances KOT -> Preparing -> Waiter syncs back
    await kitchenStore.advanceKOTStatus(kitchenStore.kots.first.id);
    expect(kitchenStore.kots.first.status, KOTStatus.preparing);

    await waiterStore.applySharedSnapshot(
      kitchenStore.exportSharedSnapshot(),
      revision: 2,
    );
    expect(waiterStore.currentUser?.role, UserRole.waiter);
    expect(waiterStore.kots.first.status, KOTStatus.preparing);
  });

  test('addItemsToTableOrder appends late/forgotten dishes to an open table without clearing unrelated cart',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(
        userId: 'billing1', password: 'Billing@123'); // Billing Counter

    final firstDish = store.allProducts[0];
    final forgottenDish = store.allProducts[1];

    // Table 3 already has an open running order
    store.setTable('Table 3');
    store.addToCart(firstDish);
    final openOrder = await store.sendTableOrderToKitchen();
    expect(openOrder, isNotNull);
    final initialTotal = openOrder!.total;

    // Staff is currently working on Table 5 cart in POS
    store.setTable('Table 5');
    store.addToCart(firstDish);

    // Quick-add forgotten dish to Table 3 from Billing / Open Tables dialog
    final updatedOrder = await store.addItemsToTableOrder(
      tableNumber: 'Table 3',
      items: [CartItem(product: forgottenDish, quantity: 2)],
    );
    expect(updatedOrder, isNotNull);
    expect(updatedOrder!.id, openOrder.id);
    expect(updatedOrder.total, greaterThan(initialTotal));
    expect(updatedOrder.items.length, 2);
    expect(store.kots.where((k) => k.orderId == openOrder.id).length, 2);

    // Active Table 5 cart remained untouched
    expect(store.activeTable, 'Table 5');
    expect(store.cart.length, 1);
  });

  test('Waiter table selection supports Existing Customer append and separate New Customer slot',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(
        userId: 'waiter1', password: 'Waiter1@123'); // Waiter

    final dishA = store.allProducts[0];
    final dishB = store.allProducts[1];

    // New Customer on empty Table 2 -> uses Table 2 directly
    final firstSlot = store.startNewCustomerOnTable('Table 2', guestName: 'Sita');
    expect(firstSlot, 'Table 2');
    store.addToCart(dishA);
    final firstOrder = await store.sendTableOrderToKitchen();
    expect(firstOrder, isNotNull);
    expect(firstOrder!.tableNumber, 'Table 2');

    // Existing Customer on Table 2 -> appends onto same open bill
    store.selectExistingCustomerOnTable('Table 2');
    store.addToCart(dishB);
    final updatedFirst = await store.sendTableOrderToKitchen();
    expect(updatedFirst!.id, firstOrder.id);
    expect(updatedFirst.items.length, 2);

    // New Customer on already-occupied Table 2 -> creates Table 2 (Guest 2) separately
    final secondSlot = store.startNewCustomerOnTable('Table 2', guestName: 'Vikram');
    expect(secondSlot, 'Table 2 (Guest 2)');
    store.addToCart(dishA);
    final secondOrder = await store.sendTableOrderToKitchen();
    expect(secondOrder, isNotNull);
    expect(secondOrder!.id, isNot(firstOrder.id));
    expect(secondOrder.tableNumber, 'Table 2 (Guest 2)');
    expect(store.openOrders.length, 2);
  });

  test('Detailed table-wise analytics breaks down payments, taxes, discounts, dishes, staff & guest slots',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(
        userId: 'admin', password: 'Admin@123'); // Admin

    final vegDish = store.allProducts.firstWhere((p) => p.isVeg);
    final nonVegDish = store.allProducts.firstWhere((p) => !p.isVeg);

    // 1) Settled UPI bill on Table 1 with DEYVEE10 coupon
    store.setTable('Table 1');
    store.addToCart(nonVegDish);
    expect(store.applyCouponCode('DEYVEE10'), isTrue);
    final bill1 = await store.processCheckout(paymentMethod: 'UPI');
    expect(bill1, isNotNull);

    // 2) Settled Cash bill on Table 1
    store.setTable('Table 1');
    store.addToCart(vegDish);
    final bill2 = await store.processCheckout(paymentMethod: 'Cash');
    expect(bill2, isNotNull);

    // 3) Currently running open order on Table 1
    store.setTable('Table 1');
    store.addToCart(vegDish);
    final open1 = await store.sendTableOrderToKitchen();
    expect(open1, isNotNull);

    // 4) Concurrent split guest slot on Table 1 (Guest 2)
    final guest2Table = store.startNewCustomerOnTable('Table 1', guestName: 'Meera');
    expect(guest2Table, 'Table 1 (Guest 2)');
    store.addToCart(nonVegDish);
    final openGuest2 = await store.sendTableOrderToKitchen();
    expect(openGuest2, isNotNull);

    final report = store.buildAnalyticsReport('Today');
    final t1 = report.tablePerformance.firstWhere((t) => t.tableNumber == 'Table 1');
    final t1Guest2 =
        report.tablePerformance.firstWhere((t) => t.tableNumber == 'Table 1 (Guest 2)');

    expect(t1.orderCount, 2);
    expect(t1.openOrdersCount, 1);
    expect(t1.hasOpenOrder, isTrue);
    expect(t1.totalRevenue, closeTo(bill1!.total + bill2!.total, 0.01));
    expect(t1.openAmount, closeTo(open1!.total, 0.01));
    expect(t1.upiTotal, closeTo(bill1.total, 0.01));
    expect(t1.cashTotal, closeTo(bill2.total, 0.01));
    expect(t1.discountsTotal, greaterThan(0));
    expect(t1.totalTax, greaterThan(0));
    expect(t1.vegRevenue, greaterThan(0));
    expect(t1.nonVegRevenue, greaterThan(0));
    expect(t1.totalItemsSold, 3);
    expect(t1.dishes.length, greaterThanOrEqualTo(2));
    expect(t1.staffBreakdown, isNotEmpty);
    expect(t1.orders.length, 3);

    expect(t1Guest2.hasOpenOrder, isTrue);
    expect(t1Guest2.openAmount, closeTo(openGuest2!.total, 0.01));
    expect(t1Guest2.dishes.single.name, nonVegDish.name);

    final pdfBytes = await PdfExportService.generateAnalyticsReportPdf(report);
    expect(pdfBytes, isNotEmpty);
  });

  testWidgets('Top header and Menu & Dishes filter card scroll out of view instead of sticking',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(
        userId: 'admin', password: 'Admin@123'); // Admin -> starts on Take Order (Menu)

    await tester.pumpWidget(
      ChangeNotifierProvider<POSStore>.value(
        value: store,
        child: const MaterialApp(
          home: MainLayout(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final headerStartTop =
        tester.getTopLeft(find.text('Deyvee Hotel Restaurant')).dy;
    final filterStartTop = tester.getTopLeft(find.text('Menu & Dishes')).dy;
    expect(headerStartTop, greaterThanOrEqualTo(0));
    expect(filterStartTop, greaterThan(headerStartTop));

    final menuScroll = find.descendant(
      of: find.byType(ProductGrid),
      matching: find.byType(CustomScrollView),
    );
    expect(menuScroll, findsOneWidget);

    // Scroll downward on ProductGrid -> MainLayout header AND Menu & Dishes scroll off
    await tester.drag(menuScroll, const Offset(0, -500));
    await tester.pumpAndSettle();

    final headerFinder = find.text('Deyvee Hotel Restaurant');
    expect(
      headerFinder.evaluate().isEmpty ||
          tester.getTopLeft(headerFinder).dy < 0,
      isTrue,
    );
    final filterFinder = find.text('Menu & Dishes');
    expect(
      filterFinder.evaluate().isEmpty ||
          tester.getTopLeft(filterFinder).dy < 0,
      isTrue,
    );
    // Dish grid content scrolled upward into clear view
    expect(find.text(store.products[4].name), findsOneWidget);
  });

  test('Base64 dish images are blocked and Internet-fluctuation failover continues operating cleanly',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');

    // Attempt to save base64 data URI -> sanitized away to null (never written to DB)
    final addedB64 = await store.addDish(
      name: 'No Base64 Test Dish',
      price: 180,
      category: 'Kerala Specials',
      isVeg: true,
      stockLeft: 10,
      maxStock: 20,
      imageUrl: 'data:image/png;base64,iVBORw0KGgo=',
    );
    expect(addedB64, isNotNull);
    expect(addedB64!.imageUrl, isNull);

    // Bundled asset path or PC LAN disk file path is preserved cleanly
    final addedAsset = await store.addDish(
      name: 'Bundled Photo Dish',
      price: 220,
      category: 'Kerala Specials',
      isVeg: true,
      stockLeft: 10,
      maxStock: 20,
      imageUrl: 'assets/images/25.jpg',
    );
    expect(addedAsset, isNotNull);
    expect(addedAsset!.imageUrl, 'assets/images/25.jpg');

    // Simulate internet fluctuation -> Wi-Fi/local failover keeps orders & settlement running
    store.localSync.setCustomLanHubUrl('http://192.168.1.50:8081');
    store.setSimulatedInternetDownForTesting(true);
    expect(store.transportMode, SyncTransportMode.wifiLanFailover);

    store.setTable('Table 9');
    store.addToCart(addedAsset);
    final openOrder = await store.sendTableOrderToKitchen();
    expect(openOrder, isNotNull);
    expect(store.kots.isNotEmpty, isTrue);

    final settled = await store.settleOpenOrder(
      openOrder!.id,
      paymentMethod: 'Cash',
    );
    expect(settled, isNotNull);
    expect(settled!.status, 'paid');

    // Snapshot never leaks data:image base64 strings
    final snap = store.exportSharedSnapshot();
    final snapProds = (snap['products'] as List).cast<Map<String, dynamic>>();
    expect(
      snapProds.any((p) => (p['imageUrl']?.toString() ?? '').startsWith('data:image')),
      isFalse,
    );
  });

  test('DEF-01/02/06/07/09/15/16 security, settlement tax math, stock restore & validation',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');

    // Coupon bounds (DEF-09)
    expect(
      await store.addCoupon(
        code: 'BADPCT',
        type: 'percent',
        value: 150,
        minOrderAmount: 100,
      ),
      isFalse,
    );
    expect(
      await store.addCoupon(
        code: 'BADMIN',
        type: 'flat',
        value: 50,
        minOrderAmount: -100,
      ),
      isFalse,
    );
    expect(
      await store.addCoupon(
        code: 'VALID15',
        type: 'percent',
        value: 15,
        minOrderAmount: 100,
      ),
      isTrue,
    );

    // Phone & reservation validations (DEF-15 / DEF-16)
    expect(POSStore.isValidOptionalPhone('invalid-phone-xyz'), isFalse);
    expect(POSStore.isValidOptionalPhone('abc'), isFalse);
    expect(POSStore.isValidOptionalPhone('9876543210'), isTrue);
    expect(POSStore.isValidOptionalPhone(''), isTrue);

    expect(
      await store.addReservation(
        guestName: 'Bad Party',
        phone: '9876543210',
        partySize: -5,
        tableNumber: 'Table 1',
        timeSlot: '8:00 PM',
      ),
      isNull,
    );
    final res = await store.addReservation(
      guestName: 'Arun Nair',
      phone: '9876543210',
      partySize: 4,
      tableNumber: 'Table 1',
      timeSlot: '8:00 PM',
    );
    expect(res, isNotNull);
    expect(
      await store.addReservation(
        guestName: 'Duplicate Slot',
        phone: '9876543211',
        partySize: 2,
        tableNumber: 'Table 1',
        timeSlot: '8:00 PM',
      ),
      isNull,
    );

    // Discounted settlement tax math (DEF-02)
    final item = store.allProducts.firstWhere((p) => p.price > 0);
    final startStock = item.stockLeft;
    store.setTable('Table 5');
    store.addToCart(item);
    store.setDiscount(type: 'percent', value: 10);
    final paidOrder = await store.processCheckout(paymentMethod: 'UPI');
    expect(paidOrder, isNotNull);
    expect(paidOrder!.discountAmount, closeTo(item.price * 0.10, 0.01));

    final sheet = store.dailySettlement;
    expect(sheet.discountsTotal, closeTo(paidOrder.discountAmount, 0.01));
    expect(sheet.netFoodSales,
        closeTo(paidOrder.subtotal - paidOrder.discountAmount, 0.01));
    expect(sheet.taxAndServiceCollected,
        closeTo(paidOrder.cgst + paidOrder.sgst + paidOrder.serviceCharge, 0.01));

    // Delete paid order restores portion stock (DEF-06)
    expect(await store.deleteOrder(paidOrder.id), isTrue);
    final afterRestore =
        store.allProducts.firstWhere((p) => p.id == item.id).stockLeft;
    expect(afterRestore, startStock);

    // Open running order appears in live KPI regardless of range filter (DEF-07)
    store.setTable('Table 3');
    store.addToCart(item);
    final openOrder = await store.sendTableOrderToKitchen();
    expect(openOrder, isNotNull);
    final report = store.buildAnalyticsReport('Today');
    expect(report.openOrdersCount, 1);
    expect(report.openOrdersTotal, closeTo(openOrder!.total, 0.01));
  });

  testWidgets('DEF-01 Login hides PINs and DEF-18 hides Jain Prep on Non-Veg dish',
      (tester) async {
    tester.view.physicalSize = const Size(1366, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = POSStore();
    store.seedDefaultsForTesting();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1111'), findsNothing);
    expect(find.text('4444'), findsNothing);
    expect(find.text('5555'), findsNothing);
    expect(find.text('3333'), findsNothing);
    expect(find.text('Admin / Owner'), findsNothing);

    // Submitting blank credentials must NOT log in
    await tester.tap(find.byKey(const ValueKey('login_submit_btn')));
    await tester.pumpAndSettle();
    expect(store.currentUser, isNull);
    expect(find.textContaining('User ID'), findsWidgets);

    // Non-veg modifier dialog hides Jain Prep
    final nonVeg = store.allProducts.firstWhere((p) => !p.isVeg);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(body: DishModifierDialog(product: nonVeg)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Jain Prep'), findsNothing);
    expect(find.text('Less Spicy'), findsOneWidget);
    expect(find.text('Extra Spicy'), findsOneWidget);
  });

  testWidgets('Mobile (390x844) and Compact Desktop (1366x768) key screens render without overflow',
      (tester) async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');

    // Compact desktop (1366x768) for Take Order Cart + Settlement Ledger
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    store.addToCart(store.allProducts.first);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: POSScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettlementScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Mobile (390x844) for Stock & Vendors, Admin & Sync, Reports & BI, and Tables & CRM
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: InventoryScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: ReportsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: CRMOpsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Narrow mobile (360x800) for Settlement & Reports & Billing
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettlementScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: BillingScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('P0-P3 guards: no double stock restore, User ID & password matching & input bounds',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();

    // Unknown user ID or wrong password must fail
    expect(
      await store.loginWithCredentials(
          userId: 'unknown_user', password: 'Admin@123'),
      isNotNull,
    );
    expect(store.currentUser, isNull);
    expect(
      await store.loginWithCredentials(userId: 'admin', password: 'WrongPass'),
      isNotNull,
    );
    expect(store.currentUser, isNull);
    expect(
      await store.loginWithCredentials(userId: 'admin', password: 'Admin@123'),
      isNull,
    );
    expect(store.currentUser?.username, 'admin');

    // Empty credentials error cleanly
    final emptyErr =
        await store.loginWithCredentials(userId: '', password: '');
    expect(emptyErr, contains('enter both'));
    final badEmailErr = await store.loginWithCredentials(
        userId: 'not-a-user', password: 'secret');
    expect(badEmailErr, isNot(contains('firebase_auth')));

    // Double stock restoration guard: delete KOT then delete Order
    final item = store.allProducts.first;
    final startStock = item.stockLeft;
    store.setTable('Table 4');
    store.addToCart(item);
    final openOrder = await store.sendTableOrderToKitchen();
    expect(openOrder, isNotNull);
    expect(store.allProducts.firstWhere((p) => p.id == item.id).stockLeft,
        startStock - 1);

    final linkedKot =
        store.kots.firstWhere((k) => k.orderId == openOrder!.id);
    expect(await store.deleteKOT(linkedKot.id), isTrue);
    expect(store.allProducts.firstWhere((p) => p.id == item.id).stockLeft,
        startStock);

    expect(await store.deleteOrder(openOrder!.id), isTrue);
    // Must stay at exact startStock (NOT startStock + 1)
    expect(store.allProducts.firstWhere((p) => p.id == item.id).stockLeft,
        startStock);

    // P1/P2 validation bounds
    expect(
      await store.addDish(
        name: 'Free Dish',
        price: 0,
        category: 'Kerala Specials',
        isVeg: true,
        stockLeft: 10,
        maxStock: 20,
      ),
      isNull,
    );
    expect(
      await store.addRawIngredient(
        name: 'Bad Ing',
        stockLeft: -5,
        reorderLevel: 5,
        unit: 'kg',
      ),
      isFalse,
    );
    expect(
      await store.addVendor(name: 'Bad Vendor', phone: 'abc'),
      isFalse,
    );
    expect(
      await store.updateRestaurantSettings(
        store.settings.copyWith(restaurantName: '   '),
      ),
      isFalse,
    );
    expect(
      await store.addCoupon(code: '0', type: 'flat', value: 10),
      isFalse,
    );
    expect(store.settings.gstin.isNotEmpty, isTrue);
  });

  testWidgets('Paid UPI receipt hides Scan to Pay via UPI prompt',
      (tester) async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');
    store.addToCart(store.allProducts.first);
    final paidOrder = await store.processCheckout(paymentMethod: 'UPI');
    expect(paidOrder, isNotNull);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(body: ReceiptPreviewDialog(order: paidOrder!)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Scan to Pay via UPI'), findsNothing);
    expect(find.textContaining('PAID'), findsOneWidget);
  });

  test('Board menu catalog, PO voiding, and exact 100.0% category share rounding',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');

    // All hotel board items are present with non-base64 asset photos
    for (final name in [
      'Meals (Oonu)',
      'Meals with Payasam',
      'Fish Curry (Meen Curry)',
      'Aaran Fish Curry',
      'Aaran Fish Fry (4 Pcs)',
      'Neymeen (Kingfish) Curry',
      'Chicken Fry',
      'Chicken Roast',
      'Parava Fish (Paarameen)',
      'Ayala (Mackerel)',
      'Kanavathoran (Squid Stir-Fry)',
      'Netholi (Anchovy Fry)',
      'Tea (Chaya)',
      'Coffee (Kaapi)',
      'Kattan Chaya (Black Tea)',
      'Kattan Kaapi (Black Coffee)',
      'Vada',
      'Dosa',
      'Appam',
      'Idli',
      'Idiyappam (String Hoppers)',
      'Porotta',
      'Chapathi',
      'Puttu, Kadala & Pazham',
      'Kadala Curry (Chickpea)',
      'Potato Curry',
      'Egg Curry',
      'Egg Roast',
      'Chicken Curry',
      'Chicken Thoran (Dry Stir-Fry)',
      'Chicken Biryani',
      'Beef Fry',
      'Beef Curry',
      'Kanji (Rice Porridge)',
      'Kanji, Payar Chammanthi & Pappadam',
      'Fish Fry (Meen Fry)',
    ]) {
      final found = store.allProducts.where((p) => p.name == name);
      expect(found.isNotEmpty, isTrue, reason: 'Missing board menu item: $name');
      expect((found.first.imageUrl ?? '').startsWith('data:image'), isFalse);
    }

    // Create PO then delete/void PO reverses raw ingredient stock cleanly
    final ing = store.rawIngredients.first;
    final startIngStock = ing.stockLeft;
    final po = await store.createPurchaseOrder(
      vendorId: store.vendors.first.id,
      invoiceNo: 'INV-VOID-1',
      ingredientId: ing.id,
      quantity: 12,
      unitCost: 100,
    );
    expect(po, isNotNull);
    expect(store.rawIngredients.firstWhere((r) => r.id == ing.id).stockLeft,
        closeTo(startIngStock + 12, 0.01));
    expect(await store.deletePurchaseOrder(po!.id), isTrue);
    expect(store.purchaseOrders.any((p) => p.id == po.id), isFalse);
    expect(store.rawIngredients.firstWhere((r) => r.id == ing.id).stockLeft,
        closeTo(startIngStock, 0.01));

    // Category share rounding sums to exact 100.0%
    for (int i = 0; i < 4; i++) {
      final prod = store.allProducts
          .firstWhere((p) => p.category == store.restaurantCategories[1 + i]);
      store.setTable('Table ${i + 1}');
      store.addToCart(prod);
      await store.processCheckout(paymentMethod: 'Cash');
    }
    final report = store.buildAnalyticsReport('All Time');
    final sumPct =
        report.categoryBreakdown.fold<double>(0.0, (s, c) => s + c.sharePercent);
    expect(sumPct, closeTo(100.0, 0.001));
  });

  testWidgets('1366x768 POSScreen keeps Send to Kitchen & Pay buttons visible with 3+ cart items + UPI QR',
      (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');
    for (int i = 0; i < 3; i++) {
      store.addToCart(store.allProducts[i]);
    }

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: POSScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final kotBtn = find.text('Send to Kitchen (KOT)');
    final payBtn = find.text('Pay & Print Bill');
    expect(kotBtn, findsOneWidget);
    expect(payBtn, findsOneWidget);
    expect(tester.getBottomRight(payBtn).dy, lessThanOrEqualTo(768.0));

    // Applying discount without guest name must NOT display a leading middot
    store.setDiscount(type: 'percent', value: 10);
    await tester.pumpAndSettle();
    expect(find.text('10% Off'), findsOneWidget);
    expect(find.textContaining('· 10% Off'), findsNothing);

    // Clear resets both search query and TextField controller value
    final searchFieldFinder = find.byType(TextField).first;
    await tester.enterText(searchFieldFinder, 'Chicken');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    final updatedField = tester.widget<TextField>(find.byType(TextField).first);
    expect(updatedField.controller?.text, isEmpty);

    // Mobile 360x800 Reports switched into Settlement Ledger has zero overflow
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: ReportsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settlement Ledger'));
    await tester.pumpAndSettle();
    expect(find.text('Sales Reports'), findsOneWidget);
    expect(find.text('Settlement Ledger'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Every menu dish has an existing dedicated asset and heals legacy mismatched URLs',
      () async {
    for (final assetPath in POSStore.bundledDishAssetPaths) {
      expect(
        File(assetPath).existsSync(),
        isTrue,
        reason: 'Missing bundled dish photo: $assetPath',
      );
    }

    final store = POSStore();
    store.seedDefaultsForTesting();

    Product byId(String id) =>
        store.allProducts.firstWhere((p) => p.id == id);

    expect(byId('board_dosa').imageUrl, 'assets/images/board_dosa.jpg');
    expect(byId('board_coffee').imageUrl, 'assets/images/board_coffee.jpg');
    expect(byId('board_tea').imageUrl, 'assets/images/board_tea.jpg');
    expect(byId('board_kattan_chaya').imageUrl,
        'assets/images/board_kattan_chaya.jpg');
    expect(byId('board_kattan_kaapi').imageUrl,
        'assets/images/board_kattan_kaapi.jpg');
    expect(
        byId('board_egg_curry').imageUrl, 'assets/images/board_egg_curry.jpg');
    expect(
        byId('board_egg_roast').imageUrl, 'assets/images/board_egg_roast.jpg');
    expect(byId('board_chicken_thoran').imageUrl,
        'assets/images/board_chicken_thoran.jpg');
    expect(byId('board_chapathi').imageUrl, 'assets/images/board_chapathi.jpg');
    expect(byId('board_meals').imageUrl, 'assets/images/board_meals.jpg');

    for (final p in store.allProducts) {
      final path = p.imageUrl ?? 'assets/images/${p.id}.jpg';
      expect(
        File(path).existsSync(),
        isTrue,
        reason: 'Missing image file $path for dish ${p.id} (${p.name})',
      );
    }

    // Legacy snapshot with mismatched placeholder URLs heals automatically,
    // while custom uploaded paths are preserved.
    await store.applySharedSnapshot({
      'products': [
        byId('board_dosa').copyWith(imageUrl: 'assets/images/41.jpg').toMap(),
        byId('board_coffee')
            .copyWith(imageUrl: 'assets/images/48.jpg')
            .toMap(),
        byId('board_egg_curry')
            .copyWith(imageUrl: 'assets/images/33.jpg')
            .toMap(),
        byId('board_chicken_thoran')
            .copyWith(imageUrl: 'assets/images/33.jpg')
            .toMap(),
        byId('board_meals')
            .copyWith(imageUrl: '/dish_images/custom_meals.jpg')
            .toMap(),
      ],
    }, revision: 99);

    expect(byId('board_dosa').imageUrl, 'assets/images/board_dosa.jpg');
    expect(byId('board_coffee').imageUrl, 'assets/images/board_coffee.jpg');
    expect(
        byId('board_egg_curry').imageUrl, 'assets/images/board_egg_curry.jpg');
    expect(byId('board_chicken_thoran').imageUrl,
        'assets/images/board_chicken_thoran.jpg');
    expect(byId('board_meals').imageUrl, '/dish_images/custom_meals.jpg');
  });

  test('Strict security: hashed PINs, zero unauthenticated access, role gates, email auth & lockout',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();

    final dish = store.allProducts.first;

    // 1. Unauthenticated caller cannot mutate cart, orders, KOTs, inventory, or CRM
    expect(store.currentUser, isNull);
    store.addToCart(dish);
    expect(store.cart, isEmpty);
    expect(
      await store.addItemsToTableOrder(
        tableNumber: 'Table 1',
        items: [CartItem(product: dish)],
      ),
      isNull,
    );
    expect(
      await store.submitCustomerQROrder(
        tableNumber: 'Table 1',
        items: [CartItem(product: dish)],
      ),
      isNull,
    );
    expect(await store.processCheckout(paymentMethod: 'Cash'), isNull);
    expect(await store.restockProduct(dish.id, 10), isFalse);
    expect(
      await store.addReservation(
        guestName: 'Blocked',
        phone: '9876543210',
        partySize: 2,
        tableNumber: 'Table 1',
        timeSlot: '7 PM',
      ),
      isNull,
    );

    // 2. Snapshot & serialization NEVER expose plaintext PINs
    final snap = store.exportSharedSnapshot();
    final staffJson = snap['staff'] as List;
    for (final entry in staffJson) {
      final map = entry as Map<String, dynamic>;
      expect(map.containsKey('pin'), isFalse);
      expect((map['pinHash'] as String).isNotEmpty, isTrue);
      expect((map['pinSalt'] as String).isNotEmpty, isTrue);
    }

    // 3. Login requires matching valid User ID + Password (no passwordless bypass)
    final wrongPassErr = await store.loginWithCredentials(
        userId: 'admin', password: 'wrongpass');
    expect(wrongPassErr, isNotNull);
    expect(store.currentUser, isNull);

    // 4. Waiter can take order / book reservation, CANNOT settle bills, advance KOT, or apply offers
    expect(
      await store.loginWithCredentials(
          userId: 'waiter1', password: 'Waiter1@123'),
      isNull,
    );
    store.addToCart(dish);
    expect(store.cart.length, 1);
    store.setDiscount(type: 'percent', value: 20);
    expect(store.cartDiscountAmount, 0.0);
    expect(store.applyCouponCode('DEYVEE10'), isFalse);
    store.setCustomerForOrder(name: 'VIP', phone: '9876543210', redeemPoints: 50);
    expect(store.loyaltyPointsToRedeem, 0);
    final openOrder = await store.sendTableOrderToKitchen();
    expect(openOrder, isNotNull);
    expect(
      await store.settleOpenOrder(openOrder!.id, paymentMethod: 'Cash'),
      isNull,
    );
    expect(await store.advanceKOTStatus(store.kots.first.id), isFalse);

    // 5. Billing Counter can settle open order, CANNOT advance KOT
    await store.logout();
    expect(
      await store.loginWithCredentials(
          userId: 'billing1', password: 'Billing@123'),
      isNull,
    );
    expect(await store.advanceKOTStatus(store.kots.first.id), isFalse);
    final paid = await store.settleOpenOrder(openOrder.id, paymentMethod: 'UPI');
    expect(paid, isNotNull);
    expect(paid!.isOpen, isFalse);

    // 6. Kitchen can advance KOT, CANNOT take orders or settle bills
    await store.logout();
    expect(
      await store.loginWithCredentials(
          userId: 'kitchen1', password: 'Kitchen@123'),
      isNull,
    );
    store.addToCart(dish);
    expect(store.cart, isEmpty);
    expect(await store.advanceKOTStatus(store.kots.first.id), isTrue);

    // 7. Failed attempts are rejected immediately without long lockout delays on retry
    await store.logout();
    for (var i = 0; i < 5; i++) {
      expect(
        await store.loginWithCredentials(userId: 'admin', password: 'bad$i'),
        isNotNull,
      );
    }
    expect(store.isLoginLocked, isFalse);
    expect(
      await store.loginWithCredentials(userId: 'admin', password: 'Admin@123'),
      isNull,
    );
    expect(store.currentUser?.username, equals('admin'));
  });

  testWidgets('Waiter UI hides all offer/coupon/discount controls',
      (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(
        userId: 'waiter1', password: 'Waiter1@123'); // Waiter

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: POSScreen())),
      ),
    );
    await tester.pumpAndSettle();
    // Waiter starts on table selection; tap Table 1 to open Take Order cart view
    await tester.tap(find.text('Table 1').first);
    await tester.pumpAndSettle();

    expect(find.text('Add Guest Name / Phone'), findsOneWidget);
    expect(find.text('Add Guest CRM, Loyalty & Coupon'), findsNothing);

    await tester.tap(find.text('Add Guest Name / Phone'));
    await tester.pumpAndSettle();
    expect(find.text('Guest Details'), findsOneWidget);
    expect(find.text('Order Discount / Promo Coupon'), findsNothing);
    expect(find.text('Promo Coupon'), findsNothing);
    await tester.tap(find.text('Save Guest Info'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: CRMOpsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Promo Coupons'), findsNothing);
    expect(find.text('Guest CRM (0)'), findsOneWidget);
  });

  testWidgets('Table QR guest menu works without staff login using write-only submission',
      (tester) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final store = POSStore();
    store.seedDefaultsForTesting();
    final dish = store.allProducts.first;

    // Guest QR rejects unknown tables and invalid phone numbers
    expect(
      await store.submitGuestQrOrder(
        tableNumber: 'FakeTable',
        items: [CartItem(product: dish)],
      ),
      isNull,
    );
    expect(
      await store.submitGuestQrOrder(
        tableNumber: 'Table 1',
        items: [CartItem(product: dish)],
        guestPhone: '123',
      ),
      isNull,
    );
    final qrId = await store.submitGuestQrOrder(
      tableNumber: 'Table 1',
      items: [CartItem(product: dish)],
      guestName: 'Guest',
      guestPhone: '9847012345',
    );
    expect(qrId, startsWith('QR-'));

    // Embedded Table QR Digital Menu renders cleanly for unauthenticated guest
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(
          home: CustomerQRMenuPreviewDialog(
            tableNumber: 'Table 1',
            embeddedPage: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Table Self-Ordering • Table 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Exclusive waiter table lock & targeted food preparing/ready alerts', () async {
    final store = POSStore();
    store.seedDefaultsForTesting();

    // Waiter 1 (waiter1) opens Table 3 for customer Arun
    expect(
      await store.loginWithCredentials(
          userId: 'waiter1', password: 'Waiter1@123'),
      isNull,
    );
    final w1Id = store.currentUser!.id;
    store.startNewCustomerOnTable('Table 3',
        guestName: 'Arun Guest', guestPhone: '9876543210');
    final dish = store.allProducts.first;
    store.addToCart(dish);
    final opened = await store.sendTableOrderToKitchen();
    expect(opened, isNotNull);
    expect(opened!.waiterId, equals(w1Id));
    expect(store.tableStatus('Table 3'), equals(TableVisualStatus.runningKot));

    // Waiter 2 (waiter2) is blocked from taking Table 3 while customer bill is unpaid
    expect(
      await store.loginWithCredentials(
          userId: 'waiter2', password: 'Waiter2@123'),
      isNull,
    );
    expect(store.isTableLockedByAnotherWaiter('Table 3'), isTrue);
    expect(store.setTable('Table 3'), isFalse);
    expect(store.selectExistingCustomerOnTable('Table 3'), isFalse);
    expect(store.startNewCustomerOnTable('Table 3'), isNull);
    expect(
      await store.addItemsToTableOrder(
        tableNumber: 'Table 3',
        items: [CartItem(product: dish)],
      ),
      isNull,
    );

    // Kitchen advances KOT -> Preparing -> Ready -> targeted ONLY to Waiter 1
    expect(
      await store.loginWithCredentials(
          userId: 'kitchen1', password: 'Kitchen@123'),
      isNull,
    );
    final kotId = store.kots.first.id;
    expect(await store.advanceKOTStatus(kotId), isTrue); // preparing
    expect(await store.advanceKOTStatus(kotId), isTrue); // ready

    // Waiter 2 sees NO alert for Waiter 1's Table 3
    expect(
      await store.loginWithCredentials(
          userId: 'waiter2', password: 'Waiter2@123'),
      isNull,
    );
    expect(store.activeWaiterFoodAlerts, isEmpty);

    // Waiter 1 sees BOTH Preparing and Food Ready alerts for Table 3
    expect(
      await store.loginWithCredentials(
          userId: 'waiter1', password: 'Waiter1@123'),
      isNull,
    );
    expect(store.activeWaiterFoodAlerts.length, equals(2));
    expect(
      store.activeWaiterFoodAlerts.any((a) =>
          a.type == 'kot_ready' &&
          a.tableNumber == 'Table 3' &&
          a.targetUserId == w1Id),
      isTrue,
    );

    // Billing prints bill -> Table status transitions to printed, then settles -> paid
    expect(
      await store.loginWithCredentials(
          userId: 'billing1', password: 'Billing@123'),
      isNull,
    );
    await store.markBillPrinted(opened.id);
    expect(store.tableStatus('Table 3'), equals(TableVisualStatus.printed));

    final settled = await store.settleOpenOrder(opened.id, paymentMethod: 'UPI');
    expect(settled, isNotNull);
    expect(store.tableStatus('Table 3'), equals(TableVisualStatus.paid));

    // Once bill is paid, Waiter 2 CAN now take Table 3 cleanly
    expect(
      await store.loginWithCredentials(
          userId: 'waiter2', password: 'Waiter2@123'),
      isNull,
    );
    expect(store.isTableLockedByAnotherWaiter('Table 3'), isFalse);
    expect(store.startNewCustomerOnTable('Table 3'), equals('Table 3'));
  });

  test('Petpooja Core Features: ShortCode, Favorites, Hold, Part/Due/Return, Scoped & BOGO Discounts, Area Restrictions',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();

    // Admin setup & area restrictions
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');
    expect(store.areaForTable('AC Table 1'), equals('AC Hall'));
    expect(store.areaForTable('Takeaway 1'), equals('Takeaway'));
    expect(
      await store.addStaff(
        username: 'acwaiter',
        name: 'AC Waiter',
        email: 'ac@deyveehotel.in',
        role: UserRole.waiter,
        password: 'AcWaiter@123',
        allowedAreas: const ['AC Hall'],
      ),
      isTrue,
    );
    expect(
      await store.loginWithCredentials(
          userId: 'acwaiter', password: 'AcWaiter@123'),
      isNull,
    );
    expect(store.canCurrentUserAccessTable('AC Table 1'), isTrue);
    expect(store.canCurrentUserAccessTable('Table 1'), isFalse);
    expect(store.setTable('Table 1'), isFalse);

    // Switch to Billing Counter for Billing & Offers suite
    await store.loginWithCredentials(
        userId: 'billing1', password: 'Billing@123');
    store.setTable('Table 4');

    // Short Code quick add & Favorites filter
    final scMatch = store.addByShortCode('102');
    expect(scMatch.product, isNotNull);
    expect(scMatch.addedDirectly, isTrue);
    store.setCategory('Favorites');
    expect(store.products.isNotEmpty, isTrue);
    expect(store.products.every((p) => p.isFavorite), isTrue);
    store.setCategory('All');

    // Hold order without KOT & Resume
    store.setOrderType('Delivery');
    store.setPaxCount(4);
    store.setDeliveryDetails(address: 'MG Road', rider: 'Ravi (Rider 1)', prepMins: 25);
    final held = await store.holdCurrentCart(note: 'Call before dispatch');
    expect(held, isNotNull);
    expect(store.cart, isEmpty);
    expect(store.heldOrders.length, equals(1));
    expect(await store.resumeHeldOrder(held!.id), isTrue);
    expect(store.cart.length, equals(1));
    expect(store.activeOrderType, equals('Delivery'));
    expect(store.activePaxCount, equals(4));

    // Scoped Discount + BOGO Offer + Reason
    final unitItem = store.allProducts.firstWhere((p) => p.shortCode == '102');
    store.addToCart(unitItem); // Now qty = 2 of 102
    store.setDiscount(
      type: 'percent',
      value: 10,
      reason: 'Festival Offer',
      scope: unitItem.category,
      bogo: true,
    );
    expect(store.cartBogoDiscountAmount, closeTo(unitItem.price, 0.01));
    expect(store.cartDiscountAmount, greaterThan(unitItem.price));
    expect(store.discountReason, equals('Festival Offer'));

    // Part Payment (Cash + UPI) & Analytics Attribution
    final totalNow = store.cartGrandTotal;
    final partOrder = await store.processCheckout(
      paymentMethod: 'Part (Cash + UPI)',
      splitSummary: 'Cash ₹100 + UPI',
      paymentBreakdown: {'Cash': 100.0, 'UPI': totalNow - 100.0},
    );
    expect(partOrder, isNotNull);
    expect(partOrder!.paymentBreakdown['Cash'], closeTo(100.0, 0.01));

    // Due Credit Order -> Collect Due -> Sales Return -> Revenue Leakage
    store.setTable('Table 5');
    store.setOrderType('Advance Order');
    store.setCustomerForOrder(name: 'Credit Guest', phone: '9847099887');
    store.addByShortCode('102');
    final dueOrder = await store.processCheckout(
      paymentMethod: 'Due',
      isDue: true,
    );
    expect(dueOrder, isNotNull);
    expect(dueOrder!.isDue, isTrue);
    expect(dueOrder.isOpen, isFalse);

    var report = store.buildAnalyticsReport('Today');
    expect(report.dueOrdersCount, equals(1));
    expect(report.duePendingTotal, closeTo(dueOrder.total, 0.01));

    final collected = await store.collectDuePayment(dueOrder.id, paymentMethod: 'UPI');
    expect(collected, isNotNull);
    expect(collected!.isPaid, isTrue);
    expect(collected.dueAmount, equals(0.0));

    final returned = await store.processSalesReturn(
      dueOrder.id,
      reason: 'Guest cancelled',
      refundAmount: dueOrder.total,
    );
    expect(returned, isNotNull);
    expect(returned!.isReturned, isTrue);

    report = store.buildAnalyticsReport('Today');
    expect(report.returnedOrdersCount, equals(1));
    expect(report.returnsTotal, closeTo(dueOrder.total, 0.01));
    expect(report.deliveryRevenue, greaterThan(0));
  });

  test('Regression: Sales Return reason validation, single stock restore, todayRevenue & equal category shares',
      () async {
    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');

    final dish = store.allProducts.firstWhere((p) => p.id == '25');
    final initialStock = dish.stockLeft;

    store.setTable('Table 6');
    store.addToCart(dish);
    final settled = await store.processCheckout(paymentMethod: 'Cash');
    expect(settled, isNotNull);
    expect(
      store.allProducts.firstWhere((p) => p.id == '25').stockLeft,
      equals(initialStock - 1),
    );
    expect(store.todaySettledCount, equals(1));
    expect(store.todayRevenue, closeTo(settled!.total, 0.01));

    // Blank return reason must be rejected
    expect(
      await store.processSalesReturn(settled.id, reason: '   '),
      isNull,
    );
    expect(store.orders.firstWhere((o) => o.id == settled.id).isReturned, isFalse);

    // Valid Sales Return restores stock once, removes linked KOTs, and clears todayRevenue/count
    final returned = await store.processSalesReturn(
      settled.id,
      reason: 'Wrong dish served',
      refundAmount: settled.total,
    );
    expect(returned, isNotNull);
    expect(
      store.allProducts.firstWhere((p) => p.id == '25').stockLeft,
      equals(initialStock),
    );
    expect(store.kots.where((k) => k.orderId == settled.id), isEmpty);
    expect(store.todaySettledCount, equals(0));
    expect(store.todayRevenue, equals(0.0));

    // Equal-revenue categories (e.g. 680 + 680 + 480) receive identical share percentages summing to 100.0%
    final pCat1 = store.allProducts.firstWhere((p) => p.category == 'Biryani & Rice');
    final pCat2 = store.allProducts.firstWhere((p) => p.category == 'Tandoor & Starters');
    final pCat3 = store.allProducts.firstWhere((p) => p.category == 'Kerala Specials');
    store.orders.clear();
    store.orders.add(BillOrder(
      id: 'DHR-EQ1',
      tableNumber: 'Table 1',
      items: [
        {'productId': pCat1.id, 'name': pCat1.name, 'category': 'Biryani & Rice', 'price': 680.0, 'quantity': 1, 'isVeg': false},
        {'productId': pCat2.id, 'name': pCat2.name, 'category': 'Tandoor & Starters', 'price': 680.0, 'quantity': 1, 'isVeg': false},
        {'productId': pCat3.id, 'name': pCat3.name, 'category': 'Kerala Specials', 'price': 480.0, 'quantity': 1, 'isVeg': false},
      ],
      subtotal: 1840,
      cgst: 46,
      sgst: 46,
      serviceCharge: 0,
      total: 1932,
      paymentMethod: 'UPI',
      cashierName: 'Billing',
      status: 'paid',
      createdAt: DateTime.now(),
      settledAt: DateTime.now(),
    ));
    final eqReport = store.buildAnalyticsReport('Today');
    final share1 = eqReport.categoryBreakdown.firstWhere((c) => c.category == 'Biryani & Rice').sharePercent;
    final share2 = eqReport.categoryBreakdown.firstWhere((c) => c.category == 'Tandoor & Starters').sharePercent;
    expect(share1, equals(share2));
    final totalPct = eqReport.categoryBreakdown.fold<double>(0.0, (s, c) => s + c.sharePercent);
    expect(totalPct, closeTo(100.0, 0.05));
  });

  testWidgets('Regression: Zone filter + Table 2 tap, eBill confirmation & QR KOT badge increment',
      (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final store = POSStore();
    store.seedDefaultsForTesting();
    await store.loginWithCredentials(
        userId: 'waiter1',
        password: 'Waiter1@123'); // Waiter starts on Table Board

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: POSScreen())),
      ),
    );
    await tester.pumpAndSettle();

    // Toggle zone filter AC Hall -> All Zones, then tap Table 2
    await tester.tap(find.text('AC Hall'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All Zones'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('table-tile-Table 2')));
    await tester.pumpAndSettle();
    expect(store.activeTable, equals('Table 2'));

    // QR Self-Order creates open order + increments pending KOT count
    final initialKots = store.kots.length;
    await store.submitCustomerQROrder(
      tableNumber: 'Table 2',
      items: [CartItem(product: store.allProducts.first)],
    );
    expect(store.kots.length, equals(initialKots + 1));
    expect(store.openOrderForTable('Table 2'), isNotNull);

    // Billing/Admin eBill requires confirmation before checkout
    await store.loginWithCredentials(
        userId: 'billing1', password: 'Billing@123');
    store.setTable('Table 7');
    store.addToCart(store.allProducts.first);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: POSScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final ordersBeforeEbill = store.orders.length;
    await tester.tap(find.text('Pay & eBill'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm Payment & Send eBill'), findsOneWidget);
    // Cancelling leaves orders & stock untouched
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.orders.length, equals(ordersBeforeEbill));
  });

  testWidgets(
      'Regression: Deleting ready order clears alert banner & 1366x768 keeps payment row above fold',
      (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final store = POSStore();
    store.seedDefaultsForTesting();

    // Waiter opens Table 8, Kitchen marks Preparing -> Ready, Admin deletes order
    await store.loginWithCredentials(
        userId: 'waiter1', password: 'Waiter1@123');
    store.startNewCustomerOnTable('Table 8');
    store.addToCart(store.allProducts.first);
    final opened = await store.sendTableOrderToKitchen();
    expect(opened, isNotNull);

    await store.loginWithCredentials(
        userId: 'kitchen1', password: 'Kitchen@123');
    final kotId = store.kots.first.id;
    await store.advanceKOTStatus(kotId); // preparing
    await store.advanceKOTStatus(kotId); // ready

    await store.loginWithCredentials(
        userId: 'waiter1', password: 'Waiter1@123');
    expect(store.activeWaiterFoodAlerts.isNotEmpty, isTrue);

    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');
    expect(await store.deleteOrder(opened!.id), isTrue);

    await store.loginWithCredentials(
        userId: 'waiter1', password: 'Waiter1@123');
    expect(store.activeWaiterFoodAlerts, isEmpty);

    // 1366x768 with Internet Fluctuation failover + 3 cart items keeps UPI/Cash/Card/Part/Due pinned visible
    await store.loginWithCredentials(userId: 'admin', password: 'Admin@123');
    store.setSimulatedInternetDownForTesting(true);
    for (int i = 0; i < 3; i++) {
      store.addToCart(store.allProducts[i]);
    }
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: POSScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final mode in ['UPI', 'Cash', 'Card', 'Part', 'Due']) {
      final f = find.text(mode);
      expect(f, findsOneWidget);
      expect(tester.getBottomRight(f).dy, lessThanOrEqualTo(768.0));
    }
    expect(
      tester.getBottomRight(find.text('Pay & Print Bill')).dy,
      lessThanOrEqualTo(768.0),
    );
    store.dispose();
  });

  testWidgets(
      'LoginScreen signs in with User ID + Password cleanly without PIN pad or exposed passwords',
      (tester) async {
    final store = POSStore();
    store.seedDefaultsForTesting();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('login_user_id_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('login_password_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('login_submit_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('login_status_dot')), findsOneWidget);
    expect(find.textContaining('Online Mode'), findsNothing);
    expect(find.text('Enter Staff PIN'), findsNothing);
    expect(find.text('Unlock POS Terminal'), findsNothing);
    expect(find.textContaining('Admin@123'), findsNothing);
    expect(find.textContaining('Waiter1@123'), findsNothing);

    await tester.enterText(
        find.byKey(const ValueKey('login_user_id_field')), 'waiter2');
    await tester.enterText(
        find.byKey(const ValueKey('login_password_field')), 'Waiter2@123');
    await tester.tap(find.byKey(const ValueKey('login_submit_btn')));
    await tester.pumpAndSettle();

    expect(store.currentUser?.username, equals('waiter2'));
    expect(store.currentUser?.role, equals(UserRole.waiter));

    // Also verify redacted/blank-hash remote staff snapshots auto-heal default admin credentials
    await store.logout();
    final snapshot = store.exportSharedSnapshot();
    snapshot['staff'] = [
      {'id': 'u1', 'name': 'Owner / Admin', 'email': 'admin@deyveehotel.in', 'role': 'admin'},
    ];
    await store.applySharedSnapshot(snapshot, revision: 99);
    expect(
      await store.loginWithCredentials(userId: 'admin', password: 'Admin@123'),
      isNull,
    );
    expect(store.currentUser?.username, equals('admin'));

    // Verify 80mm thermal print HTML avoids invalid `size: 80mm auto` and locks explicit @page dimensions
    final sampleOrder = BillOrder(
      id: 'DHR-TH80',
      tableNumber: 'Table 2',
      items: const [
        {'name': 'Chicken Tikka (6 pcs)', 'quantity': 1, 'price': 340.0},
        {'name': 'Porotta', 'quantity': 2, 'price': 20.0},
      ],
      subtotal: 380,
      cgst: 9.5,
      sgst: 9.5,
      serviceCharge: 0,
      total: 399,
      paymentMethod: 'UPI',
      cashierName: 'Billing Counter',
      status: 'paid',
      createdAt: DateTime.now(),
    );
    final receiptHtml = PdfExportService.buildThermalHtml(sampleOrder);
    expect(receiptHtml, isNot(contains('80mm auto')));
    expect(receiptHtml, contains('id="receipt-sheet"'));
    expect(receiptHtml, contains('size: 80mm'));
    final kotHtml = PdfExportService.buildThermalKotHtml(
      KOTTicket(
        id: 'K-TH80',
        orderId: 'DHR-TH80',
        tableNumber: 'Table 2',
        orderSource: 'Waiter',
        waiterName: 'Waiter 1',
        items: [
          KOTItem(name: 'Chicken Tikka (6 pcs)', quantity: 1),
        ],
        createdAt: DateTime.now(),
      ),
    );
    expect(kotHtml, isNot(contains('80mm auto')));
    expect(kotHtml, contains('id="receipt-sheet"'));
    store.dispose();
  });
}
