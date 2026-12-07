import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../services/pdf_export_service.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';
import '../widgets/admin_dialogs.dart';

class SettlementScreen extends StatelessWidget {
  const SettlementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final s = store.dailySettlement;
    final gold = Theme.of(context).primaryColor;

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
              spacing: 12,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Restaurant Day-End Settlement Ledger',
                      style:
                          TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Deyvee Hotel Restaurant • ${DateFormat('dd MMMM yyyy').format(s.date)}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: gold,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Export / Print PDF Sheet',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () async {
                    try {
                      await PdfExportService.printOrDownloadPdf(s);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                                'Day-End Settlement PDF downloaded successfully!'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text('Error generating PDF: $e'),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Full-Width Overview Cards
            LayoutBuilder(
              builder: (context, constraints) {
                final tiles = [
                  _StatTile(
                    title: 'Opening Cash Balance',
                    value: '₹${s.openingBalance.toStringAsFixed(2)}',
                    color: Colors.blueGrey,
                    icon: Icons.account_balance_wallet,
                  ),
                  _StatTile(
                    title: 'Dine-In Food Sales',
                    value: '₹${s.dineInFoodSales.toStringAsFixed(2)}',
                    color: const Color(0xFF1E40AF),
                    icon: Icons.restaurant,
                  ),
                  _StatTile(
                    title: 'Takeaway / Parcel Sales',
                    value: '₹${s.takeawaySales.toStringAsFixed(2)}',
                    color: gold,
                    icon: Icons.takeout_dining,
                  ),
                  _StatTile(
                    title: 'Beverages & Desserts',
                    value: '₹${s.beveragesDessertsSales.toStringAsFixed(2)}',
                    color: Color(0xFF00497F),
                    icon: Icons.icecream,
                  ),
                ];

                if (constraints.maxWidth >= 820) {
                  return Row(
                    children: [
                      for (int i = 0; i < tiles.length; i++) ...[
                        Expanded(child: tiles[i]),
                        if (i < tiles.length - 1) const SizedBox(width: 14),
                      ],
                    ],
                  );
                }

                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: tiles
                      .map((t) => SizedBox(
                            width: constraints.maxWidth < 460
                                ? constraints.maxWidth
                                : (constraints.maxWidth - 12) / 2,
                            child: t,
                          ))
                      .toList(),
                );
              },
            ),

            const SizedBox(height: 24),

