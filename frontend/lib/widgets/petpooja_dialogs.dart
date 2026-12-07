import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/pos_store.dart';
import '../services/pdf_export_service.dart';
import 'admin_dialogs.dart';
import 'qr_code_box.dart';

class DishModifierResult {
  final ProductVariant? variant;
  final List<ProductAddon> addons;
  final String note;
  final int qty;

  const DishModifierResult({
    this.variant,
    this.addons = const [],
    this.note = '',
    this.qty = 1,
  });
}

class DishModifierDialog extends StatefulWidget {
  final Product product;
  final String initialNote;

  const DishModifierDialog({
    super.key,
    required this.product,
    this.initialNote = '',
  });

  @override
  State<DishModifierDialog> createState() => _DishModifierDialogState();
}

class _DishModifierDialogState extends State<DishModifierDialog> {
  ProductVariant? _selectedVariant;
  final Set<String> _selectedAddonNames = {};
  late TextEditingController _noteCtrl;
  int _qty = 1;

  static const List<String> _spiceNotes = [
    'Less Spicy',
    'Extra Spicy',
  ];

  static const List<String> _quickNotes = [
    'No Onion',
    'No Garlic',
    'Jain Prep',
    'Make It Fast',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.product.variants.isNotEmpty) {
      _selectedVariant = widget.product.variants.first;
    }
    _noteCtrl = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  double get _unitPrice {
    final base = _selectedVariant?.price ?? widget.product.price;
    final addons = widget.product.addons
        .where((a) => _selectedAddonNames.contains(a.name))
        .fold<double>(0.0, (s, a) => s + a.price);
    return base + addons;
  }

