import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';
import '../widgets/admin_dialogs.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  String _categoryFilter = 'All';
  int _invTab = 0; // 0: Dishes, 1: Raw Materials, 2: Vendors & POs

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final gold = Theme.of(context).primaryColor;
    final suggestions = store.aiReorderSuggestions;

    int lowStockCount = 0;
    int vegItemsCount = 0;
    int nonVegItemsCount = 0;

    for (final p in store.allProducts) {
      if (p.isLowStock) lowStockCount++;
      if (p.isVeg) {
        vegItemsCount++;
      } else {
        nonVegItemsCount++;
      }
    }

    final categories = store.restaurantCategories;
    final displayedProducts = store.allProducts.where((p) {
      if (_categoryFilter == 'All') return true;
      return p.category == _categoryFilter;
    }).toList();

    final chartGroups = [
      ('Specials', 'Kerala Specials', const Color(0xFF1E40AF)),
      ('Biryani', 'Biryani & Rice', gold),
      ('Starters', 'Tandoor & Starters', Colors.pinkAccent),
      ('Curries', 'Curries', Color(0xFFB45309)),
      ('Breads', 'Breads & Porotta', Color(0xFF00497F)),
      ('Desserts', 'Desserts & Shakes', Color(0xFF6B21A8)),
      ('Beverages', 'Beverages', Color(0xFF15803D)),
    ];

    final categoryTotals = chartGroups.map((g) {
      return store.allProducts
          .where((p) => p.category == g.$2)
          .fold<double>(0, (sum, p) => sum + p.stockLeft);
    }).toList();

    final rawMax =
        categoryTotals.fold<double>(100, (m, val) => val > m ? val : m);
    final roundedMaxY = ((rawMax / 100).ceil() * 100).toDouble().clamp(100.0, 2000.0);

    return Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        primary: true,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              runSpacing: 12,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Restaurant Kitchen Inventory & Stock Register',
                        style: TextStyle(
                            fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Deyvee Hotel Restaurant • Real-time dish portion tracking, pricing & AI kitchen auto-reorders',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                if (store.isAdmin)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF1E40AF),
                          side: const BorderSide(color: Color(0xFF1E40AF)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                        ),
                        onPressed: () =>
                            ManageTablesAndCategoriesDialog.show(context),
                        icon: const Icon(Icons.table_restaurant, size: 18),
                        label: const Text('Manage Tables'),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: StitchColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                        ),
                        onPressed: () => AdminDishDialog.show(context),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add New Dish',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _InvTabPill(
                  selected: _invTab == 0,
                  icon: Icons.restaurant_menu,
                  label: 'Dish Portions & AI Reorder',
                  onTap: () => setState(() => _invTab = 0),
                ),
                _InvTabPill(
                  selected: _invTab == 1,
                  icon: Icons.kitchen,
                  label:
                      'Raw Materials & Recipes (${store.rawIngredients.length})',
                  onTap: () => setState(() => _invTab = 1),
                ),
                if (store.isAdmin)
                  _InvTabPill(
                    selected: _invTab == 2,
                    icon: Icons.local_shipping,
                    label: 'Vendors & Purchase Orders (${store.vendors.length})',
                    onTap: () => setState(() => _invTab = 2),
                  ),
              ],
            ),
            const SizedBox(height: 20),

            if (_invTab == 1) ...[
              _buildRawMaterialsSection(context, store, gold),
            ] else if (_invTab == 2 && store.isAdmin) ...[
              _buildVendorsAndPoSection(context, store, gold),
            ] else ...[

            // Full-Width KPI Row
            LayoutBuilder(
              builder: (context, constraints) {
                final kpis = [
                  if (store.isAdmin)
                    _KPICard(
                      title: "Today's Revenue",
                      value: '₹${store.todayRevenue.toStringAsFixed(0)}',
                      icon: Icons.currency_rupee,
                      color: gold,
                    ),
                  _KPICard(
                    title: "Today's Settled Bills",
                    value: '${store.todaySettledCount}',
                    icon: Icons.receipt_long,
                    color: Color(0xFF00497F),
                  ),
                  _KPICard(
                    title: 'Menu Dishes',
                    value: '$vegItemsCount Veg • $nonVegItemsCount Non-Veg',
                    icon: Icons.restaurant_menu,
                    color: const Color(0xFF1E40AF),
                  ),
                  _KPICard(
                    title: 'Low Stock Alerts',
                    value: '$lowStockCount',
                    icon: Icons.warning_amber_rounded,
                    color:
                        lowStockCount > 0 ? Color(0xFF1E40AF) : Color(0xFF15803D),
                  ),
                  _KPICard(
                    title: 'AI Reorder Items',
                    value: '${suggestions.length}',
                    icon: Icons.auto_awesome,
                    color: Color(0xFF6B21A8),
                  ),
                ];

                if (constraints.maxWidth >= 980) {
                  return Row(
                    children: [
                      for (int i = 0; i < kpis.length; i++) ...[
                        Expanded(child: kpis[i]),
                        if (i < kpis.length - 1) const SizedBox(width: 14),
                      ],
                    ],
                  );
                }

                return Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: kpis
                      .map((k) => SizedBox(width: 230, child: k))
                      .toList(),
                );
              },
            ),
            const SizedBox(height: 24),

            // Chart + AI Auto-Reorder Row
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final chartWidget = Container(
                  height: 285,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Kitchen Portion Stock by Category',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 16),
                      Expanded(
                        child: BarChart(
                          BarChartData(
                            alignment: BarChartAlignment.spaceAround,
                            maxY: roundedMaxY,
                            barTouchData: BarTouchData(enabled: true),
                            titlesData: FlTitlesData(
                              show: true,
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 36,
                                  getTitlesWidget: (value, meta) {
                                    final i = value.toInt();
                                    if (i >= 0 && i < chartGroups.length) {
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 10),
                                        child: Text(
                                          chartGroups[i].$1,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      );
                                    }
                                    return const Text('');
                                  },
                                ),
                              ),
                              leftTitles: const AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  interval: 100,
                                  reservedSize: 40,
                                ),
                              ),
                              topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false)),
                            ),
                            borderData: FlBorderData(show: false),
                            barGroups: List.generate(chartGroups.length, (i) {
                              return BarChartGroupData(
                                x: i,
                                barRods: [
                                  BarChartRodData(
                                    toY: categoryTotals[i],
                                    color: chartGroups[i].$3,
                                    width: 24,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ],
                              );
                            }),
                          ),
                        ),
                      ),
                    ],
                  ),
                );

                final aiWidget = Container(
                  height: 285,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: Color(0xFF6B21A8).withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.auto_awesome,
                                  color: Color(0xFF6B21A8), size: 20),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'AI Kitchen Reorder Suggestions',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          if (suggestions.isNotEmpty)
                            TextButton.icon(
                              onPressed: () =>
                                  store.applyAllAISuggestedReorders(),
                              icon: const Icon(Icons.bolt, size: 16),
                              label: const Text('Apply All'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: suggestions.isEmpty
                            ? const Center(
                                child: Text(
                                  'All kitchen stock levels are healthy!',
                                  style: TextStyle(color: Color(0xFF15803D)),
                                ),
                              )
                            : ListView.separated(
                                itemCount: suggestions.length,
                                separatorBuilder: (_, _) =>
                                    const Divider(color: Color(0xFFEBE8E3)),
                                itemBuilder: (context, index) {
                                  final s = suggestions[index];
                                  final badgeColor = s.urgency == 'CRITICAL'
                                      ? Color(0xFF1E40AF)
                                      : (s.urgency == 'LOW'
                                          ? Color(0xFFB45309)
                                          : Color(0xFFB45309));
                                  return ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color:
                                            badgeColor.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        s.urgency,
                                        style: TextStyle(
                                          color: badgeColor,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      s.product.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(
                                      s.reason,
                                      style: const TextStyle(
                                          fontSize: 11, color: Colors.grey),
                                    ),
                                    trailing: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: StitchColors.success,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                      ),
                                      onPressed: () => store.restockProduct(
                                        s.product.id,
                                        s.suggestedReorderAmount,
                                      ),
                                      child: Text(
                                        '+${s.suggestedReorderAmount} ${s.product.unit}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                );

                if (isWide) {
                  return Row(
                    children: [
                      Expanded(child: chartWidget),
                      const SizedBox(width: 20),
                      Expanded(child: aiWidget),
                    ],
                  );
                }
                return Column(
                  children: [
                    chartWidget,
                    const SizedBox(height: 16),
                    aiWidget,
                  ],
                );
              },
            ),

            const SizedBox(height: 28),

            // Master Stock Category Filter
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                const Text(
                  'Master Kitchen Stock & Menu List',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                DropdownButton<String>(
                  value: categories.contains(_categoryFilter)
                      ? _categoryFilter
                      : 'All',
                  dropdownColor: Theme.of(context).colorScheme.surface,
                  items: categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _categoryFilter = val);
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),

            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: displayedProducts.length,
                separatorBuilder: (_, _) =>
                    const Divider(color: Color(0xFFEBE8E3), height: 1),
                itemBuilder: (context, index) {
                  final p = displayedProducts[index];
                  final unitLabel =
                      p.deductionPerUnit == 1 && p.unit == 'pcs'
                          ? 'pc'
                          : p.unit;
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    child: LayoutBuilder(
                      builder: (context, rowConstraints) {
                        final isWideRow = rowConstraints.maxWidth >= 680;
                        final dishInfo = Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: DishImage(product: p, iconSize: 22),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        p.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: gold.withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          '₹${p.price.toStringAsFixed(0)}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: gold,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: (p.isVeg
                                                  ? StitchColors.success
                                                  : StitchColors.error)
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          p.isVeg ? 'VEG' : 'NON-VEG',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                            color: p.isVeg
                                                ? StitchColors.success
                                                : StitchColors.error,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${p.category} • Deducts ${p.deductionPerUnit} $unitLabel/sale',
                                    style: const TextStyle(
                                        color: Colors.grey, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );

                        final stockControls = Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: p.stockRatio,
                                  minHeight: 10,
                                  backgroundColor: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                  color: const Color(0xFF1E40AF),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '${p.stockLeft} / ${p.maxStock} ${p.unit}',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: p.isLowStock
                                    ? const Color(0xFF1E40AF)
                                    : const Color(0xFF0F172A),
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 4),
                            if (store.isAdmin)
                              IconButton(
                                icon: Icon(Icons.edit_outlined, color: gold),
                                tooltip: 'Edit Dish / Price',
                                onPressed: () => AdminDishDialog.show(
                                  context,
                                  existing: p,
                                ),
                              ),
                            IconButton(
                              icon: const Icon(Icons.add_circle,
                                  color: Color(0xFF15803D)),
                              tooltip: 'Restock',
                              onPressed: () {
                                final ctrl = TextEditingController();
                                String? restockError;
                                showDialog(
                                  context: context,
                                  builder: (ctx) => StatefulBuilder(
                                    builder: (ctx, setDlgState) => AlertDialog(
                                      title: Text('Restock ${p.name}'),
                                      content: TextField(
                                        controller: ctrl,
                                        keyboardType: TextInputType.number,
                                        autofocus: true,
                                        onChanged: (_) => setDlgState(
                                            () => restockError = null),
                                        decoration: InputDecoration(
                                          labelText:
                                              'Portions to add (${p.unit})',
                                          hintText: '20',
                                          errorText: restockError,
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(ctx),
                                          child: const Text('Cancel'),
                                        ),
                                        ElevatedButton(
                                          onPressed: () async {
                                            final val =
                                                int.tryParse(ctrl.text.trim());
                                            if (val == null || val <= 0) {
                                              setDlgState(() => restockError =
                                                  'Enter a positive number > 0');
                                              return;
                                            }
                                            await store.restockProduct(
                                                p.id, val);
                                            if (ctx.mounted) Navigator.pop(ctx);
                                          },
                                          child: const Text('Confirm'),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        );

                        if (isWideRow) {
                          return Row(
                            children: [
                              Expanded(flex: 2, child: dishInfo),
                              const SizedBox(width: 16),
                              Expanded(flex: 3, child: stockControls),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            dishInfo,
                            const SizedBox(height: 10),
                            stockControls,
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRawMaterialsSection(
      BuildContext context, POSStore store, Color gold) {
    final lowRaw = store.rawIngredients.where((r) => r.isLowStock).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Raw Kitchen Materials (${store.rawIngredients.length}) • Low Stock: $lowRaw',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            if (store.isAdmin)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: StitchColors.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _openRawIngredientDialog(context, store),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Raw Material',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: store.rawIngredients.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
            itemBuilder: (_, idx) {
              final ing = store.rawIngredients[idx];
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: LayoutBuilder(
                  builder: (context, itemConstraints) {
                    final isWideItem = itemConstraints.maxWidth >= 540;
                    final info = Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: const Color(0xFF1E40AF)
                              .withValues(alpha: 0.14),
                          child: Icon(
                            ing.isLowStock
                                ? Icons.warning_amber
                                : Icons.inventory,
                            color: const Color(0xFF1E40AF),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ing.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Reorder below ${ing.reorderLevel} ${ing.unit} • Avg Cost ₹${ing.costPerUnit.toStringAsFixed(0)}/${ing.unit}',
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );

                    final actions = Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${ing.stockLeft.toStringAsFixed(1)} ${ing.unit}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E40AF),
                          ),
                        ),
                        if (store.isAdmin) ...[
                          IconButton(
                            tooltip: 'Edit Material',
                            icon: Icon(Icons.edit_outlined,
                                color: gold, size: 19),
                            onPressed: () => _openRawIngredientDialog(
                                context, store,
                                existing: ing),
                          ),
                          IconButton(
                            tooltip: 'Delete Material',
                            icon: const Icon(Icons.delete_outline,
                                color: Color(0xFF1E40AF), size: 19),
                            onPressed: () => store.deleteRawIngredient(ing.id),
                          ),
                        ],
                      ],
                    );

                    if (isWideItem) {
                      return Row(
                        children: [
                          Expanded(child: info),
                          const SizedBox(width: 12),
                          actions,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        info,
                        const SizedBox(height: 6),
                        Align(alignment: Alignment.centerRight, child: actions),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildVendorsAndPoSection(
      BuildContext context, POSStore store, Color gold) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Suppliers & Purchase Orders (Auto Stock-In)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            OutlinedButton.icon(
              onPressed: () => _openAddVendorDialog(context, store),
              icon: const Icon(Icons.store, size: 17),
              label: const Text('Add Vendor'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: StitchColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: (store.vendors.isEmpty || store.rawIngredients.isEmpty)
                  ? null
                  : () => _openCreatePoDialog(context, store),
              icon: const Icon(Icons.add_shopping_cart, size: 17),
              label: const Text('New Purchase Order',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Registered Vendors (${store.vendors.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const Divider(height: 18, color: Color(0xFFE2E8F0)),
              ...store.vendors.map((v) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.local_shipping,
                        color: Color(0xFF1E40AF)),
                    title: Text('${v.name} (${v.category})',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      'Ph: ${v.phone}${v.gstin.isNotEmpty ? " • GSTIN: ${v.gstin}" : ""}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: Color(0xFF1E40AF), size: 19),
                      onPressed: () => store.deleteVendor(v.id),
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Purchase Orders History (${store.purchaseOrders.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const Divider(height: 18, color: Color(0xFFE2E8F0)),
              if (store.purchaseOrders.isEmpty)
                const Text('No purchase orders logged yet.',
                    style: TextStyle(color: Colors.grey, fontSize: 13))
              else
                ...store.purchaseOrders.map((po) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${po.id} • ${po.ingredientName} (+${po.quantity} ${po.unit})',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${po.vendorName} • Inv: ${po.invoiceNo} • ${DateFormat("dd MMM hh:mm a").format(po.createdAt)}',
                        style:
                            const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      trailing: Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '₹${po.totalCost.toStringAsFixed(0)}',
                            style: TextStyle(
                                color: gold, fontWeight: FontWeight.bold),
                          ),
                          if (store.isAdmin)
                            IconButton(
                              tooltip: 'Delete / Void Purchase Order',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.delete_outline,
                                  color: Color(0xFFBA1A1A), size: 19),
                              onPressed: () async {
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text('Void Purchase Order ${po.id}?'),
                                    content: Text(
                                      'Delete PO ${po.id} (${po.ingredientName} +${po.quantity} ${po.unit}, ₹${po.totalCost.toStringAsFixed(0)}) and reverse the added stock?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFFBA1A1A),
                                          foregroundColor: Colors.white,
                                        ),
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Void & Reverse'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed == true) {
                                  await store.deletePurchaseOrder(po.id);
                                }
                              },
                            ),
                        ],
                      ),
                    )),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openRawIngredientDialog(BuildContext context, POSStore store,
      {RawIngredient? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final stockCtrl =
        TextEditingController(text: '${existing?.stockLeft ?? 20}');
    final reorderCtrl =
        TextEditingController(text: '${existing?.reorderLevel ?? 5}');
    final unitCtrl = TextEditingController(text: existing?.unit ?? 'kg');
    final costCtrl =
        TextEditingController(text: '${existing?.costPerUnit ?? 120}');
    String? nameError;
    String? stockError;
    String? reorderError;
    String? costError;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title:
              Text(existing == null ? 'Add Raw Material' : 'Edit Raw Material'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  onChanged: (_) => setDlgState(() => nameError = null),
                  decoration: InputDecoration(
                    labelText: 'Material Name *',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    errorText: nameError,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: stockCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) => setDlgState(() => stockError = null),
                        decoration: InputDecoration(
                          labelText: 'Stock Left',
                          isDense: true,
                          border: const OutlineInputBorder(),
                          errorText: stockError,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: unitCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Unit (kg/ltr)',
                            isDense: true,
                            border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: reorderCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) =>
                            setDlgState(() => reorderError = null),
                        decoration: InputDecoration(
                          labelText: 'Low Alert Level',
                          isDense: true,
                          border: const OutlineInputBorder(),
                          errorText: reorderError,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) => setDlgState(() => costError = null),
                        decoration: InputDecoration(
                          labelText: 'Cost/Unit ₹',
                          isDense: true,
                          border: const OutlineInputBorder(),
                          errorText: costError,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final cleanName = nameCtrl.text.trim();
                final s = double.tryParse(stockCtrl.text.trim());
                final r = double.tryParse(reorderCtrl.text.trim());
                final c = double.tryParse(costCtrl.text.trim());

                if (cleanName.isEmpty) {
                  setDlgState(() => nameError = 'Material name is required');
                  return;
                }
                if (s == null || !s.isFinite || s < 0) {
                  setDlgState(() => stockError = 'Must be >= 0');
                  return;
                }
                if (r == null || !r.isFinite || r < 0) {
                  setDlgState(() => reorderError = 'Must be >= 0');
                  return;
                }
                if (c == null || !c.isFinite || c < 0) {
                  setDlgState(() => costError = 'Must be >= 0');
                  return;
                }

                bool ok = false;
                if (existing == null) {
                  ok = await store.addRawIngredient(
                    name: cleanName,
                    stockLeft: s,
                    reorderLevel: r,
                    unit: unitCtrl.text,
                    costPerUnit: c,
                  );
                } else {
                  ok = await store.updateRawIngredient(
                    existing.copyWith(
                      name: cleanName,
                      stockLeft: s,
                      reorderLevel: r,
                      unit: unitCtrl.text.trim().isEmpty
                          ? existing.unit
                          : unitCtrl.text.trim(),
                      costPerUnit: c,
                    ),
                  );
                }
                if (ctx.mounted && ok) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddVendorDialog(
      BuildContext context, POSStore store) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final gstinCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'Kitchen Supplies');
    String? nameError;
    String? phoneError;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Add Supplier / Vendor'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  onChanged: (_) => setDlgState(() => nameError = null),
                  decoration: InputDecoration(
                    labelText: 'Vendor Name *',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    errorText: nameError,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  onChanged: (_) => setDlgState(() => phoneError = null),
                  decoration: InputDecoration(
                    labelText: 'Phone Number *',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    errorText: phoneError,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: gstinCtrl,
                  decoration: const InputDecoration(
                      labelText: 'GSTIN (Optional)',
                      isDense: true,
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: catCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Supply Category',
                      isDense: true,
                      border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final cleanName = nameCtrl.text.trim();
                final cleanPhone = phoneCtrl.text.trim();
                if (cleanName.isEmpty) {
                  setDlgState(() => nameError = 'Vendor name is required');
                  return;
                }
                if (cleanPhone.isEmpty ||
                    !POSStore.isValidOptionalPhone(cleanPhone)) {
                  setDlgState(
                      () => phoneError = 'Enter a valid 10–13 digit phone');
                  return;
                }
                final ok = await store.addVendor(
                  name: cleanName,
                  phone: cleanPhone,
                  gstin: gstinCtrl.text,
                  category: catCtrl.text,
                );
                if (ctx.mounted && ok) Navigator.pop(ctx);
              },
              child: const Text('Add Vendor'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCreatePoDialog(
      BuildContext context, POSStore store) async {
    String vendorId = store.vendors.first.id;
    String ingId = store.rawIngredients.first.id;
    final invCtrl = TextEditingController(text: 'INV-${DateTime.now().millisecond}');
    final qtyCtrl = TextEditingController(text: '10');
    final costCtrl = TextEditingController(
        text: store.rawIngredients.first.costPerUnit.toStringAsFixed(0));
    bool recordExpense = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Create Purchase Order (Stock-In)'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: vendorId,
                  decoration: const InputDecoration(
                      labelText: 'Vendor',
                      isDense: true,
                      border: OutlineInputBorder()),
                  items: store.vendors
                      .map((v) =>
                          DropdownMenuItem(value: v.id, child: Text(v.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => vendorId = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: ingId,
                  decoration: const InputDecoration(
                      labelText: 'Raw Material',
                      isDense: true,
                      border: OutlineInputBorder()),
                  items: store.rawIngredients
                      .map((i) => DropdownMenuItem(
                          value: i.id, child: Text('${i.name} (${i.unit})')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => ingId = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: invCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Supplier Invoice No',
                      isDense: true,
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Quantity',
                            isDense: true,
                            border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Unit Cost ₹',
                            isDense: true,
                            border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: recordExpense,
                  onChanged: (v) =>
                      setModalState(() => recordExpense = v ?? true),
                  title: const Text('Also log to Daily Expense Ledger',
                      style: TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final po = await store.createPurchaseOrder(
                  vendorId: vendorId,
                  invoiceNo: invCtrl.text,
                  ingredientId: ingId,
                  quantity: double.tryParse(qtyCtrl.text.trim()) ?? 0,
                  unitCost: double.tryParse(costCtrl.text.trim()) ?? 0,
                  recordAsExpense: recordExpense,
                );
                if (ctx.mounted && po != null) Navigator.pop(ctx);
              },
              child: const Text('Receive Stock & Log PO'),
            ),
          ],
        ),
      ),
    );
  }
}

class _KPICard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _KPICard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InvTabPill extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _InvTabPill({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? StitchColors.primary : StitchColors.surfaceWhite,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? StitchColors.primary
                  : StitchColors.outlineVariant,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? Colors.white : StitchColors.textDark,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : StitchColors.textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
