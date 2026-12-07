import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../services/pdf_export_service.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';
import '../widgets/receipt_dialog.dart';
import 'settlement_screen.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _subTab = 0; // 0: Detailed Reports & Analysis, 1: Day-End Settlement
  String _range = 'Today'; // 'Today' | '7 Days' | 'Month' | 'All Time'
  String? _selectedTable;
  String _tableFilter = 'All'; // 'All' | 'Activity' | 'Open'

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final gold = Theme.of(context).primaryColor;
    final report = store.buildAnalyticsReport(_range);

    if (_subTab == 1) {
      return Column(
        children: [
          _buildSubTabHeader(context, report, gold),
          const Expanded(child: SettlementScreen()),
        ],
      );
    }

    return Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        primary: true,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTopHeader(context, report, gold),
            const SizedBox(height: 20),

            // Executive KPI Strip
            LayoutBuilder(
              builder: (context, constraints) {
                final kpis = [
                  _ReportKPI(
                    title: 'Gross Revenue',
                    value: '₹${report.grossRevenue.toStringAsFixed(2)}',
                    subtitle: '${report.paidOrdersCount} settled bills',
                    icon: Icons.currency_rupee,
                    color: const Color(0xFF1E40AF),
                  ),
                  _ReportKPI(
                    title: 'Net Taxable Sales',
                    value: '₹${report.netSales.toStringAsFixed(2)}',
                    subtitle:
                        'GST: ₹${(report.cgstTotal + report.sgstTotal).toStringAsFixed(2)} • Disc: ₹${report.totalDiscounts.toStringAsFixed(0)}',
                    icon: Icons.receipt_long,
                    color: Color(0xFF00497F),
                  ),
                  _ReportKPI(
                    title: 'Avg Order Value',
                    value: '₹${report.averageOrderValue.toStringAsFixed(2)}',
                    subtitle:
                        'Orders: ${report.totalOrders} • PO Spend: ₹${report.purchaseSpendTotal.toStringAsFixed(0)}',
                    icon: Icons.trending_up,
                    color: gold,
                  ),
                  _ReportKPI(
                    title: 'Open Running Tables',
                    value: '₹${report.openOrdersTotal.toStringAsFixed(2)}',
                    subtitle: '${report.openOrdersCount} table(s) active',
                    icon: Icons.table_restaurant,
                    color: Color(0xFFB45309),
                  ),
                  _ReportKPI(
                    title: 'Dine-In vs Takeaway',
                    value:
                        '₹${report.dineInRevenue.toStringAsFixed(0)} / ₹${report.takeawayRevenue.toStringAsFixed(0)}',
                    subtitle:
                        'Veg: ₹${report.vegRevenue.toStringAsFixed(0)} • Non-Veg: ₹${report.nonVegRevenue.toStringAsFixed(0)}',
                    icon: Icons.pie_chart,
                    color: Color(0xFF6B21A8),
                  ),
                ];

                if (constraints.maxWidth >= 820) {
                  return Row(
                    children: [
                      for (int i = 0; i < kpis.length; i++) ...[
                        Expanded(child: kpis[i]),
                        if (i < kpis.length - 1) const SizedBox(width: 12),
                      ],
                    ],
                  );
                }

                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children:
                      kpis.map((k) => SizedBox(width: 240, child: k)).toList(),
                );
              },
            ),

            const SizedBox(height: 22),

            // Charts Row: Trend BarChart + Category Donut/Breakdown
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 920;
                final trendCard = _buildTrendChartCard(context, report);
                final catCard = _buildCategoryCard(context, report, gold);

                if (isWide) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 3, child: trendCard),
                        const SizedBox(width: 18),
                        Expanded(flex: 2, child: catCard),
                      ],
                    ),
                  );
                }
                return Column(
                  children: [
                    trendCard,
                    const SizedBox(height: 16),
                    catCard,
                  ],
                );
              },
            ),

            const SizedBox(height: 22),

            // Payment Mode Split & Tax / Veg Breakdown
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final paymentCard = _buildPaymentBreakdownCard(context, report);
                final taxMixCard = _buildTaxAndDietaryCard(context, report, gold);

                if (isWide) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: paymentCard),
                        const SizedBox(width: 18),
                        Expanded(child: taxMixCard),
                      ],
                    ),
                  );
                }
                return Column(
                  children: [
                    paymentCard,
                    const SizedBox(height: 16),
                    taxMixCard,
                  ],
                );
              },
            ),

            const SizedBox(height: 22),

            // Order Types Split & Revenue Leakage / Audit Control Card
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final orderTypesCard = Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.storefront,
                              color: Color(0xFF1E40AF), size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Order Type Split & Operations',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 22, color: Color(0xFFE2E8F0)),
                      _kvRow('Dine-In Revenue',
                          '₹${report.dineInRevenue.toStringAsFixed(2)}'),
                      _kvRow('Delivery Revenue',
                          '₹${report.deliveryRevenue.toStringAsFixed(2)}'),
                      _kvRow('Pick Up / Counter Takeaway',
                          '₹${report.pickupRevenue.toStringAsFixed(2)}'),
                      _kvRow('Advance / Scheduled Orders',
                          '₹${report.advanceRevenue.toStringAsFixed(2)}'),
                      _kvRow('Guest QR Self-Order Sales',
                          '₹${report.qrRevenue.toStringAsFixed(2)}'),
                      const Divider(color: Color(0xFFE2E8F0)),
                      _kvRow(
                        'Avg Table Turnaround Time',
                        '${report.avgTurnaroundMinutes} min',
                        isBold: true,
                        color: const Color(0xFF1E40AF),
                      ),
                    ],
                  ),
                );
                final leakageCard = Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.security,
                              color: StitchColors.warning, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Revenue Leakage & Audit Summary',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 22, color: Color(0xFFE2E8F0)),
                      _kvRow('Bills Re-Printed',
                          '${report.reprintedBillsCount} reprints'),
                      _kvRow('Bills Modified After Print',
                          '${report.modifiedBillsCount} bills'),
                      _kvRow('Cancelled KOTs',
                          '${report.cancelledKotsCount} tickets'),
                      _kvRow(
                        'Complimentary / Waived-Off (${report.complimentaryOrdersCount})',
                        '₹${report.complimentaryTotal.toStringAsFixed(2)}',
                      ),
                      _kvRow(
                        'Sales Returns (${report.returnedOrdersCount})',
                        '₹${report.returnsTotal.toStringAsFixed(2)}',
                        color: report.returnsTotal > 0
                            ? StitchColors.error
                            : null,
                      ),
                      const Divider(color: Color(0xFFE2E8F0)),
                      _kvRow(
                        'Due / Pay Later Pending (${report.dueOrdersCount})',
                        '₹${report.duePendingTotal.toStringAsFixed(2)}',
                        isBold: true,
                        color: report.duePendingTotal > 0
                            ? StitchColors.warningText
                            : StitchColors.success,
                      ),
                    ],
                  ),
                );

                if (isWide) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: orderTypesCard),
                        const SizedBox(width: 18),
                        Expanded(child: leakageCard),
                      ],
                    ),
                  );
                }
                return Column(
                  children: [
                    orderTypesCard,
                    const SizedBox(height: 16),
                    leakageCard,
                  ],
                );
              },
            ),

            const SizedBox(height: 22),

            // Top Selling Dishes & Staff Performance
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 920;
                final dishesCard = _buildTopDishesCard(context, report, gold);
                final staffCard = _buildStaffCard(context, report);

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: dishesCard),
                      const SizedBox(width: 18),
                      Expanded(flex: 2, child: staffCard),
                    ],
                  );
                }
                return Column(
                  children: [
                    dishesCard,
                    const SizedBox(height: 16),
                    staffCard,
                  ],
                );
              },
            ),

            const SizedBox(height: 22),

            // Table-Wise Performance Matrix
            _buildTablePerformanceCard(context, report, gold),
          ],
        ),
      ),
    );
  }

  Widget _buildSubTabSwitcher() {
    return LayoutBuilder(
      builder: (context, tabConstraints) {
        if (tabConstraints.maxWidth >= 560) {
          return SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                icon: Icon(Icons.analytics_outlined, size: 17),
                label: Text('Sales & Performance Reports',
                    maxLines: 1, softWrap: false),
              ),
              ButtonSegment(
                value: 1,
                icon: Icon(Icons.account_balance_outlined, size: 17),
                label: Text('Day-End Settlement Ledger',
                    maxLines: 1, softWrap: false),
              ),
            ],
            selected: {_subTab},
            onSelectionChanged: (v) => setState(() => _subTab = v.first),
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Sales Reports'),
              selected: _subTab == 0,
              onSelected: (_) => setState(() => _subTab = 0),
            ),
            ChoiceChip(
              label: const Text('Settlement Ledger'),
              selected: _subTab == 1,
              onSelected: (_) => setState(() => _subTab = 1),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSubTabHeader(
      BuildContext context, DetailedAnalyticsReport report, Color gold) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
      child: _buildSubTabSwitcher(),
    );
  }

  Widget _buildTopHeader(
      BuildContext context, DetailedAnalyticsReport report, Color gold) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Admin Reports & Detailed Analysis',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Deyvee Hotel Restaurant • Comprehensive item, table, category, tax & staff analytics',
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 12),
            _buildSubTabSwitcher(),
          ],
        ),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: ['Today', '7 Days', 'Month', 'All Time'].map((label) {
                final active = _range == label;
                return ChoiceChip(
                  label: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  selected: active,
                  selectedColor: const Color(0xFF1E40AF),
                  backgroundColor: Colors.white,
                  checkmarkColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _range = label),
                );
              }).toList(),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: gold,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              ),
              onPressed: () async {
                await PdfExportService.printOrDownloadAnalyticsPdf(report);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      behavior: SnackBarBehavior.floating,
                      content: Text('Detailed Sales Report PDF exported!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.picture_as_pdf, size: 18),
              label: const Text('Export Report PDF',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTrendChartCard(
      BuildContext context, DetailedAnalyticsReport report) {
    final maxVal = report.timeSeries.fold<double>(
        0, (m, b) => b.revenue > m ? b.revenue : m);
    final roundedMax = maxVal <= 0
        ? 500.0
        : ((maxVal / 500).ceil() * 500).toDouble().clamp(500.0, 500000.0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Revenue Trend (${report.rangeLabel})',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Peak: ₹${maxVal.toStringAsFixed(0)}',
                style: const TextStyle(
                    color: Color(0xFF1E40AF),
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: roundedMax,
                barTouchData: BarTouchData(enabled: true),
                titlesData: FlTitlesData(
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i >= 0 && i < report.timeSeries.length) {
                          if (report.timeSeries.length > 8 && i % 2 != 0) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              report.timeSeries[i].label,
                              style: const TextStyle(fontSize: 10),
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 48,
                      interval: roundedMax / 4,
                      getTitlesWidget: (v, _) => Text(
                        '₹${v.toInt()}',
                        style: const TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    ),
                  ),
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(report.timeSeries.length, (i) {
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: report.timeSeries[i].revenue,
                        color: const Color(0xFF1E40AF),
                        width: report.timeSeries.length > 7 ? 14 : 26,
                        borderRadius: BorderRadius.circular(5),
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
  }

  Widget _buildCategoryCard(
      BuildContext context, DetailedAnalyticsReport report, Color gold) {
    final palette = [
      const Color(0xFF1E40AF),
      const Color(0xFFB45309),
      const Color(0xFF00497F),
      const Color(0xFF15803D),
      const Color(0xFF6B21A8),
      Colors.pinkAccent,
      const Color(0xFF0D9488),
    ];

    return Container(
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
            'Category Sales Share',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          if (report.categoryBreakdown.isEmpty)
            const SizedBox(
              height: 200,
              child: Center(
                child: Text(
                  'No settled sales data yet for this period.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            )
          else ...[
            SizedBox(
              height: 130,
              child: PieChart(
                PieChartData(
                  centerSpaceRadius: 34,
                  sectionsSpace: 2,
                  sections: List.generate(
                    report.categoryBreakdown.length,
                    (i) {
                      final c = report.categoryBreakdown[i];
                      return PieChartSectionData(
                        value: c.revenue,
                        color: palette[i % palette.length],
                        radius: 24,
                        showTitle: false,
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            ...List.generate(
              report.categoryBreakdown.length,
              (i) {
                final c = report.categoryBreakdown[i];
                final col = palette[i % palette.length];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(Icons.circle, size: 9, color: col),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${c.category} (${c.unitsSold})',
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${c.sharePercent.toStringAsFixed(1)}% • ₹${c.revenue.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentBreakdownCard(
      BuildContext context, DetailedAnalyticsReport report) {
    final total = report.grossRevenue > 0 ? report.grossRevenue : 1.0;
    final rows = [
      ('UPI / QR Payments', report.upiTotal, const Color(0xFF1E40AF)),
      ('Cash Payments', report.cashTotal, Color(0xFF15803D)),
      ('Card Swipe / POS', report.cardTotal, Color(0xFF00497F)),
      ('Split Bills (Included Above)', report.splitTotal, Color(0xFFB45309)),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.payments_outlined, color: Color(0xFF1E40AF), size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Payment Mode Analysis',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const Divider(height: 22, color: Color(0xFFE2E8F0)),
          ...rows.map((r) {
            final pct = (r.$2 / total).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(r.$1, style: const TextStyle(fontSize: 13)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '₹${r.$2.toStringAsFixed(2)} (${(pct * 100).toStringAsFixed(1)}%)',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: r.$3),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 6,
                      backgroundColor: Color(0xFFEBE8E3),
                      color: r.$3,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTaxAndDietaryCard(
      BuildContext context, DetailedAnalyticsReport report, Color gold) {
    final totalFood = (report.vegRevenue + report.nonVegRevenue) > 0
        ? (report.vegRevenue + report.nonVegRevenue)
        : 1.0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance, color: gold, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Tax Register & Dietary Mix',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const Divider(height: 22, color: Color(0xFFE2E8F0)),
          _kvRow('Net Taxable Food Sales',
              '₹${report.netSales.toStringAsFixed(2)}'),
          _kvRow('CGST Collected (2.5%)',
              '₹${report.cgstTotal.toStringAsFixed(2)}'),
          _kvRow('SGST Collected (2.5%)',
              '₹${report.sgstTotal.toStringAsFixed(2)}'),
          _kvRow('Service Charge (5%)',
              '₹${report.serviceChargeTotal.toStringAsFixed(2)}'),
          const Divider(color: Color(0xFFE2E8F0)),
          _kvRow(
            'Total Gross Billed',
            '₹${report.grossRevenue.toStringAsFixed(2)}',
            isBold: true,
            color: const Color(0xFF1E40AF),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                'Veg: ₹${report.vegRevenue.toStringAsFixed(0)} (${((report.vegRevenue / totalFood) * 100).toStringAsFixed(0)}%)',
                style: const TextStyle(color: Color(0xFF15803D), fontSize: 12),
              ),
              Text(
                'Non-Veg: ₹${report.nonVegRevenue.toStringAsFixed(0)} (${((report.nonVegRevenue / totalFood) * 100).toStringAsFixed(0)}%)',
                style: const TextStyle(color: StitchColors.error, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopDishesCard(
      BuildContext context, DetailedAnalyticsReport report, Color gold) {
    final totalFood = report.topDishes.fold<double>(0, (s, d) => s + d.revenue);

    return Container(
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
            'Top Selling Dishes (Item-Wise Analysis)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const Divider(height: 22, color: Color(0xFFE2E8F0)),
          if (report.topDishes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No dishes sold in the selected period.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: report.topDishes.length,
              separatorBuilder: (_, _) =>
                  const Divider(color: Color(0xFFEBE8E3), height: 1),
              itemBuilder: (_, i) {
                final d = report.topDishes[i];
                final share =
                    totalFood > 0 ? (d.revenue / totalFood) * 100 : 0.0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '#${i + 1}',
                          style: TextStyle(
                            color: i < 3 ? gold : Colors.grey,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.circle,
                        size: 9,
                        color: d.isVeg ? StitchColors.success : StitchColors.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13)),
                            Text(
                              '${d.category} • ${d.unitsSold} portion(s) sold',
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '₹${d.revenue.toStringAsFixed(0)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E40AF)),
                          ),
                          Text(
                            '${share.toStringAsFixed(1)}% share',
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildStaffCard(
      BuildContext context, DetailedAnalyticsReport report) {
    return Container(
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
            'Staff Billing Performance',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const Divider(height: 22, color: Color(0xFFE2E8F0)),
          if (report.staffPerformance.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No settled orders by staff in this period.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: report.staffPerformance.length,
              separatorBuilder: (_, _) =>
                  const Divider(color: Color(0xFFEBE8E3), height: 1),
              itemBuilder: (_, i) {
                final s = report.staffPerformance[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.staffName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13.5)),
                          Text('${s.ordersHandled} bill(s) settled',
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 11.5)),
                        ],
                      ),
                      Text(
                        '₹${s.totalBilled.toStringAsFixed(2)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF15803D),
                            fontSize: 14),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildTablePerformanceCard(
      BuildContext context, DetailedAnalyticsReport report, Color gold) {
    final store = context.read<POSStore>();
    final allTables = report.tablePerformance;
    final activeTablesCount =
        allTables.where((t) => t.orderCount > 0 || t.hasOpenOrder).length;
    final openTablesCount = allTables.where((t) => t.hasOpenOrder).length;

    final visibleTables = allTables.where((t) {
      if (_tableFilter == 'Activity') {
        return t.orderCount > 0 || t.hasOpenOrder;
      }
      if (_tableFilter == 'Open') {
        return t.hasOpenOrder;
      }
      return true;
    }).toList();

    TableSalesStat? selectedStat;
    if (allTables.isNotEmpty) {
      selectedStat = allTables.cast<TableSalesStat?>().firstWhere(
            (t) => t?.tableNumber == _selectedTable,
            orElse: () => null,
          );
      selectedStat ??= allTables.firstWhere(
        (t) => t.hasOpenOrder || t.orderCount > 0,
        orElse: () => allTables.first,
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: StitchColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Table-Wise Revenue & Detailed Split',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: StitchColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tap any table card below to inspect itemized dishes, taxes, payment modes & bills (${allTables.length} tables / counters)',
                    style: const TextStyle(
                        color: StitchColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _tableFilterChip('All', 'All (${allTables.length})'),
                  _tableFilterChip(
                      'Activity', 'With Sales / Open ($activeTablesCount)'),
                  _tableFilterChip('Open', 'Open Now ($openTablesCount)'),
                ],
              ),
            ],
          ),
          const Divider(height: 22, color: StitchColors.outlineVariant),
          if (visibleTables.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: StitchColors.surfaceLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'No tables match the current filter.',
                style: TextStyle(color: StitchColors.textMuted, fontSize: 13),
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: visibleTables.map((t) {
                final active = t.hasOpenOrder;
                final hasSales = t.orderCount > 0;
                final isSelected = selectedStat?.tableNumber == t.tableNumber;

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _selectedTable = t.tableNumber),
                    child: Container(
                      width: 222,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFFEFF6FF)
                            : StitchColors.surfaceLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          width: isSelected ? 2 : 1,
                          color: isSelected
                              ? StitchColors.primary
                              : active
                                  ? StitchColors.warning.withValues(alpha: 0.65)
                                  : hasSales
                                      ? StitchColors.primary
                                          .withValues(alpha: 0.45)
                                      : StitchColors.outlineVariant,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  t.tableNumber,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: StitchColors.textDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: active
                                      ? StitchColors.warningBg
                                      : StitchColors.successBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  active ? 'OPEN' : 'FREE',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: active
                                        ? StitchColors.warningText
                                        : StitchColors.successText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Settled: ₹${t.totalRevenue.toStringAsFixed(0)}',
                            style: TextStyle(
                              color: hasSales
                                  ? StitchColors.primary
                                  : StitchColors.textMuted,
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            '${t.orderCount} bill(s) • ${t.totalItemsSold} item(s) • Avg ₹${t.averageBill.toStringAsFixed(0)}',
                            style: const TextStyle(
                                color: StitchColors.textMuted, fontSize: 11),
                          ),
                          if (active)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'Running: ₹${t.openAmount.toStringAsFixed(0)} (${t.openOrdersCount} open)',
                                style: const TextStyle(
                                  color: StitchColors.warning,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          if (t.discountsTotal > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Discounts: ₹${t.discountsTotal.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  color: StitchColors.info,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          if (selectedStat != null) ...[
            const SizedBox(height: 22),
            const Divider(height: 1, color: StitchColors.outlineVariant),
            const SizedBox(height: 20),
            _buildSelectedTableDetailPanel(
              context,
              store,
              report,
              allTables,
              selectedStat,
            ),
          ],
        ],
      ),
    );
  }

  Widget _tableFilterChip(String value, String label) {
    final selected = _tableFilter == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : StitchColors.textDark,
        ),
      ),
      selected: selected,
      selectedColor: StitchColors.primary,
      backgroundColor: StitchColors.surfaceLow,
      side: BorderSide(
        color: selected ? StitchColors.primary : StitchColors.outlineVariant,
      ),
      onSelected: (_) => setState(() => _tableFilter = value),
    );
  }

  Widget _buildSelectedTableDetailPanel(
    BuildContext context,
    POSStore store,
    DetailedAnalyticsReport report,
    List<TableSalesStat> allTables,
    TableSalesStat t,
  ) {
    final totalDietary = t.vegRevenue + t.nonVegRevenue;
    final settledTotalForPay =
        t.upiTotal + t.cashTotal + t.cardTotal + t.splitTotal;
    final totalDishesRev =
        t.dishes.fold<double>(0.0, (sum, d) => sum + d.revenue);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: StitchColors.surfaceLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StitchColors.outlineVariant, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: StitchColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.table_restaurant_rounded,
                        color: StitchColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${t.tableNumber} — Detailed Sales Split',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: StitchColors.textDark,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: t.hasOpenOrder
                                      ? StitchColors.warningBg
                                      : StitchColors.successBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  t.hasOpenOrder
                                      ? 'OPEN (${t.openOrdersCount} ACTIVE)'
                                      : 'FREE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: t.hasOpenOrder
                                        ? StitchColors.warningText
                                        : StitchColors.successText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Range: ${report.rangeLabel} • ${t.orderCount} settled bill(s) • ${t.openOrdersCount} running order(s) • ${t.totalItemsSold} dish qty',
                            style: const TextStyle(
                              fontSize: 12,
                              color: StitchColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: StitchColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: StitchColors.outlineVariant),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: t.tableNumber,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded,
                        color: StitchColors.textDark),
                    style: const TextStyle(
                      color: StitchColors.textDark,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    items: allTables.map((item) {
                      final tag = item.hasOpenOrder
                          ? ' (Open ₹${item.openAmount.toStringAsFixed(0)})'
                          : item.totalRevenue > 0
                              ? ' (₹${item.totalRevenue.toStringAsFixed(0)})'
                              : '';
                      return DropdownMenuItem<String>(
                        value: item.tableNumber,
                        child: Text('${item.tableNumber}$tag'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedTable = val);
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _tableStatTile(
                title: 'Settled Sales',
                value: '₹${t.totalRevenue.toStringAsFixed(0)}',
                subtitle:
                    '${t.orderCount} bill(s) • Avg ₹${t.averageBill.toStringAsFixed(0)}',
                color: StitchColors.success,
                icon: Icons.payments_outlined,
              ),
              _tableStatTile(
                title: 'Running / Unbilled',
                value: '₹${t.openAmount.toStringAsFixed(0)}',
                subtitle: t.hasOpenOrder
                    ? '${t.openOrdersCount} open table bill(s)'
                    : 'No open bill on table',
                color: StitchColors.warning,
                icon: Icons.hourglass_top_rounded,
              ),
              _tableStatTile(
                title: 'Combined Sales Exposure',
                value: '₹${t.combinedExposure.toStringAsFixed(0)}',
                subtitle: 'Settled + Running total',
                color: StitchColors.primary,
                icon: Icons.account_balance_wallet_outlined,
              ),
              _tableStatTile(
                title: 'Net Sales & Discounts',
                value: '₹${t.netSales.toStringAsFixed(0)}',
                subtitle:
                    'Discounts: ₹${t.discountsTotal.toStringAsFixed(0)}',
                color: StitchColors.info,
                icon: Icons.local_offer_outlined,
              ),
              _tableStatTile(
                title: 'Taxes & Service Charge',
                value:
                    '₹${(t.totalTax + t.serviceChargeTotal).toStringAsFixed(2)}',
                subtitle:
                    'CGST ₹${t.cgstTotal.toStringAsFixed(2)} · SGST ₹${t.sgstTotal.toStringAsFixed(2)} · Svc ₹${t.serviceChargeTotal.toStringAsFixed(2)}',
                color: StitchColors.textDark,
                icon: Icons.receipt_long_outlined,
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final paymentCard = _buildTableSubCard(
                title: 'Payment Modes & Veg/Non-Veg Split',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _splitProgressRow(
                      'UPI Payments',
                      t.upiTotal,
                      settledTotalForPay,
                      StitchColors.info,
                    ),
                    _splitProgressRow(
                      'Cash Payments',
                      t.cashTotal,
                      settledTotalForPay,
                      StitchColors.success,
                    ),
                    _splitProgressRow(
                      'Card Payments',
                      t.cardTotal,
                      settledTotalForPay,
                      StitchColors.warning,
                    ),
                    _splitProgressRow(
                      'Split Bills',
                      t.splitTotal,
                      settledTotalForPay,
                      StitchColors.primary,
                    ),
                    const Divider(height: 18, color: StitchColors.outlineVariant),
                    const Text(
                      'Item Dietary Mix (Settled + Running)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: StitchColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _splitProgressRow(
                      'Veg Dishes',
                      t.vegRevenue,
                      totalDietary,
                      StitchColors.success,
                    ),
                    _splitProgressRow(
                      'Non-Veg Dishes',
                      t.nonVegRevenue,
                      totalDietary,
                      StitchColors.error,
                    ),
                  ],
                ),
              );

              final staffCard = _buildTableSubCard(
                title: 'Staff Serving & Billing Attribution',
                child: t.staffBreakdown.isEmpty
                    ? const Text(
                        'No staff orders recorded on this table in this date range.',
                        style: TextStyle(
                            color: StitchColors.textMuted, fontSize: 12.5),
                      )
                    : Column(
                        children: t.staffBreakdown
                            .map(
                              (s) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 14,
                                          backgroundColor: StitchColors.primary
                                              .withValues(alpha: 0.12),
                                          child: Text(
                                            s.staffName.isNotEmpty
                                                ? s.staffName[0].toUpperCase()
                                                : 'S',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: StitchColors.primary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.staffName,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                                color: StitchColors.textDark,
                                              ),
                                            ),
                                            Text(
                                              '${s.ordersHandled} order(s)',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: StitchColors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Text(
                                      '₹${s.totalBilled.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                        color: StitchColors.textDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
              );

              if (constraints.maxWidth >= 780) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: paymentCard),
                    const SizedBox(width: 14),
                    Expanded(child: staffCard),
                  ],
                );
              }
              return Column(
                children: [
                  paymentCard,
                  const SizedBox(height: 12),
                  staffCard,
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          _buildTableSubCard(
            title:
                'Dishes Sold & Running on ${t.tableNumber} (${t.dishes.length} dish types · ${t.totalItemsSold} total qty)',
            child: t.dishes.isEmpty
                ? const Text(
                    'No dishes ordered on this table for the selected range.',
                    style:
                        TextStyle(color: StitchColors.textMuted, fontSize: 12.5),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (t.hasOpenOrder)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: StitchColors.warningBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Includes items from currently running open order(s) as well as settled bills.',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: StitchColors.warningText,
                            ),
                          ),
                        ),
                      ...t.dishes.map((d) {
                        final share = totalDishesRev > 0
                            ? (d.revenue / totalDishesRev) * 100
                            : 0.0;
                        final unitAvg =
                            d.unitsSold > 0 ? d.revenue / d.unitsSold : 0.0;
                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                  color: StitchColors.surfaceMid, width: 1),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: d.isVeg
                                      ? StitchColors.success
                                      : StitchColors.error,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: StitchColors.textDark,
                                      ),
                                    ),
                                    Text(
                                      '${d.category} • Avg ₹${unitAvg.toStringAsFixed(0)}/unit',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: StitchColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: StitchColors.surfaceLow,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                      color: StitchColors.outlineVariant),
                                ),
                                child: Text(
                                  'x${d.unitsSold}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: StitchColors.textDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              SizedBox(
                                width: 92,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₹${d.revenue.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                        color: StitchColors.primary,
                                      ),
                                    ),
                                    Text(
                                      '${share.toStringAsFixed(1)}%',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: StitchColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
          ),
          const SizedBox(height: 14),
          _buildTableSubCard(
            title:
                'Bills & Order Ledger on ${t.tableNumber} (${t.orders.length} order(s))',
            child: t.orders.isEmpty
                ? const Text(
                    'No orders recorded for this table in this date range.',
                    style:
                        TextStyle(color: StitchColors.textMuted, fontSize: 12.5),
                  )
                : Column(
                    children: t.orders
                        .map((order) =>
                            _buildTableOrderLedgerRow(context, store, order))
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _tableStatTile({
    required String title,
    required String value,
    required String subtitle,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      width: 218,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: StitchColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: StitchColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11,
              color: StitchColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableSubCard({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: StitchColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: StitchColors.textDark,
            ),
          ),
          const Divider(height: 16, color: StitchColors.outlineVariant),
          child,
        ],
      ),
    );
  }

  Widget _splitProgressRow(
      String label, double amount, double total, Color color) {
    final pct = total > 0 ? (amount / total).clamp(0.0, 1.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: StitchColors.textDark),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '₹${amount.toStringAsFixed(0)} (${(pct * 100).toStringAsFixed(0)}%)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: amount > 0 ? color : StitchColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 6,
              backgroundColor: StitchColors.surfaceMid,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableOrderLedgerRow(
      BuildContext context, POSStore store, BillOrder order) {
    final timeStr = DateFormat('dd MMM yyyy, hh:mm a').format(order.createdAt);
    final orderKots = store.kots.where((k) => k.orderId == order.id).toList();
    final isOpen = order.isOpen;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isOpen ? const Color(0xFFFFFBEB) : StitchColors.surfaceLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isOpen
              ? StitchColors.warning.withValues(alpha: 0.65)
              : StitchColors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    order.id,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: StitchColors.textDark,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: isOpen
                          ? StitchColors.warningBg
                          : StitchColors.successBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isOpen
                          ? 'RUNNING • UNSETTLED'
                          : 'PAID • ${order.paymentMethod.toUpperCase()}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isOpen
                            ? StitchColors.warningText
                            : StitchColors.successText,
                      ),
                    ),
                  ),
                  Text(
                    timeStr,
                    style: const TextStyle(
                        fontSize: 11.5, color: StitchColors.textMuted),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '₹${order.total.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color:
                          isOpen ? StitchColors.warning : StitchColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () => ReceiptPreviewDialog.show(context, order),
                    icon: const Icon(Icons.receipt_long_rounded, size: 15),
                    label: const Text('Receipt / Print'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: StitchColors.textDark,
                      side: const BorderSide(color: StitchColors.outlineVariant),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      textStyle: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              Text(
                'Waiter: ${order.waiterName} • Cashier: ${order.cashierName}',
                style: const TextStyle(
                    fontSize: 11.5, color: StitchColors.textMuted),
              ),
              if (order.customerName.isNotEmpty ||
                  order.customerPhone.isNotEmpty)
                Text(
                  'Guest: ${order.customerName} ${order.customerPhone}'.trim(),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: StitchColors.info,
                  ),
                ),
              if (order.splitSummary.isNotEmpty &&
                  order.splitSummary != 'Full Bill')
                Text(
                  'Split: ${order.splitSummary}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: StitchColors.primary,
                  ),
                ),
            ],
          ),
          if (orderKots.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: orderKots.map((k) {
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: StitchColors.infoBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '${k.id} (${k.status.name.toUpperCase()})',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: StitchColors.info,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: StitchColors.surfaceWhite,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: StitchColors.surfaceMid),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...order.items.map((item) {
                  final name = (item['name'] ?? 'Dish').toString();
                  final qty = (item['quantity'] as num?)?.toInt() ?? 1;
                  final price = (item['price'] as num?)?.toDouble() ?? 0.0;
                  final variant = (item['variant'] ?? '').toString().trim();
                  final note = (item['notes'] ?? '').toString().trim();
                  final rawAddons = item['addons'];
                  final addonsStr = rawAddons is List && rawAddons.isNotEmpty
                      ? rawAddons.join(', ')
                      : '';
                  final extras = [
                    if (variant.isNotEmpty) variant,
                    if (addonsStr.isNotEmpty) '+ $addonsStr',
                    if (note.isNotEmpty) 'Note: $note',
                  ].join(' · ');

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            extras.isEmpty
                                ? '$name x$qty'
                                : '$name x$qty ($extras)',
                            style: const TextStyle(
                              fontSize: 12,
                              color: StitchColors.textDark,
                            ),
                          ),
                        ),
                        Text(
                          '₹${(price * qty).toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: StitchColors.textDark,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(height: 12, color: StitchColors.surfaceMid),
                Text(
                  'Subtotal ₹${order.subtotal.toStringAsFixed(2)}'
                  '${order.discountAmount > 0 ? ' • Discount -₹${order.discountAmount.toStringAsFixed(2)}' : ''}'
                  ' • CGST ₹${order.cgst.toStringAsFixed(2)}'
                  ' • SGST ₹${order.sgst.toStringAsFixed(2)}'
                  '${order.serviceCharge > 0 ? ' • Svc ₹${order.serviceCharge.toStringAsFixed(2)}' : ''}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: StitchColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kvRow(String label, String val, {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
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
            val,
            style: TextStyle(
              fontSize: isBold ? 15 : 13,
              fontWeight: FontWeight.bold,
              color: color ?? const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportKPI extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _ReportKPI({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: StitchColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.grey, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
