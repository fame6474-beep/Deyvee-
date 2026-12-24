import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/models.dart';
import 'download_helper.dart' as dl;

class PdfExportService {
  static Future<Uint8List> generateSettlementPdf(
      DailySettlementSheet sheet) async {
    final pdf = pw.Document();

    final dateStr = DateFormat('dd MMMM yyyy').format(sheet.date);
    final printTimeStr =
        DateFormat('dd-MM-yyyy hh:mm a').format(DateTime.now());

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 12),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'DEYVEE HOTEL RESTAURANT',
                          style: pw.TextStyle(
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          'RESTAURANT DAY-END SETTLEMENT LEDGER',
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.grey800,
                          ),
                        ),
                        pw.Text(
                          'Dine-In, Takeaway & Kitchen Operations',
                          style: const pw.TextStyle(
                            fontSize: 9,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(color: PdfColors.black),
                            borderRadius: pw.BorderRadius.circular(4),
                          ),
                          child: pw.Text(
                            dateStr.toUpperCase(),
                            style: pw.TextStyle(
                              fontSize: 10,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          'Generated: $printTimeStr',
                          style: const pw.TextStyle(
                            fontSize: 8,
                            color: PdfColors.grey600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 14),

              // KPI Summary Boxes
              pw.Row(
                children: [
                  _kpiBox('Opening Balance', sheet.openingBalance),
                  pw.SizedBox(width: 8),
                  _kpiBox('Dine-In Food', sheet.dineInFoodSales),
                  pw.SizedBox(width: 8),
                  _kpiBox('Takeaway Sales', sheet.takeawaySales),
                  pw.SizedBox(width: 8),
                  _kpiBox('Total Revenue', sheet.totalRevenue),
                  pw.SizedBox(width: 8),
                  _kpiBox('Net Closing Cash', sheet.closingBalance,
                      isHighlight: true),
                ],
              ),

              pw.SizedBox(height: 14),

              // Split Section: Collections & Deductions (Left) vs Expenses (Right)
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // Left Side: Collections & Digital Settlements
                  pw.Expanded(
                    flex: 5,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(10),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey400),
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            '1. REVENUE & DIGITAL SETTLEMENT',
                            style: pw.TextStyle(
                              fontSize: 10,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.Divider(thickness: 0.8, color: PdfColors.grey400),
                          _tableRow('Dine-In Food Sales', sheet.dineInFoodSales),
                          _tableRow(
                              'Takeaway / Parcel Sales', sheet.takeawaySales),
                          _tableRow('Beverages, Shakes & Desserts',
                              sheet.beveragesDessertsSales),
                          if (sheet.discountsTotal > 0)
                            _tableRow('Less: Discounts & Coupons',
                                -sheet.discountsTotal),
                          _tableRow('CGST, SGST & Service Charge',
                              sheet.taxAndServiceCollected),
                          pw.Divider(thickness: 0.5, color: PdfColors.grey400),
                          _tableRow('Total Gross Revenue', sheet.totalRevenue,
                              isBold: true),
                          pw.SizedBox(height: 8),
                          pw.Text(
                            'Less: Non-Cash / Digital Payments',
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.red800,
                            ),
                          ),
                          pw.SizedBox(height: 3),
                          _tableRow(
                              'Less: UPI / GPay Received', -sheet.gpayReceived),
                          _tableRow('Less: Card Payment Received',
                              -sheet.cardReceived),
                          if (sheet.complimentaryNC > 0)
                            _tableRow('Less: Complimentary / Staff Meals',
                                -sheet.complimentaryNC),
                          pw.Divider(thickness: 0.8, color: PdfColors.grey600),
                          _tableRow(
                            'Net Physical Cash Collected',
                            sheet.netCashCollected,
                            isBold: true,
                          ),
                        ],
                      ),
                    ),
                  ),

                  pw.SizedBox(width: 12),

                  // Right Side: Cash Expenses Ledger
                  pw.Expanded(
                    flex: 6,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(10),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey400),
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text(
                                '2. DAILY KITCHEN EXPENSES LEDGER',
                                style: pw.TextStyle(
                                  fontSize: 10,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              pw.Text(
                                'Total: Rs. ${sheet.totalExpenses.toStringAsFixed(2)}',
                                style: pw.TextStyle(
                                  fontSize: 9,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.red800,
                                ),
                              ),
                            ],
                          ),
                          pw.Divider(thickness: 0.8, color: PdfColors.grey400),
                          ...sheet.expenses.map((e) {
                            return pw.Padding(
                              padding:
                                  const pw.EdgeInsets.symmetric(vertical: 2.2),
                              child: pw.Row(
                                children: [
                                  pw.SizedBox(
                                    width: 62,
                                    child: pw.Text(
                                      e.voucherNo,
                                      style: const pw.TextStyle(
                                        fontSize: 7.5,
                                        color: PdfColors.grey700,
                                      ),
                                    ),
                                  ),
                                  pw.Expanded(
                                    child: pw.Text(
                                      e.title,
                                      style: const pw.TextStyle(fontSize: 8),
                                    ),
                                  ),
                                  pw.Text(
                                    'Rs. ${e.amount.toStringAsFixed(2)}',
                                    style: pw.TextStyle(
                                      fontSize: 8,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              pw.SizedBox(height: 14),

              // Final Cash Reconciliation Box
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  border: pw.Border.all(color: PdfColors.black, width: 1.2),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'DAILY CASH BALANCE RECONCILIATION',
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.Text(
                          'Opening Cash (Rs. ${sheet.openingBalance.toStringAsFixed(2)}) + Net Cash Collected (Rs. ${sheet.netCashCollected.toStringAsFixed(2)}) - Total Expenses (Rs. ${sheet.totalExpenses.toStringAsFixed(2)})',
                          style: const pw.TextStyle(
                            fontSize: 8.5,
                            color: PdfColors.grey800,
                          ),
                        ),
                      ],
                    ),
                    pw.Text(
                      'Rs. ${sheet.closingBalance.toStringAsFixed(2)}',
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              pw.Spacer(),

              // Signatures
              pw.Container(
                padding: const pw.EdgeInsets.only(top: 14),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    top: pw.BorderSide(color: PdfColors.grey400, width: 0.8),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    _signatureBox('Prepared By (Cashier)'),
                    _signatureBox('Verified By (Accountant)'),
                    _signatureBox('Restaurant Manager / Owner'),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _kpiBox(String title, double amount,
      {bool isHighlight = false}) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(6),
        decoration: pw.BoxDecoration(
          color: isHighlight ? PdfColors.grey200 : PdfColors.white,
          border: pw.Border.all(
            color: isHighlight ? PdfColors.black : PdfColors.grey400,
            width: isHighlight ? 1.2 : 0.8,
          ),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              title,
              maxLines: 1,
              style:
                  const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              'Rs. ${amount.toStringAsFixed(0)}',
              maxLines: 1,
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _tableRow(String label, double amount,
      {bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            '${amount >= 0 ? 'Rs. ' : '-Rs. '}${amount.abs().toStringAsFixed(2)}',
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _signatureBox(String label) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Container(
          width: 140,
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.grey500, width: 0.8),
            ),
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey800),
        ),
      ],
    );
  }

  static Future<void> printOrDownloadPdf(DailySettlementSheet sheet) async {
    final pdfBytes = await generateSettlementPdf(sheet);
    final dateStr = DateFormat('yyyy-MM-dd').format(sheet.date);
    final fileName = 'Deyvee_Hotel_Restaurant_Settlement_$dateStr.pdf';

    if (kIsWeb) {
      dl.downloadBytes(pdfBytes, fileName);
    } else {
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
        name: fileName,
      );
    }
  }

  static Future<Uint8List> generateAnalyticsReportPdf(
      DetailedAnalyticsReport report) async {
    final pdf = pw.Document();
    final printTimeStr =
        DateFormat('dd-MM-yyyy hh:mm a').format(DateTime.now());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(26),
        build: (pw.Context context) => [
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 10),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.black, width: 1.5),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'DEYVEE HOTEL RESTAURANT',
                      style: pw.TextStyle(
                        fontSize: 17,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      'DETAILED SALES & PERFORMANCE ANALYSIS (${report.rangeLabel.toUpperCase()})',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey800,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  'Generated: $printTimeStr',
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              _kpiBox('Gross Revenue', report.grossRevenue, isHighlight: true),
              pw.SizedBox(width: 8),
              _kpiBox('Net Sales', report.netSales),
              pw.SizedBox(width: 8),
              _kpiBox('Total GST', report.cgstTotal + report.sgstTotal),
              pw.SizedBox(width: 8),
              _kpiBox('Avg Order Value', report.averageOrderValue),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'PAYMENT MODE & CHANNEL BREAKDOWN',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          pw.Divider(thickness: 0.6, color: PdfColors.grey400),
          _tableRow('UPI Collected', report.upiTotal),
          _tableRow('Cash Collected', report.cashTotal),
          _tableRow('Card Collected', report.cardTotal),
          _tableRow('Split Bills Total', report.splitTotal),
          _tableRow('Dine-In Revenue', report.dineInRevenue),
          _tableRow('Takeaway / Parcel Revenue', report.takeawayRevenue),
          _tableRow('Veg Items Revenue', report.vegRevenue),
          _tableRow('Non-Veg Items Revenue', report.nonVegRevenue),
          pw.SizedBox(height: 14),
          pw.Text(
            'CATEGORY PERFORMANCE',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          pw.Divider(thickness: 0.6, color: PdfColors.grey400),
          if (report.categoryBreakdown.isEmpty)
            pw.Text('No settled sales in this range.',
                style: const pw.TextStyle(fontSize: 9))
          else
            ...report.categoryBreakdown.map(
              (c) => _tableRow(
                '${c.category} (${c.unitsSold} sold, ${c.sharePercent.toStringAsFixed(1)}%)',
                c.revenue,
              ),
            ),
          pw.SizedBox(height: 14),
          pw.Text(
            'TOP SELLING DISHES',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          pw.Divider(thickness: 0.6, color: PdfColors.grey400),
          if (report.topDishes.isEmpty)
            pw.Text('No dishes sold in this range.',
                style: const pw.TextStyle(fontSize: 9))
          else
            ...report.topDishes.take(15).map(
                  (d) => _tableRow(
                    '${d.name} [${d.isVeg ? "Veg" : "Non-Veg"}] x${d.unitsSold}',
                    d.revenue,
                  ),
                ),
          pw.SizedBox(height: 14),
          pw.Text(
            'DETAILED TABLE-WISE SALES SPLIT',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          pw.Divider(thickness: 0.6, color: PdfColors.grey400),
          if (report.tablePerformance
              .where((t) => t.orderCount > 0 || t.hasOpenOrder)
              .isEmpty)
            pw.Text('No table sales or open bills in this range.',
                style: const pw.TextStyle(fontSize: 9))
          else
            ...report.tablePerformance
                .where((t) => t.orderCount > 0 || t.hasOpenOrder)
                .map(
                  (t) => pw.Container(
                    margin: const pw.EdgeInsets.only(bottom: 8),
                    padding: const pw.EdgeInsets.all(7),
                    decoration: pw.BoxDecoration(
                      border:
                          pw.Border.all(color: PdfColors.grey400, width: 0.6),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _tableRow(
                          '${t.tableNumber} (${t.orderCount} settled${t.hasOpenOrder ? ", Running Rs. ${t.openAmount.toStringAsFixed(0)}" : ""})',
                          t.totalRevenue,
                          isBold: true,
                        ),
                        pw.Text(
                          'Net: Rs. ${t.netSales.toStringAsFixed(0)} | Disc: Rs. ${t.discountsTotal.toStringAsFixed(0)} | Tax+Svc: Rs. ${(t.totalTax + t.serviceChargeTotal).toStringAsFixed(0)} | Items: ${t.totalItemsSold}',
                          style: const pw.TextStyle(
                            fontSize: 7.8,
                            color: PdfColors.grey800,
                          ),
                        ),
                        pw.Text(
                          'Payments -> UPI: Rs. ${t.upiTotal.toStringAsFixed(0)} | Cash: Rs. ${t.cashTotal.toStringAsFixed(0)} | Card: Rs. ${t.cardTotal.toStringAsFixed(0)} | Split: Rs. ${t.splitTotal.toStringAsFixed(0)}',
                          style: const pw.TextStyle(
                            fontSize: 7.8,
                            color: PdfColors.grey700,
                          ),
                        ),
                        if (t.dishes.isNotEmpty)
                          pw.Text(
                            'Dishes: ${t.dishes.take(8).map((d) => "${d.name} x${d.unitsSold} (Rs. ${d.revenue.toStringAsFixed(0)})").join(", ")}',
                            style: const pw.TextStyle(
                              fontSize: 7.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<void> printOrDownloadAnalyticsPdf(
      DetailedAnalyticsReport report) async {
    final pdfBytes = await generateAnalyticsReportPdf(report);
    final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final safeRange = report.rangeLabel.replaceAll(' ', '_');
    final fileName = 'Deyvee_Sales_Report_${safeRange}_$dateStr.pdf';

    if (kIsWeb) {
      dl.downloadBytes(pdfBytes, fileName);
    } else {
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
        name: fileName,
      );
    }
  }

  /// Generates a formatted 80mm thermal customer bill/receipt PDF for a single [BillOrder].
  static Future<Uint8List> generateReceiptPdf(
    BillOrder order, {
    RestaurantSettings settings = const RestaurantSettings(),
    String? upiUri,
  }) async {
    final pdf = pw.Document();
    final dateStr = DateFormat('dd-MM-yyyy hh:mm a').format(order.createdAt);

    final pageFormat = PdfPageFormat(
      80 * PdfPageFormat.mm,
      double.infinity,
      marginAll: 5 * PdfPageFormat.mm,
    );

    pdf.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Center(
                child: pw.Text(
                  settings.restaurantName,
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Center(
                child: pw.Text(
                  settings.tagline,
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              if (settings.address.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    settings.address,
                    style: const pw.TextStyle(fontSize: 7.5),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (settings.gstin.isNotEmpty || settings.phone.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    '${settings.gstin.isNotEmpty ? "GSTIN: ${settings.gstin}" : ""}${settings.gstin.isNotEmpty && settings.phone.isNotEmpty ? " | " : ""}${settings.phone.isNotEmpty ? "Ph: ${settings.phone}" : ""}',
                    style: const pw.TextStyle(fontSize: 7.5),
                  ),
                ),
              pw.SizedBox(height: 4),
              pw.Divider(thickness: 0.8, borderStyle: pw.BorderStyle.dashed),
              pw.Center(
                child: pw.Text(
                  'TAX INVOICE / CUSTOMER RECEIPT',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Divider(thickness: 0.8, borderStyle: pw.BorderStyle.dashed),
              _receiptMeta('Bill No:', order.id),
              _receiptMeta('Table / Order:', order.tableNumber),
              _receiptMeta('Date:', dateStr),
              _receiptMeta('Cashier:', order.cashierName),
              if (order.customerName.isNotEmpty ||
                  order.customerPhone.isNotEmpty)
                _receiptMeta(
                  'Guest:',
                  '${order.customerName} ${order.customerPhone}'.trim(),
                ),
              pw.SizedBox(height: 4),
              pw.Divider(thickness: 0.8, borderStyle: pw.BorderStyle.dashed),
              pw.Row(
                children: [
                  pw.Expanded(
                    flex: 5,
                    child: pw.Text('Item',
                        style: pw.TextStyle(
                            fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                  ),
                  pw.SizedBox(
                    width: 22,
                    child: pw.Text('Qty',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                            fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                  ),
                  pw.SizedBox(
                    width: 34,
                    child: pw.Text('Rate',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                            fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                  ),
                  pw.SizedBox(
                    width: 40,
                    child: pw.Text('Amt',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                            fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                  ),
                ],
              ),
              pw.Divider(thickness: 0.5),
              ...order.items.map((item) {
                final name = item['name']?.toString() ?? 'Item';
                final qty = (item['quantity'] as num?)?.toInt() ?? 1;
                final price = (item['price'] as num?)?.toDouble() ?? 0.0;
                final amt = price * qty;
                return pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        flex: 5,
                        child: pw.Text(name,
                            style: const pw.TextStyle(fontSize: 7.5)),
                      ),
                      pw.SizedBox(
                        width: 22,
                        child: pw.Text('$qty',
                            textAlign: pw.TextAlign.center,
                            style: const pw.TextStyle(fontSize: 7.5)),
                      ),
                      pw.SizedBox(
                        width: 34,
                        child: pw.Text(price.toStringAsFixed(0),
                            textAlign: pw.TextAlign.right,
                            style: const pw.TextStyle(fontSize: 7.5)),
                      ),
                      pw.SizedBox(
                        width: 40,
                        child: pw.Text(amt.toStringAsFixed(2),
                            textAlign: pw.TextAlign.right,
                            style: const pw.TextStyle(fontSize: 7.5)),
                      ),
                    ],
                  ),
                );
              }),
              pw.Divider(thickness: 0.8, borderStyle: pw.BorderStyle.dashed),
              _receiptTotalRow('Subtotal', order.subtotal),
              if (order.discountAmount > 0)
                _receiptTotalRow(
                  order.discountLabel.isNotEmpty
                      ? 'Discount (${order.discountLabel})'
                      : 'Discount',
                  -order.discountAmount,
                ),
              _receiptTotalRow('CGST (2.5%)', order.cgst),
              _receiptTotalRow('SGST (2.5%)', order.sgst),
              if (order.serviceCharge > 0)
                _receiptTotalRow('Service Charge (5%)', order.serviceCharge),
              pw.Divider(thickness: 0.8),
              _receiptTotalRow('GRAND TOTAL', order.total, isGrand: true),
              pw.Divider(thickness: 0.8, borderStyle: pw.BorderStyle.dashed),
              _receiptMeta('Payment:', order.paymentMethod),
              if (order.splitSummary.isNotEmpty &&
                  order.splitSummary != 'Full Bill')
                _receiptMeta('Split:', order.splitSummary),
              if (order.loyaltyPointsEarned > 0 ||
                  order.loyaltyPointsRedeemed > 0)
                _receiptMeta(
                  'Loyalty:',
                  '+${order.loyaltyPointsEarned} earned${order.loyaltyPointsRedeemed > 0 ? ", -${order.loyaltyPointsRedeemed} redeemed" : ""}',
                ),
              if (upiUri != null && upiUri.isNotEmpty && order.total > 0) ...[
                pw.SizedBox(height: 6),
                pw.Center(
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: upiUri,
                    width: 68,
                    height: 68,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Center(
                  child: pw.Text(
                    'Scan UPI QR (${settings.upiId})',
                    style: const pw.TextStyle(fontSize: 7),
                  ),
                ),
              ],
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Text(
                  'Thank you for dining at ${settings.restaurantName}!',
                  style: pw.TextStyle(
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _receiptMeta(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
              style:
                  const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
          pw.Text(value,
              style:
                  pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }

  static pw.Widget _receiptTotalRow(String label, double amount,
      {bool isGrand = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: isGrand ? 10 : 8,
              fontWeight: isGrand ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            amount < 0
                ? '-Rs. ${amount.abs().toStringAsFixed(2)}'
                : 'Rs. ${amount.toStringAsFixed(2)}',
            style: pw.TextStyle(
              fontSize: isGrand ? 10 : 8,
              fontWeight: isGrand ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  /// Downloads / saves the customer receipt as a PDF file.
  static Future<void> downloadReceiptPdf(
    BillOrder order, {
    RestaurantSettings settings = const RestaurantSettings(),
    String? upiUri,
  }) async {
    final pdfBytes = await generateReceiptPdf(
      order,
      settings: settings,
      upiUri: upiUri,
    );
    final safeTable =
        order.tableNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final fileName = 'Deyvee_Receipt_${order.id}_$safeTable.pdf';

    if (kIsWeb) {
      dl.downloadBytes(pdfBytes, fileName);
    } else {
      await Printing.sharePdf(bytes: pdfBytes, filename: fileName);
    }
  }

  /// Opens the print dialog directly (thermal HTML frame on Web, native OS print on mobile/desktop).
  static Future<void> printReceipt(
    BillOrder order, {
    RestaurantSettings settings = const RestaurantSettings(),
    String? upiUri,
  }) async {
    if (kIsWeb) {
      dl.printReceiptHtml(buildThermalHtml(order, settings: settings));
    } else {
      final pdfBytes = await generateReceiptPdf(
        order,
        settings: settings,
        upiUri: upiUri,
      );
      final fileName = 'Deyvee_Receipt_${order.id}.pdf';
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdfBytes,
        name: fileName,
      );
    }
  }

  /// Generates an 80mm thermal Kitchen Order Ticket (KOT) PDF.
  static Future<Uint8List> generateKotPdf(KOTTicket kot) async {
    final pdf = pw.Document();
    final timeStr = DateFormat('dd-MM-yyyy hh:mm a').format(kot.createdAt);

    final pageFormat = PdfPageFormat(
      80 * PdfPageFormat.mm,
      double.infinity,
      marginAll: 5 * PdfPageFormat.mm,
    );

    pdf.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Center(
              child: pw.Text(
                'KITCHEN ORDER TICKET (KOT)',
                style:
                    pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Divider(thickness: 0.8, borderStyle: pw.BorderStyle.dashed),
            _receiptMeta('KOT No:', kot.id),
            _receiptMeta('Table:', kot.tableNumber),
            _receiptMeta('Source:', kot.orderSource),
            _receiptMeta('Waiter:', kot.waiterName),
            _receiptMeta('Time:', timeStr),
            pw.Divider(thickness: 0.8, borderStyle: pw.BorderStyle.dashed),
            ...kot.items.map(
              (i) => pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            i.name,
                            style: pw.TextStyle(
                                fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                          ),
                        ),
                        pw.Text(
                          i.unitNote.isNotEmpty
                              ? i.unitNote
                              : 'x${i.quantity}',
                          style: pw.TextStyle(
                              fontSize: 9, fontWeight: pw.FontWeight.bold),
                        ),
                      ],
                    ),
                    if (i.cookingNote.trim().isNotEmpty)
                      pw.Text(
                        '  NOTE: ${i.cookingNote}',
                        style: const pw.TextStyle(fontSize: 7.5),
                      ),
                  ],
                ),
              ),
            ),
            pw.Divider(thickness: 0.8, borderStyle: pw.BorderStyle.dashed),
          ],
        ),
      ),
    );
    return pdf.save();
  }

  static Future<void> printKOT(KOTTicket kot) async {
    if (kIsWeb) {
      dl.printReceiptHtml(buildThermalKotHtml(kot));
    } else {
      final bytes = await generateKotPdf(kot);
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'Deyvee_${kot.id}.pdf',
      );
    }
  }

  static Future<Uint8List> generateTableQrPosterPdf({
    required String tableNumber,
    required String qrData,
    required RestaurantSettings settings,
  }) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Center(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(24),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.black, width: 2),
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(
                  settings.restaurantName,
                  style: pw.TextStyle(
                      fontSize: 20, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  settings.tagline,
                  style: const pw.TextStyle(
                      fontSize: 10, color: PdfColors.grey700),
                ),
                pw.SizedBox(height: 16),
                pw.Text(
                  'SCAN FOR DIGITAL MENU & SELF-ORDER',
                  style: pw.TextStyle(
                      fontSize: 12, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 16),
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: qrData,
                  width: 190,
                  height: 190,
                ),
                pw.SizedBox(height: 16),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 18, vertical: 8),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey200,
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Text(
                    tableNumber.toUpperCase(),
                    style: pw.TextStyle(
                        fontSize: 16, fontWeight: pw.FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return pdf.save();
  }

  static Future<void> printOrDownloadTableQrPoster({
    required String tableNumber,
    required String qrData,
    required RestaurantSettings settings,
  }) async {
    final bytes = await generateTableQrPosterPdf(
      tableNumber: tableNumber,
      qrData: qrData,
      settings: settings,
    );
    final safeTable = tableNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final fileName = 'Deyvee_QR_Poster_$safeTable.pdf';
    if (kIsWeb) {
      dl.downloadBytes(bytes, fileName);
    } else {
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    }
  }

  static String _escapeHtml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static String buildThermalHtml(
    BillOrder order, {
    RestaurantSettings settings = const RestaurantSettings(),
  }) {
    final dateStr = DateFormat('dd-MM-yyyy hh:mm a').format(order.createdAt);
    final rows = order.items.map((item) {
      final name = _escapeHtml(item['name']?.toString() ?? 'Item');
      final qty = (item['quantity'] as num?)?.toInt() ?? 1;
      final price = (item['price'] as num?)?.toDouble() ?? 0.0;
      final amt = price * qty;
      return '''
        <tr>
          <td style="text-align:left;padding:3px 2px 3px 0;word-break:break-word;">$name</td>
          <td style="text-align:center;padding:3px 2px;white-space:nowrap;">$qty</td>
          <td style="text-align:right;padding:3px 2px;white-space:nowrap;">${price.toStringAsFixed(0)}</td>
          <td style="text-align:right;padding:3px 0 3px 2px;white-space:nowrap;font-weight:700;">${amt.toStringAsFixed(2)}</td>
        </tr>
      ''';
    }).join();

    final gstPhone = [
      if (settings.gstin.isNotEmpty) 'GSTIN: ${_escapeHtml(settings.gstin)}',
      if (settings.phone.isNotEmpty) 'Ph: ${_escapeHtml(settings.phone)}',
    ].join(' | ');

    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8" />
<title>Receipt ${order.id}</title>
<style id="dynamic-page-size">
  @page { size: 80mm 145mm; margin: 2mm 4mm; }
</style>
<style>
  * { box-sizing: border-box; }
  html, body {
    margin: 0;
    padding: 0;
    background: #fff;
    color: #000;
    font-family: Arial, 'Segoe UI', Helvetica, sans-serif;
    -webkit-print-color-adjust: exact;
    print-color-adjust: exact;
  }
  #receipt-sheet {
    width: 72mm;
    margin: 0 auto;
    padding: 1mm 0 3mm 0;
    font-size: 11.5px;
    line-height: 1.32;
  }
  .center { text-align: center; }
  .bold { font-weight: 700; }
  .dashed { border-top: 1px dashed #000; margin: 5px 0; }
  .meta { display: flex; justify-content: space-between; gap: 6px; font-size: 11px; margin: 1.5px 0; }
  table { width: 100%; border-collapse: collapse; font-size: 11px; }
  th { border-bottom: 1px solid #000; padding: 2px 0 3px 0; font-weight: 700; }
</style>
</head>
<body>
<div id="receipt-sheet">
  <div class="center bold" style="font-size:14px;">${_escapeHtml(settings.restaurantName)}</div>
  <div class="center bold" style="font-size:11px;">${_escapeHtml(settings.tagline)}</div>
  ${settings.address.isNotEmpty ? '<div class="center" style="font-size:10px;">${_escapeHtml(settings.address)}</div>' : ''}
  ${gstPhone.isNotEmpty ? '<div class="center" style="font-size:10px;">$gstPhone</div>' : ''}
  <div class="dashed"></div>
  <div class="center bold" style="font-size:11.5px;">TAX INVOICE / RECEIPT</div>
  <div class="dashed"></div>
  <div class="meta"><span>Bill No:</span><span class="bold">${_escapeHtml(order.id)}</span></div>
  <div class="meta"><span>Table / Order:</span><span class="bold">${_escapeHtml(order.tableNumber)}</span></div>
  <div class="meta"><span>Date:</span><span>$dateStr</span></div>
  <div class="meta"><span>Cashier:</span><span>${_escapeHtml(order.cashierName)}</span></div>
  ${order.customerName.isNotEmpty || order.customerPhone.isNotEmpty ? '<div class="meta"><span>Guest:</span><span>${_escapeHtml('${order.customerName} ${order.customerPhone}'.trim())}</span></div>' : ''}
  <div class="dashed"></div>
  <table>
    <thead>
      <tr>
        <th style="text-align:left;width:48%;">Item</th>
        <th style="text-align:center;width:12%;">Qty</th>
        <th style="text-align:right;width:18%;">Rate</th>
        <th style="text-align:right;width:22%;">Amt</th>
      </tr>
    </thead>
    <tbody>$rows</tbody>
  </table>
  <div class="dashed"></div>
  <div class="meta"><span>Subtotal</span><span>&#8377;${order.subtotal.toStringAsFixed(2)}</span></div>
  ${order.discountAmount > 0 ? '<div class="meta"><span>Discount${order.discountLabel.isNotEmpty ? ' (${_escapeHtml(order.discountLabel)})' : ''}</span><span>-&#8377;${order.discountAmount.toStringAsFixed(2)}</span></div>' : ''}
  <div class="meta"><span>CGST (2.5%)</span><span>&#8377;${order.cgst.toStringAsFixed(2)}</span></div>
  <div class="meta"><span>SGST (2.5%)</span><span>&#8377;${order.sgst.toStringAsFixed(2)}</span></div>
  ${order.serviceCharge > 0 ? '<div class="meta"><span>Service Charge (5%)</span><span>&#8377;${order.serviceCharge.toStringAsFixed(2)}</span></div>' : ''}
  <div class="dashed"></div>
  <div class="meta bold" style="font-size:14px;"><span>GRAND TOTAL</span><span>&#8377;${order.total.toStringAsFixed(2)}</span></div>
  <div class="dashed"></div>
  <div class="meta"><span>Payment:</span><span class="bold">${_escapeHtml(order.paymentMethod)}</span></div>
  ${order.splitSummary.isNotEmpty && order.splitSummary != 'Full Bill' ? '<div class="meta"><span>Split:</span><span>${_escapeHtml(order.splitSummary)}</span></div>' : ''}
  <div style="margin-top:8px;" class="center bold">Thank you for dining at ${_escapeHtml(settings.restaurantName)}!</div>
</div>
</body>
</html>
''';
  }

  static String buildThermalKotHtml(KOTTicket kot) {
    final timeStr = DateFormat('dd-MM-yyyy hh:mm a').format(kot.createdAt);
    final rows = kot.items.map((i) {
      final qtyText = i.unitNote.isNotEmpty ? i.unitNote : 'x${i.quantity}';
      final noteHtml = i.cookingNote.trim().isNotEmpty
          ? '<div style="font-size:10.5px;margin-top:1px;">NOTE: ${_escapeHtml(i.cookingNote)}</div>'
          : '';
      return '''
        <div style="padding:3px 0;border-bottom:1px dotted #ccc;">
          <div class="meta bold" style="font-size:12px;">
            <span style="word-break:break-word;">${_escapeHtml(i.name)}</span>
            <span style="white-space:nowrap;">${_escapeHtml(qtyText)}</span>
          </div>
          $noteHtml
        </div>
      ''';
    }).join();

    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8" />
<title>KOT ${kot.id}</title>
<style id="dynamic-page-size">
  @page { size: 80mm 115mm; margin: 2mm 4mm; }
</style>
<style>
  * { box-sizing: border-box; }
  html, body {
    margin: 0;
    padding: 0;
    background: #fff;
    color: #000;
    font-family: Arial, 'Segoe UI', Helvetica, sans-serif;
    -webkit-print-color-adjust: exact;
    print-color-adjust: exact;
  }
  #receipt-sheet {
    width: 72mm;
    margin: 0 auto;
    padding: 1mm 0 3mm 0;
    font-size: 11.5px;
    line-height: 1.32;
  }
  .center { text-align: center; }
  .bold { font-weight: 700; }
  .dashed { border-top: 1px dashed #000; margin: 5px 0; }
  .meta { display: flex; justify-content: space-between; gap: 6px; font-size: 11px; margin: 1.5px 0; }
</style>
</head>
<body>
<div id="receipt-sheet">
  <div class="center bold" style="font-size:13.5px;">KITCHEN ORDER TICKET (KOT)</div>
  <div class="dashed"></div>
  <div class="meta"><span>KOT No:</span><span class="bold">${_escapeHtml(kot.id)}</span></div>
  <div class="meta"><span>Table:</span><span class="bold">${_escapeHtml(kot.tableNumber)}</span></div>
  <div class="meta"><span>Source:</span><span>${_escapeHtml(kot.orderSource)}</span></div>
  <div class="meta"><span>Waiter:</span><span>${_escapeHtml(kot.waiterName)}</span></div>
  <div class="meta"><span>Time:</span><span>$timeStr</span></div>
  <div class="dashed"></div>
  $rows
</div>
</body>
</html>
''';
  }
}