  List<String> _currentNoteTokens() {
    return _noteCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  bool _hasToken(String token) {
    final lower = token.toLowerCase();
    return _currentNoteTokens().any((t) => t.toLowerCase() == lower);
  }

  void _selectSpiceNote(String spice) {
    final lower = spice.toLowerCase();
    final tokens = _currentNoteTokens();
    final already = tokens.any((t) => t.toLowerCase() == lower);
    // Keep Less Spicy and Extra Spicy mutually exclusive.
    tokens.removeWhere(
      (t) => _spiceNotes.any((s) => s.toLowerCase() == t.toLowerCase()),
    );
    if (!already) {
      tokens.insert(0, spice);
    }
    _noteCtrl.text = tokens.join(', ');
    setState(() {});
  }

  void _toggleQuickNote(String chip) {
    final lower = chip.toLowerCase();
    final tokens = _currentNoteTokens();
    final idx = tokens.indexWhere((t) => t.toLowerCase() == lower);
    if (idx >= 0) {
      tokens.removeAt(idx);
    } else {
      tokens.add(chip);
    }
    _noteCtrl.text = tokens.join(', ');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final selectedAddons =
        p.addons.where((a) => _selectedAddonNames.contains(a.name)).toList();

    return AlertDialog(
      title: Row(
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              border: Border.all(
                color: p.isVeg ? Colors.green.shade700 : Colors.red.shade700,
                width: 1.5,
              ),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Center(
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: p.isVeg ? Colors.green.shade700 : Colors.red.shade700,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              p.name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (p.variants.isNotEmpty) ...[
                const Text(
                  'Choose Portion / Variant',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: p.variants.map((v) {
                    final active = _selectedVariant?.name == v.name;
                    return ChoiceChip(
                      label: Text('${v.name} (₹${v.price.toStringAsFixed(0)})'),
                      selected: active,
                      onSelected: (_) => setState(() => _selectedVariant = v),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
              ],
              if (p.addons.isNotEmpty) ...[
                const Text(
                  'Add-ons & Extras',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: p.addons.map((a) {
                    final active = _selectedAddonNames.contains(a.name);
                    return FilterChip(
                      label:
                          Text('${a.name} (+₹${a.price.toStringAsFixed(0)})'),
                      selected: active,
                      onSelected: (sel) {
                        setState(() {
                          if (sel) {
                            _selectedAddonNames.add(a.name);
                          } else {
                            _selectedAddonNames.remove(a.name);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
              ],
              const Text(
                'Kitchen Cooking Note',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ..._spiceNotes.map((s) {
                    final selected = _hasToken(s);
                    return ChoiceChip(
                      label: Text(s, style: const TextStyle(fontSize: 11)),
                      selected: selected,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => _selectSpiceNote(s),
                    );
                  }),
                  ..._quickNotes
                      .where((n) => p.isVeg || n != 'Jain Prep')
                      .map((n) {
                    final selected = _hasToken(n);
                    return FilterChip(
                      label: Text(n, style: const TextStyle(fontSize: 11)),
                      selected: selected,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => _toggleQuickNote(n),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  hintText: 'Optional spice/allergy instruction for chef...',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Text('Quantity:',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(width: 12),
                  IconButton(
                    onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('$_qty',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  IconButton(
                    onPressed: () => setState(() => _qty++),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                  const Spacer(),
                  Text(
                    '₹${(_unitPrice * _qty).toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          onPressed: () {
            Navigator.pop(
              context,
              DishModifierResult(
                variant: _selectedVariant,
                addons: selectedAddons,
                note: _noteCtrl.text.trim(),
                qty: _qty,
              ),
            );
          },
          icon: const Icon(Icons.add_shopping_cart, size: 16),
          label: const Text('Add to Order'),
        ),
      ],
    );
  }
}

class CustomerAndDiscountDialog extends StatefulWidget {
  const CustomerAndDiscountDialog({super.key});

  @override
  State<CustomerAndDiscountDialog> createState() =>
      _CustomerAndDiscountDialogState();
}

class _CustomerAndDiscountDialogState extends State<CustomerAndDiscountDialog> {
  late TextEditingController _phoneCtrl;
  late TextEditingController _nameCtrl;
  late TextEditingController _discountCtrl;
  late TextEditingController _couponCtrl;
  late TextEditingController _redeemCtrl;
  late TextEditingController _reasonCtrl;

  String _discountType = 'none';
  String _discountScope = 'All';
  bool _isBogo = false;
  CustomerProfile? _matchedCustomer;
  String? _couponError;
  String? _discountError;
  String? _phoneError;

  @override
  void initState() {
    super.initState();
    final store = context.read<POSStore>();
    _phoneCtrl = TextEditingController(text: store.customerPhone);
    _nameCtrl = TextEditingController(text: store.customerName);
    _discountType = store.discountType;
    _discountScope = store.discountScope;
    _isBogo = store.isBogoActive;
    _discountCtrl = TextEditingController(
      text: store.discountInput > 0
          ? store.discountInput.toStringAsFixed(0)
          : '',
    );
    _reasonCtrl = TextEditingController(text: store.discountReason);
    _couponCtrl = TextEditingController(text: store.appliedCouponCode ?? '');
    _redeemCtrl = TextEditingController(
      text: store.loyaltyPointsToRedeem > 0
          ? '${store.loyaltyPointsToRedeem}'
          : '0',
    );
    _matchedCustomer = store.findCustomerByPhone(store.customerPhone);
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _nameCtrl.dispose();
    _discountCtrl.dispose();
    _couponCtrl.dispose();
    _redeemCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _lookupPhone(POSStore store, String value) {
    final found = store.findCustomerByPhone(value);
    setState(() {
      _matchedCustomer = found;
      if (found != null) {
        _nameCtrl.text = found.name;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final canApplyOffers = store.currentUser?.role.canApplyOffers ?? false;
    final activeCoupons = store.coupons.where((c) => c.isActive).toList();
    final maxPoints = _matchedCustomer?.loyaltyPoints ?? 0;

    return AlertDialog(
      title: Text(
        canApplyOffers ? 'Customer CRM, Loyalty & Discounts' : 'Guest Details',
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                canApplyOffers
                    ? 'Guest CRM & Loyalty (Earn 1 pt / ₹100 • Redeem 1 pt = ₹1)'
                    : 'Guest Contact Details (Optional)',
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      onChanged: (v) {
                        _phoneError = null;
                        _lookupPhone(store, v);
                      },
                      decoration: InputDecoration(
                        labelText: 'Guest Phone',
                        isDense: true,
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                        errorText: _phoneError,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Guest Name',
                        isDense: true,
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.person_outline, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
              if (_matchedCustomer != null && canApplyOffers) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.loyalty,
                          size: 16, color: Color(0xFF047857)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_matchedCustomer!.name} • ${_matchedCustomer!.visits} visits • Available: $maxPoints pts',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF065F46),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 90,
                        child: TextField(
                          controller: _redeemCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Redeem',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (canApplyOffers) ...[
                const Divider(height: 24),
                const Text(
                  'Order Discount / Promo Coupon',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('No Discount'),
                    selected: _discountType == 'none',
                    onSelected: (_) => setState(() {
                      _discountType = 'none';
                      _couponError = null;
                      _discountError = null;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('% Percent'),
                    selected: _discountType == 'percent',
                    onSelected: (_) => setState(() {
                      _discountType = 'percent';
                      _couponError = null;
                      _discountError = null;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Flat ₹'),
                    selected: _discountType == 'flat',
                    onSelected: (_) => setState(() {
                      _discountType = 'flat';
                      _couponError = null;
                      _discountError = null;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Promo Coupon'),
                    selected: _discountType == 'coupon',
                    onSelected: (_) => setState(() {
                      _discountType = 'coupon';
                      _couponError = null;
                      _discountError = null;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_discountType == 'percent' || _discountType == 'flat')
                TextField(
                  controller: _discountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) {
                    if (_discountError != null) {
                      setState(() => _discountError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: _discountType == 'percent'
                        ? 'Discount Percentage (%)'
                        : 'Flat Discount Amount (₹)',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    errorText: _discountError,
                  ),
                ),
              if (_discountType == 'coupon') ...[
                TextField(
                  controller: _couponCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Coupon Code',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    errorText: _couponError,
                  ),
                ),
                if (activeCoupons.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: activeCoupons.map((c) {
                      final desc = c.type == 'percent'
                          ? '${c.code} (${c.value.toStringAsFixed(0)}%)'
                          : '${c.code} (₹${c.value.toStringAsFixed(0)})';
                      return ActionChip(
                        label: Text(desc, style: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          setState(() {
                            _couponCtrl.text = c.code;
                            _couponError = null;
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: [
                        'All',
                        ...store.currentCategories
                            .where((c) => c != 'All' && c != 'Favorites')
                      ].contains(_discountScope)
                          ? _discountScope
                          : 'All',
                      isDense: true,
                      decoration: const InputDecoration(
                        labelText: 'Discount Scope',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        'All',
                        ...store.currentCategories
                            .where((c) => c != 'All' && c != 'Favorites')
                      ]
                          .map((s) => DropdownMenuItem(
                              value: s,
                              child: Text(
                                s == 'All' ? 'Whole Bill (All Items)' : s,
                                overflow: TextOverflow.ellipsis,
                              )))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _discountScope = v ?? 'All'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _reasonCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Discount Reason',
                        hintText: 'e.g. Staff, Loyalty, Festival',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                value: _isBogo,
                onChanged: (v) => setState(() => _isBogo = v ?? false),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Apply BOGO Offer (Buy 1 Get 1 Free on Pairs)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            if (canApplyOffers) {
              store.setDiscount(
                  type: 'none', value: 0, reason: '', scope: 'All', bogo: false);
            }
            store.setCustomerForOrder(name: '', phone: '', redeemPoints: 0);
            Navigator.pop(context);
          },
          child: const Text('Clear All'),
        ),
        ElevatedButton(
          onPressed: () {
            final phone = _phoneCtrl.text.trim();
            if (!POSStore.isValidOptionalPhone(phone)) {
              setState(() => _phoneError = 'Enter a valid 10–13 digit phone');
              return;
            }

            if (canApplyOffers) {
              if (_discountType == 'coupon') {
                final ok = store.applyCouponCode(_couponCtrl.text.trim());
                if (!ok) {
                  setState(() => _couponError =
                      'Invalid coupon or min order amount not met');
                  return;
                }
                store.setDiscount(
                  type: 'coupon',
                  value: store.discountInput,
                  couponCode: store.appliedCouponCode,
                  reason: _reasonCtrl.text.trim(),
                  scope: _discountScope,
                  bogo: _isBogo,
                );
              } else if (_discountType == 'percent' ||
                  _discountType == 'flat') {
                final parsed = double.tryParse(_discountCtrl.text.trim());
                if (parsed == null || !parsed.isFinite || parsed < 0) {
                  setState(() => _discountError =
                      'Enter a valid non-negative discount amount');
                  return;
                }
                if (_discountType == 'percent' && parsed > 100) {
                  setState(() =>
                      _discountError = 'Percentage discount cannot exceed 100%');
                  return;
                }
                if (_discountType == 'flat' && parsed > store.cartSubtotal) {
                  setState(() => _discountError = store.cartSubtotal <= 0
                      ? 'Add items to cart before applying flat ₹ discount'
                      : 'Cannot exceed cart subtotal (₹${store.cartSubtotal.toStringAsFixed(0)})');
                  return;
                }
                store.setDiscount(
                  type: _discountType,
                  value: parsed,
                  reason: _reasonCtrl.text.trim(),
                  scope: _discountScope,
                  bogo: _isBogo,
                );
              } else {
                store.setDiscount(
                  type: 'none',
                  value: 0,
                  reason: _reasonCtrl.text.trim(),
                  scope: _discountScope,
                  bogo: _isBogo,
                );
              }
            }

            final redeem = canApplyOffers
                ? (int.tryParse(_redeemCtrl.text.trim()) ?? 0)
                : 0;
            store.setCustomerForOrder(
              name: _nameCtrl.text.trim(),
              phone: phone,
              redeemPoints: redeem.clamp(0, maxPoints),
            );
            Navigator.pop(context);
          },
          child: Text(canApplyOffers ? 'Apply to Order' : 'Save Guest Info'),
        ),
      ],
    );
  }
}

class TableTransferMergeDialog extends StatefulWidget {
  const TableTransferMergeDialog({super.key});

  @override
  State<TableTransferMergeDialog> createState() =>
      _TableTransferMergeDialogState();
}

class _TableTransferMergeDialogState extends State<TableTransferMergeDialog> {
  String _mode = 'transfer'; // 'transfer' | 'merge'
  String? _sourceTable;
  String? _targetTable;

  @override
  void initState() {
    super.initState();
    final store = context.read<POSStore>();
    final openTables = store.openOrders.map((o) => o.tableNumber).toList();
    if (openTables.isNotEmpty) {
      _sourceTable = openTables.first;
    }
    _targetTable = store.restaurantTables.firstWhere(
      (t) => t != _sourceTable,
      orElse: () => store.restaurantTables.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final openTables =
        store.openOrders.map((o) => o.tableNumber).toSet().toList();
    final emptyTables =
        store.restaurantTables.where((t) => !openTables.contains(t)).toList();

    final targetOptions = _mode == 'transfer'
        ? emptyTables
        : openTables.where((t) => t != _sourceTable).toList();

    if (_targetTable == null || !targetOptions.contains(_targetTable)) {
      _targetTable = targetOptions.isNotEmpty ? targetOptions.first : null;
    }

    return AlertDialog(
      title: const Text('Table Transfer & Merge'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'transfer',
                  label: Text('Transfer Table'),
                  icon: Icon(Icons.swap_horiz, size: 16),
                ),
                ButtonSegment(
                  value: 'merge',
                  label: Text('Merge 2 Tables'),
                  icon: Icon(Icons.merge_type, size: 16),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (sel) => setState(() => _mode = sel.first),
            ),
            const SizedBox(height: 16),
            if (openTables.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No open running tables right now. Send a KOT order to a table first.',
                  style: TextStyle(fontSize: 13, color: Colors.black54),
                ),
              )
            else ...[
              DropdownButtonFormField<String>(
                initialValue: _sourceTable,
                decoration: const InputDecoration(
                  labelText: 'From Open Table',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: openTables
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) => setState(() => _sourceTable = v),
              ),
              const SizedBox(height: 12),
              if (targetOptions.isEmpty)
                Text(
                  _mode == 'transfer'
                      ? 'All tables are currently occupied.'
                      : 'Need at least 2 open tables to merge.',
                  style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _targetTable,
                  decoration: InputDecoration(
                    labelText: _mode == 'transfer'
                        ? 'To Empty Table'
                        : 'Merge Into Running Table',
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: targetOptions
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) => setState(() => _targetTable = v),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: (_sourceTable != null && _targetTable != null)
              ? () async {
                  final ok = _mode == 'transfer'
                      ? await store.transferTableOrder(
                          _sourceTable!, _targetTable!)
                      : await store.mergeTableOrders(
                          _sourceTable!, _targetTable!);
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok
                          ? (_mode == 'transfer'
                              ? 'Transferred $_sourceTable -> $_targetTable'
                              : 'Merged $_sourceTable into $_targetTable')
                          : 'Operation could not be completed'),
                    ),
                  );
                }
              : null,
          child: Text(_mode == 'transfer' ? 'Transfer Order' : 'Merge Bills'),
        ),
      ],
    );
  }
}

class TableQRManagerDialog extends StatefulWidget {
  final String? initialTable;

  const TableQRManagerDialog({super.key, this.initialTable});

  @override
  State<TableQRManagerDialog> createState() => _TableQRManagerDialogState();
}

class _TableQRManagerDialogState extends State<TableQRManagerDialog> {
  late String _table;

  @override
  void initState() {
    super.initState();
    final store = context.read<POSStore>();
    _table = widget.initialTable ?? store.activeTable;
  }

  String _qrPayload(String table) {
    final encoded = Uri.encodeComponent(table);
    final origin = Uri.base.scheme.startsWith('http')
        ? Uri.base.origin
        : 'https://deyvee-hotel-pos.web.app';
    return '$origin/?table=$encoded';
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final tables = store.restaurantTables;
    if (!tables.contains(_table) && tables.isNotEmpty) {
      _table = tables.first;
    }
    final payload = _qrPayload(_table);

    return AlertDialog(
      title: const Text('Table QR Digital Self-Order'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _table,
                decoration: const InputDecoration(
                  labelText: 'Select Dining Table',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: tables
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _table = v);
                },
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Column(
                  children: [
                    Text(
                      store.settings.restaurantName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        letterSpacing: 0.6,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'SCAN TO ORDER • $_table',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB45309),
                      ),
                    ),
                    const SizedBox(height: 12),
                    QrCodeBox(data: payload, size: 170),
                    const SizedBox(height: 8),
                    Text(
                      payload,
                      style: TextStyle(fontSize: 10, color: Colors.grey.shade700),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await PdfExportService.printOrDownloadTableQrPoster(
                          tableNumber: _table,
                          qrData: payload,
                          settings: store.settings,
                        );
                      },
                      icon: const Icon(Icons.picture_as_pdf, size: 16),
                      label: const Text('QR Poster PDF'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        showDialog(
                          context: context,
                          builder: (_) => CustomerQRMenuPreviewDialog(
                            tableNumber: _table,
                          ),
                        );
                      },
                      icon: const Icon(Icons.phone_android, size: 16),
                      label: const Text('Customer Menu'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class CustomerQRMenuPreviewDialog extends StatefulWidget {
  final String tableNumber;
  final bool embeddedPage;

  const CustomerQRMenuPreviewDialog({
    super.key,
    required this.tableNumber,
    this.embeddedPage = false,
  });

  @override
  State<CustomerQRMenuPreviewDialog> createState() =>
      _CustomerQRMenuPreviewDialogState();
}

class _CustomerQRMenuPreviewDialogState
    extends State<CustomerQRMenuPreviewDialog> {
  String _selectedCategory = 'All';
  bool _vegOnly = false;
  final List<CartItem> _guestCart = [];
  final _guestNameCtrl = TextEditingController();
  final _guestPhoneCtrl = TextEditingController();
  bool _submitting = false;
  String? _lastOrderId;
  String? _phoneError;
  String? _submitError;

  @override
  void dispose() {
    _guestNameCtrl.dispose();
    _guestPhoneCtrl.dispose();
    super.dispose();
  }

  void _addGuestDish(Product p) async {
    ProductVariant? variant =
        p.variants.isNotEmpty ? p.variants.first : null;
    List<ProductAddon> addons = [];
    String note = '';
    int qty = 1;

    if (p.hasModifiers) {
      final res = await showDialog<DishModifierResult>(
        context: context,
        builder: (_) => DishModifierDialog(product: p),
      );
      if (res == null) return;
      variant = res.variant;
      addons = res.addons;
      note = res.note;
      qty = res.qty;
    }

    final draft = CartItem(
      product: p,
      selectedVariant: variant,
      selectedAddons: addons,
      kitchenNote: note,
      quantity: qty,
    );
    setState(() {
      final idx = _guestCart.indexWhere((c) => c.lineKey == draft.lineKey);
      if (idx >= 0) {
        _guestCart[idx].quantity += qty;
      } else {
        _guestCart.add(draft);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final items = store.allProducts.where((p) {
      if (_vegOnly && !p.isVeg) return false;
      if (_selectedCategory != 'All' && p.category != _selectedCategory) {
        return false;
      }
      return p.stockLeft > 0;
    }).toList();

    final guestSubtotal = _guestCart.fold<double>(
        0.0, (sum, i) => sum + (i.unitPrice * i.quantity));

    final contentBody = Column(
      children: [
        if (_lastOrderId != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF15803D)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: Color(0xFF15803D)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Order $_lastOrderId sent to Kitchen for ${widget.tableNumber}! You can add more dishes anytime.',
                    style: const TextStyle(
                      color: Color(0xFF14532D),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: store.restaurantCategories.map((cat) {
            final active = cat == _selectedCategory;
            return ChoiceChip(
              label: Text(cat, style: const TextStyle(fontSize: 11)),
              selected: active,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() => _selectedCategory = cat),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, idx) {
              final p = items[idx];
              return ListTile(
                dense: true,
                leading: SizedBox(
                  width: 44,
                  height: 44,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: DishImage(product: p),
                  ),
                ),
                title: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 8,
                      color: p.isVeg
                          ? const Color(0xFF15803D)
                          : const Color(0xFFBA1A1A),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        p.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                  ],
                ),
                subtitle: Text(
                  '₹${p.price.toStringAsFixed(0)} · ${(p.variants.isNotEmpty || p.addons.isNotEmpty) ? "Customizable · " : ""}${p.isVeg ? "Options (Spice/Jain)" : "Options (Spice/Note)"}',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(64, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () => _addGuestDish(p),
                  child: const Text('+ Add', style: TextStyle(fontSize: 11.5)),
                ),
              );
            },
          ),
        ),
        const Divider(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _guestNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Guest Name (Optional)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _guestPhoneCtrl,
                keyboardType: TextInputType.phone,
                onChanged: (_) {
                  if (_phoneError != null) setState(() => _phoneError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Mobile (For Loyalty)',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  errorText: _phoneError,
                ),
              ),
            ),
          ],
        ),
        if (_submitError != null) ...[
          const SizedBox(height: 8),
          Text(
            _submitError!,
            style: const TextStyle(
              color: Color(0xFFBA1A1A),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );

    final itemCount = _guestCart.fold<int>(0, (s, e) => s + e.quantity);
    final submitButton = ElevatedButton.icon(
      onPressed: (_guestCart.isEmpty || _submitting)
          ? null
          : () async {
              final phone = _guestPhoneCtrl.text.trim();
              if (!POSStore.isValidOptionalPhone(phone)) {
                setState(() => _phoneError = 'Enter valid 10–13 digit mobile');
                return;
              }
              setState(() {
                _submitting = true;
                _submitError = null;
              });
              String? placedId;
              if (store.currentUser != null) {
                final order = await store.submitCustomerQROrder(
                  tableNumber: widget.tableNumber,
                  items: List<CartItem>.from(_guestCart),
                  guestName: _guestNameCtrl.text.trim(),
                  guestPhone: phone,
                );
                placedId = order?.id;
              } else {
                placedId = await store.submitGuestQrOrder(
                  tableNumber: widget.tableNumber,
                  items: List<CartItem>.from(_guestCart),
                  guestName: _guestNameCtrl.text.trim(),
                  guestPhone: phone,
                );
              }
              if (!context.mounted) return;
              if (!widget.embeddedPage) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(placedId != null
                        ? 'QR Self-Order sent to Kitchen for ${widget.tableNumber}!'
                        : 'Could not place QR self-order.'),
                  ),
                );
              } else {
                setState(() {
                  _submitting = false;
                  if (placedId != null) {
                    _guestCart.clear();
                    _lastOrderId = placedId;
                  } else {
                    _submitError =
                        'Unable to reach kitchen right now. Please notify a waiter.';
                  }
                });
              }
            },
      icon: const Icon(Icons.send, size: 16),
      label: Text(
        'Place Order ($itemCount ${itemCount == 1 ? "item" : "items"} • ₹${guestSubtotal.toStringAsFixed(0)})',
      ),
    );

    if (widget.embeddedPage) {
      return Scaffold(
        backgroundColor: const Color(0xFFF6F8FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0.5,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${store.settings.restaurantName} • Digital Menu',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
              Text(
                'Table Self-Ordering • ${widget.tableNumber}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF475569),
                ),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilterChip(
                label: const Text('Veg Only', style: TextStyle(fontSize: 12)),
                selected: _vegOnly,
                onSelected: (v) => setState(() => _vegOnly = v),
              ),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Container(
              margin: const EdgeInsets.all(14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  Expanded(child: contentBody),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: submitButton,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.qr_code_scanner, color: Color(0xFF1E40AF)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${store.settings.restaurantName} • Digital Menu',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
                Text(
                  'Self-Ordering for ${widget.tableNumber}',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          FilterChip(
            label: const Text('Veg Only', style: TextStyle(fontSize: 11)),
            selected: _vegOnly,
            onSelected: (v) => setState(() => _vegOnly = v),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        height: 470,
        child: contentBody,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        submitButton,
      ],
    );
  }
}

/// Lets Waiter, Billing Counter, or Admin add forgotten / additional dishes
/// directly onto any table's running open bill and dispatch a Kitchen KOT.
class QuickAddToTableDialog extends StatefulWidget {
  final String tableNumber;

  const QuickAddToTableDialog({super.key, required this.tableNumber});

  static Future<void> show(BuildContext context, String tableNumber) {
    return showDialog(
      context: context,
      builder: (_) => QuickAddToTableDialog(tableNumber: tableNumber),
    );
  }

  @override
  State<QuickAddToTableDialog> createState() => _QuickAddToTableDialogState();
}

class _QuickAddToTableDialogState extends State<QuickAddToTableDialog> {
  String _search = '';
  String _selectedCat = 'All';
  bool _vegOnly = false;
  final List<CartItem> _pending = [];
  bool _submitting = false;

  void _addProduct(Product p, {bool askModifiers = false}) async {
    ProductVariant? variant =
        p.variants.isNotEmpty ? p.variants.first : null;
    List<ProductAddon> addons = [];
    String note = '';
    int qty = 1;

    if (askModifiers || p.hasModifiers) {
      final res = await showDialog<DishModifierResult>(
        context: context,
        builder: (_) => DishModifierDialog(product: p),
      );
      if (res == null) return;
      variant = res.variant;
      addons = res.addons;
      note = res.note;
      qty = res.qty;
    }

    final item = CartItem(
      product: p,
      selectedVariant: variant,
      selectedAddons: addons,
      kitchenNote: note,
      quantity: qty,
    );
    setState(() {
      final idx = _pending.indexWhere((c) => c.lineKey == item.lineKey);
      if (idx >= 0) {
        _pending[idx].quantity += qty;
      } else {
        _pending.add(item);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final openOrder = store.openOrderForTable(widget.tableNumber);
    final items = store.allProducts.where((p) {
      if (p.stockLeft <= 0) return false;
      if (_vegOnly && !p.isVeg) return false;
      if (_selectedCat != 'All' && p.category != _selectedCat) return false;
      if (_search.trim().isNotEmpty &&
          !p.name.toLowerCase().contains(_search.trim().toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    final pendingCount = _pending.fold<int>(0, (s, e) => s + e.quantity);
    final pendingSubtotal = _pending.fold<double>(
        0.0, (sum, i) => sum + (i.unitPrice * i.quantity));

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.add_circle, color: Color(0xFF15803D)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Add More Dishes · ${widget.tableNumber}',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                Text(
                  openOrder != null
                      ? 'Appending to Running Bill ${openOrder.id} (₹${openOrder.total.toStringAsFixed(0)})'
                      : 'Opening new running order for ${widget.tableNumber}',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
          FilterChip(
            label: const Text('Veg Only', style: TextStyle(fontSize: 12)),
            selected: _vegOnly,
            onSelected: (v) => setState(() => _vegOnly = v),
          ),
        ],
      ),
      content: SizedBox(
        width: 620,
        height: 500,
        child: Column(
          children: [
            TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: const InputDecoration(
                hintText:
                    'Search forgotten dish (e.g. Porotta, Chai, Biryani)...',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: store.restaurantCategories.map((cat) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(cat, style: const TextStyle(fontSize: 11.5)),
                      selected: _selectedCat == cat,
                      onSelected: (_) => setState(() => _selectedCat = cat),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, idx) {
                  final p = items[idx];
                  return ListTile(
                    dense: true,
                    leading: SizedBox(
                      width: 44,
                      height: 44,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: DishImage(product: p),
                      ),
                    ),
                    title: Text(
                      p.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    subtitle: Text(
                      '₹${p.price.toStringAsFixed(0)} · ${p.stockLeft} left',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => _addProduct(p, askModifiers: true),
                          child: Text(p.hasModifiers ? 'Options' : '+ Note'),
                        ),
                        const SizedBox(width: 4),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(74, 36),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () => _addProduct(p),
                          child: const Text('+ Add'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (_pending.isNotEmpty) ...[
              const Divider(height: 12),
              Container(
                constraints: const BoxConstraints(maxHeight: 110),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ListView(
                  shrinkWrap: true,
                  children: _pending.map((item) {
                    return Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                              color: Color(0xFF14532D),
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.remove_circle_outline,
                              size: 18),
                          onPressed: () => setState(() {
                            if (item.quantity > 1) {
                              item.quantity--;
                            } else {
                              _pending.remove(item);
                            }
                          }),
                        ),
                        Text(
                          '${item.quantity}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon:
                              const Icon(Icons.add_circle_outline, size: 18),
                          onPressed: () => setState(() => item.quantity++),
                        ),
                        Text(
                          '₹${(item.unitPrice * item.quantity).toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: Color(0xFF14532D),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF15803D),
            foregroundColor: Colors.white,
          ),
          onPressed: (_pending.isEmpty || _submitting || !store.isOnline)
              ? null
              : () async {
                  setState(() => _submitting = true);
                  final updated = await store.addItemsToTableOrder(
                    tableNumber: widget.tableNumber,
                    items: List<CartItem>.from(_pending),
                    orderSource: 'Dine-In',
                  );
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      content: Text(updated != null
                          ? 'Added $pendingCount item(s) to ${widget.tableNumber} (${updated.id}) & sent Kitchen KOT!'
                          : 'Could not update table order.'),
                    ),
                  );
                },
          icon: const Icon(Icons.soup_kitchen, size: 17),
          label: Text(
            'Add $pendingCount ${pendingCount == 1 ? "Dish" : "Dishes"} (₹${pendingSubtotal.toStringAsFixed(0)}) & Send KOT',
          ),
        ),
      ],
    );
  }
}