            // Main Comparison Grid (stacks cleanly on mobile/tablet, side-by-side on desktop)
            LayoutBuilder(
              builder: (context, gridConstraints) {
                final isWideGrid = gridConstraints.maxWidth >= 880;
                final collectionsCard = Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                          const Row(
                            children: [
                              Icon(Icons.payments, color: Color(0xFF15803D)),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Daily Collections & Digital Settlement',
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 24, color: Color(0xFFE2E8F0)),
                          _ledgerRow('Dine-In Food Sales (Restaurant)',
                              s.dineInFoodSales,
                              isCredit: true),
                          _ledgerRow(
                              'Takeaway / Parcel Orders', s.takeawaySales,
                              isCredit: true),
                          _ledgerRow('Beverages, Shakes & Desserts',
                              s.beveragesDessertsSales,
                              isCredit: true),
                          if (s.discountsTotal > 0)
                            _ledgerRow('Less: Discounts & Coupons',
                                -s.discountsTotal),
                          _ledgerRow('CGST, SGST & Service Charge',
                              s.taxAndServiceCollected,
                              isCredit: true),
                          const Divider(color: StitchColors.outlineVariant),
                          _ledgerRow('Total Gross Revenue', s.totalRevenue,
                              isBold: true),
                          const SizedBox(height: 16),
                          const Text(
                            'Less: Non-Cash / Digital Payments',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB45309)),
                          ),
                          const SizedBox(height: 8),
                          _ledgerRow(
                              'Less: UPI / GPay Received', -s.gpayReceived),
                          _ledgerRow(
                              'Less: Card Payment Received', -s.cardReceived),
                          if (s.complimentaryNC > 0)
                            _ledgerRow('Less: Complimentary / Staff Meals',
                                -s.complimentaryNC),
                          const SizedBox(height: 16),
                          const Divider(color: Color(0xFF8F6F6C)),
                          _ledgerRow(
                            'Net Physical Cash Collected',
                            s.netCashCollected,
                            isBold: true,
                            highlightColor: Color(0xFF15803D),
                          ),
                        ],
                      ),
                  );

                  // Right Panel: Operational Expenses Ledger
                  final expensesCard = Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      (gridConstraints.maxWidth - 48).clamp(180, 500),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.receipt, color: Color(0xFF1E40AF)),
                                    SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        'Daily Kitchen & Expense Ledger',
                                        style: TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    'Total: ₹${s.totalExpenses.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1E40AF)),
                                  ),
                                  if (store.isAdmin)
                                    TextButton.icon(
                                      onPressed: () =>
                                          AdminExpenseDialog.show(context),
                                      icon: const Icon(Icons.add, size: 16),
                                      label: const Text('Add Expense'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const Divider(height: 24, color: Color(0xFFE2E8F0)),
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: s.expenses.length,
                            separatorBuilder: (_, _) =>
                                const Divider(color: Color(0xFFEBE8E3), height: 1),
                            itemBuilder: (context, index) {
                              final e = s.expenses[index];
                              final badgeAndTitle = Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Color(0xFFEBE8E3),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      e.voucherNo,
                                      style: const TextStyle(
                                          fontSize: 10, color: Colors.grey),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      e.title,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ),
                                ],
                              );
                              final amountAndActions = Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '₹${e.amount.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  if (store.isAdmin) ...[
                                    const SizedBox(width: 6),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(Icons.edit_outlined,
                                          size: 16, color: gold),
                                      tooltip: 'Edit Expense',
                                      onPressed: () => AdminExpenseDialog.show(
                                        context,
                                        existing: e,
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.delete_outline,
                                          size: 16, color: StitchColors.error),
                                      tooltip: 'Delete Expense',
                                      onPressed: () async {
                                        final confirmed =
                                            await showDialog<bool>(
                                          context: context,
                                          builder: (dlgCtx) => AlertDialog(
                                            title: const Text(
                                                'Delete Expense Voucher?'),
                                            content: Text(
                                              'Remove "${e.title}" (${e.voucherNo}, ₹${e.amount.toStringAsFixed(2)}) from today\'s ledger?',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.pop(
                                                    dlgCtx, false),
                                                child: const Text('Cancel'),
                                              ),
                                              ElevatedButton(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      StitchColors.error,
                                                  foregroundColor: Colors.white,
                                                ),
                                                onPressed: () => Navigator.pop(
                                                    dlgCtx, true),
                                                child: const Text('Delete'),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirmed == true) {
                                          await store.deleteExpense(e.id);
                                        }
                                      },
                                    ),
                                  ],
                                ],
                              );
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: isWideGrid
                                    ? Row(
                                        children: [
                                          Expanded(child: badgeAndTitle),
                                          const SizedBox(width: 8),
                                          amountAndActions,
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          badgeAndTitle,
                                          const SizedBox(height: 4),
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: amountAndActions,
                                          ),
                                        ],
                                      ),
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                          const Divider(
                              color: StitchColors.outlineVariant, height: 24),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: StitchColors.textDark,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Net Closing Cash Balance',
                                          style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                              color: Colors.white)),
                                      SizedBox(height: 2),
                                      Text(
                                          'Opening Cash + Cash Collections - Expenses',
                                          style: TextStyle(
                                              fontSize: 11.5,
                                              color: Color(0xFFCBD5E1))),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '₹${s.closingBalance.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );

                if (isWideGrid) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: collectionsCard),
                      const SizedBox(width: 20),
                      Expanded(flex: 4, child: expensesCard),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    collectionsCard,
                    const SizedBox(height: 16),
                    expensesCard,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _ledgerRow(String label, double amount,
      {bool isCredit = false, bool isBold = false, Color? highlightColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: isBold ? 14 : 13,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: isBold ? const Color(0xFF0F172A) : Color(0xFF475569),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${amount >= 0 ? '₹' : '-₹'}${amount.abs().toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: isBold ? 16 : 14,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: highlightColor ??
                  (isCredit
                      ? Color(0xFF15803D)
                      : (amount < 0 ? Color(0xFF1E40AF) : const Color(0xFF0F172A))),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String title;
  final String value;
  final Color color;
  final IconData icon;

  const _StatTile({
    required this.title,
    required this.value,
    required this.color,
    required this.icon,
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
                    maxLines: 2,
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
