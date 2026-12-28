import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../services/pdf_export_service.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';
import '../widgets/petpooja_dialogs.dart';
import '../widgets/qr_code_box.dart';
import '../widgets/receipt_dialog.dart';

class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  String _paymentFilter = 'All'; // 'All' | 'Open' | 'UPI' | 'Cash' | 'Card' | 'Split'
  String _searchQuery = '';
  String? _selectedOrderId;

  void _showSettleDialog(BuildContext context, POSStore store, BillOrder order) {
    String selectedMethod = 'UPI';
    String discMode = 'none';
    final discCtrl = TextEditingController();
    final couponCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: order.customerPhone);
    final nameCtrl = TextEditingController(text: order.customerName);
    final redeemCtrl = TextEditingController(text: '0');
    final cashTenderedCtrl = TextEditingController();
    String? phoneError;
    String? discError;
    String? cashError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final matchedCust = store.findCustomerByPhone(phoneCtrl.text);
          final maxPts = matchedCust?.loyaltyPoints ?? 0;
          final rawRedeem = int.tryParse(redeemCtrl.text.trim()) ?? 0;
          final redeemPts = rawRedeem.clamp(0, maxPts);

          double extraDisc = 0.0;
          String extraLabel = '';
          if (discMode == 'percent') {
            final pct =
                (double.tryParse(discCtrl.text.trim()) ?? 0.0).clamp(0.0, 100.0);
            if (pct > 0) {
              extraDisc = order.subtotal * (pct / 100.0);
              extraLabel = '${pct.toStringAsFixed(0)}% Off';
            }
          } else if (discMode == 'flat') {
            final flat = (double.tryParse(discCtrl.text.trim()) ?? 0.0)
                .clamp(0.0, order.subtotal);
            if (flat > 0) {
              extraDisc = flat;
              extraLabel = '₹${flat.toStringAsFixed(0)} Off';
            }
          } else if (discMode == 'coupon') {
            final code = couponCtrl.text.trim().toUpperCase();
            final found = store.coupons
                .where((c) => c.code.toUpperCase() == code && c.isActive)
                .firstOrNull;
            if (found != null && order.subtotal >= found.minOrderAmount) {
              extraDisc = found.type == 'percent'
                  ? order.subtotal * (found.value / 100.0)
                  : found.value.clamp(0.0, order.subtotal);
              extraLabel = 'Coupon ${found.code}';
            }
          }

          final totalDisc =
              (order.discountAmount + extraDisc + redeemPts.toDouble())
                  .clamp(0.0, order.subtotal);
          final netTaxable =
              (order.subtotal - totalDisc).clamp(0.0, order.subtotal);
          final gst = netTaxable * 0.05;
          final svc = order.serviceCharge > 0 ? netTaxable * 0.05 : 0.0;
          final payable = netTaxable + gst + svc;
          final tenderedText = cashTenderedCtrl.text.trim();
          final parsedTendered = double.tryParse(tenderedText);
          final isCashEntered =
              selectedMethod == 'Cash' && tenderedText.isNotEmpty;
          final isShortCash = isCashEntered &&
              (parsedTendered == null ||
                  !parsedTendered.isFinite ||
                  parsedTendered + 0.005 < payable);
          final tendered = parsedTendered ?? 0.0;
          final cashChange = tendered - payable;
          final liveCashError = cashError ??
              (isShortCash
                  ? (parsedTendered == null
                      ? 'Enter a valid cash amount'
                      : 'Short ₹${(payable - tendered).toStringAsFixed(2)} — must cover ₹${payable.toStringAsFixed(2)}')
                  : null);

          return AlertDialog(
            title: Text('Settle ${order.tableNumber} (${order.id})'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Payable: ₹${payable.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: StitchColors.primary,
                          ),
                        ),
                        if (totalDisc > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: StitchColors.successBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Saved ₹${totalDisc.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: StitchColors.successText,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${order.items.fold<int>(0, (s, i) => s + ((i['quantity'] as num?)?.toInt() ?? 1))} item(s) · Taken by ${order.waiterName}',
                      style: const TextStyle(
                        color: StitchColors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: phoneCtrl,
                            keyboardType: TextInputType.phone,
                            onChanged: (v) {
                              final c = store.findCustomerByPhone(v);
                              setModalState(() {
                                phoneError = null;
                                if (c != null) nameCtrl.text = c.name;
                              });
                            },
                            decoration: InputDecoration(
                              labelText: 'Guest Phone',
                              isDense: true,
                              errorText: phoneError,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Guest Name',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (matchedCust != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Loyalty: ${matchedCust.loyaltyPoints} pts available (1 pt = ₹1)',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: StitchColors.success,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 90,
                            child: TextField(
                              controller: redeemCtrl,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setModalState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Redeem',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (order.discountAmount > 0) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: StitchColors.successBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: StitchColors.success.withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          'Applied Order Discount: ${order.discountLabel.isNotEmpty ? order.discountLabel : "Discount"} (-₹${order.discountAmount.toStringAsFixed(2)})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: StitchColors.successText,
                          ),
                        ),
                      ),
                    ],
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: Text(order.discountAmount > 0
                              ? 'Keep Applied'
                              : 'No Disc'),
                          selected: discMode == 'none',
                          onSelected: (_) => setModalState(() {
                            discMode = 'none';
                            discError = null;
                          }),
                        ),
                        ChoiceChip(
                          label: Text(order.discountAmount > 0
                              ? '+ Extra %'
                              : '% Off'),
                          selected: discMode == 'percent',
                          onSelected: (_) => setModalState(() {
                            discMode = 'percent';
                            discError = null;
                          }),
                        ),
                        ChoiceChip(
                          label: Text(order.discountAmount > 0
                              ? '+ Extra ₹'
                              : 'Flat ₹'),
                          selected: discMode == 'flat',
                          onSelected: (_) => setModalState(() {
                            discMode = 'flat';
                            discError = null;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Coupon'),
                          selected: discMode == 'coupon',
                          onSelected: (_) => setModalState(() {
                            discMode = 'coupon';
                            discError = null;
                          }),
                        ),
                      ],
                    ),
                    if (discMode == 'percent' || discMode == 'flat') ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: discCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) => setModalState(() => discError = null),
                        decoration: InputDecoration(
                          labelText: discMode == 'percent'
                              ? 'Discount % (0–100)'
                              : 'Flat Discount ₹',
                          isDense: true,
                          errorText: discError,
                        ),
                      ),
                    ],
                    if (discMode == 'coupon') ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: couponCtrl,
                        textCapitalization: TextCapitalization.characters,
                        onChanged: (_) => setModalState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Promo Code (e.g. DEYVEE10)',
                          isDense: true,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text('Select Payment Mode:',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'UPI', label: Text('UPI')),
                          ButtonSegment(value: 'Cash', label: Text('Cash')),
                          ButtonSegment(value: 'Card', label: Text('Card')),
                        ],
                        selected: {selectedMethod},
                        onSelectionChanged: (v) =>
                            setModalState(() => selectedMethod = v.first),
                      ),
                    ),
                    if (selectedMethod == 'Cash' && payable > 0) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: StitchColors.surfaceLow,
                          borderRadius: BorderRadius.circular(8),
                          border:
                              Border.all(color: StitchColors.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: cashTenderedCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                onChanged: (_) => setModalState(() {
                                  cashError = null;
                                }),
                                decoration: InputDecoration(
                                  labelText: 'Cash Tendered (₹)',
                                  hintText: payable.toStringAsFixed(2),
                                  isDense: true,
                                  errorText: liveCashError,
                                  suffixIcon: TextButton(
                                    onPressed: () {
                                      cashTenderedCtrl.text =
                                          payable.toStringAsFixed(2);
                                      setModalState(() => cashError = null);
                                    },
                                    child: const Text('Exact',
                                        style: TextStyle(fontSize: 11)),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  cashChange >= 0
                                      ? 'Change Due'
                                      : 'Balance Due',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: StitchColors.textMuted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  cashChange >= 0
                                      ? '₹${cashChange.toStringAsFixed(2)}'
                                      : 'Short ₹${cashChange.abs().toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: cashChange >= 0
                                        ? StitchColors.success
                                        : StitchColors.error,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (selectedMethod == 'UPI' && payable > 0) ...[
                      const SizedBox(height: 12),
                      Center(
                        child: Column(
                          children: [
                            QrCodeBox(
                              data: store.buildUpiPaymentUri(payable),
                              size: 120,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Scan UPI QR · ₹${payable.toStringAsFixed(2)} (${store.settings.upiId})',
                              style: const TextStyle(
                                fontSize: 12,
                                color: StitchColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Confirm & Print Receipt'),
                onPressed: () async {
                  if (!POSStore.isValidOptionalPhone(phoneCtrl.text)) {
                    setModalState(() =>
                        phoneError = 'Enter a valid 10–13 digit mobile number');
                    return;
                  }
                  if (discMode == 'percent' || discMode == 'flat') {
                    final parsed = double.tryParse(discCtrl.text.trim());
                    if (parsed == null || !parsed.isFinite || parsed < 0) {
                      setModalState(
                          () => discError = 'Enter a valid non-negative value');
                      return;
                    }
                    if (discMode == 'percent' && parsed > 100) {
                      setModalState(
                          () => discError = 'Discount % cannot exceed 100%');
                      return;
                    }
                    if (discMode == 'flat' && parsed > order.subtotal) {
                      setModalState(() => discError =
                          'Cannot exceed ₹${order.subtotal.toStringAsFixed(0)}');
                      return;
                    }
                  }
                  if (selectedMethod == 'Cash' &&
                      cashTenderedCtrl.text.trim().isNotEmpty) {
                    final parsedCash =
                        double.tryParse(cashTenderedCtrl.text.trim());
                    if (parsedCash == null ||
                        !parsedCash.isFinite ||
                        parsedCash + 0.005 < payable) {
                      final shortAmt =
                          (payable - (parsedCash ?? 0.0)).clamp(0.0, payable);
                      setModalState(() => cashError =
                          'Short ₹${shortAmt.toStringAsFixed(2)} — must cover ₹${payable.toStringAsFixed(2)}');
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: StitchColors.error,
                          content: Text(
                            'Short cash by ₹${shortAmt.toStringAsFixed(2)}. Enter full ₹${payable.toStringAsFixed(2)} or switch payment mode.',
                          ),
                        ),
                      );
                      return;
                    }
                  }
                  Navigator.pop(ctx);
                  final settled = await store.settleOpenOrder(
                    order.id,
                    paymentMethod: selectedMethod,
                    extraDiscountAmount: extraDisc,
                    extraDiscountLabel: extraLabel,
                    overrideCustomerName: nameCtrl.text.trim().isEmpty
                        ? null
                        : nameCtrl.text.trim(),
                    overrideCustomerPhone: phoneCtrl.text.trim().isEmpty
                        ? null
                        : phoneCtrl.text.trim(),
                    redeemPoints: redeemPts,
                  );
                  if (context.mounted && settled != null) {
                    setState(() => _selectedOrderId = settled.id);
                    await ReceiptPreviewDialog.show(context, settled);
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAdminEditOrderDialog(
      BuildContext context, POSStore store, BillOrder order) {
    String selectedTable = store.restaurantTables.contains(order.tableNumber)
        ? order.tableNumber
        : store.restaurantTables.first;
    String selectedPayment = order.paymentMethod;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Edit Order ${order.id}'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedTable,
                  decoration: const InputDecoration(labelText: 'Table Number'),
                  items: store.restaurantTables
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedTable = v);
                  },
                ),
                if (!order.isOpen) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue:
                        ['UPI', 'Cash', 'Card'].contains(selectedPayment)
                            ? selectedPayment
                            : 'UPI',
                    decoration: const InputDecoration(labelText: 'Payment Mode'),
                    items: ['UPI', 'Cash', 'Card']
                        .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedPayment = v);
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await store.updateOrder(
                  orderId: order.id,
                  tableNumber: selectedTable,
                  paymentMethod: selectedPayment,
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final filteredOrders = store.orders.where((o) {
      if (_paymentFilter == 'Open') {
        if (!o.isOpen) return false;
      } else if (_paymentFilter == 'Due') {
        if (!o.isDue) return false;
      } else if (_paymentFilter == 'Returned') {
        if (!o.isReturned) return false;
      } else if (_paymentFilter != 'All') {
        if (o.isOpen) return false;
        if (_paymentFilter == 'Split') {
          if (!o.paymentMethod.contains('Split') &&
              !o.paymentMethod.contains('Part')) {
            return false;
          }
        } else if (!o.paymentMethod.contains(_paymentFilter)) {
          return false;
        }
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!o.id.toLowerCase().contains(q) &&
            !o.tableNumber.toLowerCase().contains(q) &&
            !o.customerName.toLowerCase().contains(q) &&
            !o.cashierName.toLowerCase().contains(q) &&
            !o.waiterName.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    final selectedOrder = filteredOrders.isEmpty
        ? null
        : filteredOrders.firstWhere(
            (o) => o.id == _selectedOrderId,
            orElse: () => filteredOrders.first,
          );

    return Padding(
      padding: const EdgeInsets.all(24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          final leftList = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bills & Receipts',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Select any bill to settle, split, print, or save PDF.',
                        style: TextStyle(
                            color: StitchColors.textMuted, fontSize: 13.5),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: StitchColors.surfaceWhite,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: StitchColors.borderSubtle),
                    ),
                    child: Text(
                      'Open ₹${store.openOrders.fold<double>(0, (s, o) => s + o.total).toStringAsFixed(0)}  |  Today ₹${store.todayRevenue.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: StitchColors.success,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: const InputDecoration(
                  hintText: 'Search Bill No, Table, Guest...',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: StitchColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: StitchColors.borderSubtle),
                ),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    'All',
                    'Open',
                    'Due',
                    'Returned',
                    'UPI',
                    'Cash',
                    'Card',
                    'Split',
                  ].map((mode) {
                    final active = _paymentFilter == mode;
                    final label = mode == 'Open'
                        ? 'Open Tables'
                        : (mode == 'Due' ? 'Due Credit' : mode);
                    return Material(
                      color:
                          active ? StitchColors.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => setState(() => _paymentFilter = mode),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 12.5,
                              color:
                                  active ? Colors.white : StitchColors.textDark,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filteredOrders.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching bills or open table orders.',
                          style: TextStyle(color: StitchColors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filteredOrders.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final o = filteredOrders[idx];
                          final active = selectedOrder?.id == o.id;
                          return Material(
                            color: StitchColors.surfaceWhite,
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () =>
                                  setState(() => _selectedOrderId = o.id),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: active
                                        ? StitchColors.primary
                                        : StitchColors.outlineVariant,
                                    width: active ? 2 : 1.5,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${o.id} · ${o.tableNumber}',
                                            style: const TextStyle(
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w800,
                                              color: StitchColors.textDark,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${o.customerName.isNotEmpty ? o.customerName : o.waiterName} · ${DateFormat("dd MMM, hh:mm a").format(o.createdAt)}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: StitchColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '₹${o.total.toStringAsFixed(2)}',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w800,
                                            color: active
                                                ? StitchColors.primary
                                                : StitchColors.textDark,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 9, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: o.isOpen
                                                ? StitchColors.warningBg
                                                : (o.isDue
                                                    ? const Color(0xFFFFEDD5)
                                                    : (o.isReturned
                                                        ? StitchColors.errorBg
                                                        : StitchColors.successBg)),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            o.isOpen
                                                ? 'Open Table'
                                                : (o.isDue
                                                    ? 'Due · ₹${o.dueAmount.toStringAsFixed(0)}'
                                                    : (o.isReturned
                                                        ? 'Returned'
                                                        : 'Paid · ${o.paymentMethod}')),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: o.isOpen
                                                  ? StitchColors.warningText
                                                  : (o.isDue
                                                      ? const Color(0xFF9A3412)
                                                      : (o.isReturned
                                                          ? StitchColors.errorText
                                                          : StitchColors.successText)),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );

          final detailPane = selectedOrder == null
              ? Container(
                  decoration: BoxDecoration(
                    color: StitchColors.surfaceWhite,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: StitchColors.outlineVariant, width: 1.5),
                  ),
                  child: const Center(
                    child: Text(
                      'Select a bill on the left to inspect its receipt.',
                      style: TextStyle(color: StitchColors.textMuted),
                    ),
                  ),
                )
              : _buildReceiptDetailPane(context, store, selectedOrder);

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 5, child: leftList),
                const SizedBox(width: 24),
                Expanded(flex: 7, child: detailPane),
              ],
            );
          }

          return SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(height: 495, child: leftList),
                const SizedBox(height: 16),
                detailPane,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildReceiptDetailPane(
      BuildContext context, POSStore store, BillOrder order) {
    final settings = store.settings;
    final upiUri = store.buildUpiPaymentUri(order.total);
    final showUpi = order.isOpen;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StitchColors.outlineVariant, width: 1.5),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        settings.restaurantName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                        ),
                      ),
                      Text(
                        settings.tagline,
                        style: const TextStyle(
                          fontSize: 13,
                          color: StitchColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'TAX INVOICE / CUSTOMER RECEIPT',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                        ),
                      ),
                    ],
                  ),
                ),
                if (store.isAdmin)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit Order',
                        icon: const Icon(Icons.edit_outlined,
                            color: StitchColors.textDark),
                        onPressed: () =>
                            _showAdminEditOrderDialog(context, store, order),
                      ),
                      IconButton(
                        tooltip: 'Delete Order',
                        icon: const Icon(Icons.delete_outline,
                            color: StitchColors.error),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text('Delete Order ${order.id}?'),
                              content: const Text(
                                'This permanently deletes the order and restores its dish & ingredient stock.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: StitchColors.error,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await store.deleteOrder(order.id);
                          }
                        },
                      ),
                    ],
                  ),
              ],
            ),
            const Divider(height: 20, color: StitchColors.outlineVariant),
            _meta('Bill Number', order.id, bold: true),
            _meta('Table / Order', order.tableNumber, bold: true),
            _meta('Date & Time',
                DateFormat('dd-MM-yyyy hh:mm a').format(order.createdAt)),
            _meta('Cashier / Staff', order.cashierName),
            if (order.customerName.isNotEmpty ||
                order.customerPhone.isNotEmpty)
              _meta('Guest',
                  '${order.customerName} ${order.customerPhone}'.trim()),
            const Divider(height: 20, color: StitchColors.outlineVariant),
            const Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Text('Item',
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: StitchColors.textMuted)),
                ),
                SizedBox(
                  width: 44,
                  child: Text('Qty',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: StitchColors.textMuted)),
                ),
                SizedBox(
                  width: 64,
                  child: Text('Rate',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: StitchColors.textMuted)),
                ),
                SizedBox(
                  width: 82,
                  child: Text('Amount',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: StitchColors.textMuted)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...order.items.map((item) {
              final qty = (item['quantity'] as num?)?.toInt() ?? 1;
              final price = (item['price'] as num?)?.toDouble() ?? 0.0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        item['name']?.toString() ?? 'Item',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: StitchColors.textDark,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '$qty',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text(
                        price.toStringAsFixed(0),
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                    ),
                    SizedBox(
                      width: 82,
                      child: Text(
                        (price * qty).toStringAsFixed(2),
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              );
            }),
            const Divider(height: 20, color: StitchColors.outlineVariant),
            _amount('Subtotal', order.subtotal),
            if (order.discountAmount > 0)
              _amount(
                order.discountLabel.isNotEmpty
                    ? 'Discount (${order.discountLabel})'
                    : 'Discount',
                -order.discountAmount,
                color: StitchColors.success,
              ),
            _amount('CGST (2.5%)', order.cgst),
            _amount('SGST (2.5%)', order.sgst),
            if (order.serviceCharge > 0)
              _amount('Service Charge (5%)', order.serviceCharge),
            const Divider(height: 18, color: StitchColors.outlineVariant),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'GRAND TOTAL',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: StitchColors.textDark,
                  ),
                ),
                Text(
                  '₹${order.total.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: StitchColors.primary,
                  ),
                ),
              ],
            ),
            if (showUpi && order.total > 0) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: StitchColors.surfaceLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: StitchColors.outlineVariant),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Scan to Pay via UPI',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: StitchColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            settings.upiId,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 13.5,
                              color: StitchColors.primary,
                            ),
                          ),
                          if (order.loyaltyPointsEarned > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'Loyalty Points Earned: +${order.loyaltyPointsEarned} pts',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: StitchColors.success,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    QrCodeBox(
                      data: upiUri,
                      size: 86,
                      padding: const EdgeInsets.all(6),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (order.isOpen) ...[
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: StitchColors.success,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(160, 48),
                    ),
                    onPressed: () =>
                        QuickAddToTableDialog.show(context, order.tableNumber),
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('Add More Dishes'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: StitchColors.warning,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(150, 48),
                    ),
                    onPressed: () => _showSettleDialog(context, store, order),
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: const Text('Settle Table Bill'),
                  ),
                ],
                if (order.isDue)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: StitchColors.warning,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(155, 48),
                    ),
                    onPressed: () async {
                      String collectMode = 'UPI';
                      final confirmed = await showDialog<String>(
                        context: context,
                        builder: (ctx) => StatefulBuilder(
                          builder: (ctx, setM) => AlertDialog(
                            title: Text('Collect Due · ${order.id}'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Guest: ${order.customerName} (${order.customerPhone})',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Due Amount: ₹${order.dueAmount.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: StitchColors.primary,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  children: ['UPI', 'Cash', 'Card'].map((m) {
                                    return ChoiceChip(
                                      label: Text(m),
                                      selected: collectMode == m,
                                      onSelected: (_) =>
                                          setM(() => collectMode = m),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Cancel'),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.pop(ctx, collectMode),
                                child: const Text('Confirm Collection'),
                              ),
                            ],
                          ),
                        ),
                      );
                      if (confirmed == null) return;
                      await store.collectDuePayment(
                        order.id,
                        paymentMethod: confirmed,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                              'Collected ₹${order.total.toStringAsFixed(0)} via $confirmed for ${order.id}.'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.payments, size: 18),
                    label: const Text('Collect Due'),
                  ),
                if (!order.isOpen && !order.isReturned)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: StitchColors.error,
                      side: const BorderSide(color: StitchColors.error),
                      minimumSize: const Size(140, 48),
                    ),
                    onPressed: () async {
                      final reasonCtrl = TextEditingController();
                      final refundCtrl = TextEditingController(
                          text: order.total.toStringAsFixed(2));
                      String? reasonErr;
                      String? refundErr;
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => StatefulBuilder(
                          builder: (ctx, setModalState) => AlertDialog(
                            title: Text('Sales Return · ${order.id}'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextField(
                                  controller: refundCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  onChanged: (_) =>
                                      setModalState(() => refundErr = null),
                                  decoration: InputDecoration(
                                    labelText: 'Refund Amount (₹)',
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                    errorText: refundErr,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: reasonCtrl,
                                  onChanged: (_) =>
                                      setModalState(() => reasonErr = null),
                                  decoration: InputDecoration(
                                    labelText: 'Return Reason *',
                                    hintText: 'e.g. Wrong dish, Cold food',
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                    errorText: reasonErr,
                                  ),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: StitchColors.error,
                                    foregroundColor: Colors.white),
                                onPressed: () {
                                  final reason = reasonCtrl.text.trim();
                                  final parsedRefund =
                                      double.tryParse(refundCtrl.text.trim());
                                  if (reason.isEmpty) {
                                    setModalState(() => reasonErr =
                                        'Return reason is required');
                                    return;
                                  }
                                  if (parsedRefund == null ||
                                      !parsedRefund.isFinite ||
                                      parsedRefund <= 0 ||
                                      parsedRefund > order.total + 0.01) {
                                    setModalState(() => refundErr =
                                        'Enter refund between ₹1 and ₹${order.total.toStringAsFixed(2)}');
                                    return;
                                  }
                                  Navigator.pop(ctx, true);
                                },
                                child: const Text('Confirm Refund'),
                              ),
                            ],
                          ),
                        ),
                      );
                      if (ok != true) return;
                      final refundAmt =
                          double.tryParse(refundCtrl.text.trim()) ??
                              order.total;
                      await store.processSalesReturn(
                        order.id,
                        reason: reasonCtrl.text.trim(),
                        refundAmount: refundAmt,
                      );
                    },
                    icon: const Icon(Icons.assignment_return, size: 18),
                    label: const Text('Sales Return'),
                  ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: StitchColors.success,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(145, 48),
                  ),
                  onPressed: () => DigitalEBillDialog.show(context, order),
                  icon: const Icon(Icons.share, size: 18),
                  label: const Text('Send eBill'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(140, 48),
                  ),
                  onPressed: () async {
                    await store.markBillPrinted(order.id);
                    await PdfExportService.printReceipt(
                      order,
                      settings: settings,
                      upiUri: showUpi ? upiUri : null,
                    );
                  },
                  icon: const Icon(Icons.print, size: 18),
                  label: const Text('Print Receipt'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(130, 48),
                  ),
                  onPressed: () => PdfExportService.downloadReceiptPdf(
                    order,
                    settings: settings,
                    upiUri: showUpi ? upiUri : null,
                  ),
                  icon: const Icon(Icons.download, size: 18),
                  label: const Text('Save PDF'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _meta(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 13.5, color: StitchColors.textMuted)),
          Text(
            value,
            style: TextStyle(
              fontFamily: bold ? 'monospace' : null,
              fontSize: 13.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: StitchColors.textDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _amount(String label, double value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13.5,
                  color: color ?? StitchColors.textMuted)),
          Text(
            value < 0
                ? '-₹${value.abs().toStringAsFixed(2)}'
                : '₹${value.toStringAsFixed(2)}',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: color ?? StitchColors.textDark,
            ),
          ),
        ],
      ),
    );
  }
}
