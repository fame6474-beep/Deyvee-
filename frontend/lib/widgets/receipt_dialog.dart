import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../services/pdf_export_service.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';
import 'qr_code_box.dart';

class ReceiptPreviewDialog extends StatelessWidget {
  final BillOrder order;

  const ReceiptPreviewDialog({super.key, required this.order});

  static Future<void> show(BuildContext context, BillOrder order) {
    return showDialog(
      context: context,
      builder: (_) => ReceiptPreviewDialog(order: order),
    );
  }

  String _buildWhatsAppSummary(RestaurantSettings settings) {
    final buf = StringBuffer()
      ..writeln('*${settings.restaurantName}*')
      ..writeln('Bill: ${order.id} • ${order.tableNumber}')
      ..writeln(
          'Date: ${DateFormat('dd-MM-yyyy hh:mm a').format(order.createdAt)}');
    if (order.customerName.isNotEmpty || order.customerPhone.isNotEmpty) {
      buf.writeln('Guest: ${order.customerName} ${order.customerPhone}');
    }
    buf.writeln('-------------------');
    for (final item in order.items) {
      final qty = (item['quantity'] as num?)?.toInt() ?? 1;
      final price = (item['price'] as num?)?.toDouble() ?? 0.0;
      buf.writeln(
          '${item['name']} x$qty = ₹${(qty * price).toStringAsFixed(0)}');
    }
    buf.writeln('-------------------');
    if (order.discountAmount > 0) {
      buf.writeln('Discount: -₹${order.discountAmount.toStringAsFixed(2)}');
    }
    buf.writeln('GST (5%): ₹${(order.cgst + order.sgst).toStringAsFixed(2)}');
    buf.writeln('*Grand Total: ₹${order.total.toStringAsFixed(2)}*');
    buf.writeln('Payment: ${order.paymentMethod}');
    if (order.loyaltyPointsEarned > 0) {
      buf.writeln('Loyalty Earned: +${order.loyaltyPointsEarned} pts');
    }
    buf.writeln('Thank you for dining with us!');
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final settings = store.settings;
    final upiUri = store.buildUpiPaymentUri(order.total);
    final showUpiQr = order.isOpen;
    final dateStr = DateFormat('dd-MM-yyyy hh:mm a').format(order.createdAt);

    return Dialog(
      backgroundColor: StitchColors.surfaceWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: StitchColors.outlineVariant, width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.receipt_long,
                          color: StitchColors.primary),
                      const SizedBox(width: 8),
                      Text(
                        'Receipt · ${order.id}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Close Receipt',
                    icon: const Icon(Icons.close, color: StitchColors.textMuted),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Authentic Paper Thermal Receipt Preview
              Flexible(
                child: SingleChildScrollView(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black45,
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: DefaultTextStyle(
                      style: const TextStyle(
                        color: Colors.black87,
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            settings.restaurantName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          Text(
                            settings.tagline,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          if (settings.address.isNotEmpty)
                            Text(
                              settings.address,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 9.5, color: Colors.black54),
                            ),
                          if (settings.gstin.isNotEmpty ||
                              settings.phone.isNotEmpty)
                            Text(
                              '${settings.gstin.isNotEmpty ? "GSTIN: ${settings.gstin}" : ""}${settings.gstin.isNotEmpty && settings.phone.isNotEmpty ? " • " : ""}${settings.phone.isNotEmpty ? "Ph: ${settings.phone}" : ""}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 9.5, color: Colors.black54),
                            ),
                          const _DashedDivider(),
                          const Text(
                            'TAX INVOICE / CUSTOMER RECEIPT',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          const _DashedDivider(),
                          _metaRow('Bill No:', order.id, boldValue: true),
                          _metaRow('Table / Order:', order.tableNumber,
                              boldValue: true),
                          _metaRow('Date:', dateStr),
                          _metaRow('Cashier:', order.cashierName),
                          if (order.customerName.isNotEmpty ||
                              order.customerPhone.isNotEmpty)
                            _metaRow(
                              'Guest:',
                              '${order.customerName} ${order.customerPhone}'.trim(),
                            ),
                          const _DashedDivider(),
                          const Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: Text('Item',
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              SizedBox(
                                width: 32,
                                child: Text('Qty',
                                    textAlign: TextAlign.center,
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              SizedBox(
                                width: 48,
                                child: Text('Rate',
                                    textAlign: TextAlign.right,
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              SizedBox(
                                width: 62,
                                child: Text('Amt',
                                    textAlign: TextAlign.right,
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                          const Divider(color: Colors.black38, height: 8),
                          ...order.items.map((item) {
                            final name = item['name']?.toString() ?? 'Item';
                            final qty =
                                (item['quantity'] as num?)?.toInt() ?? 1;
                            final price =
                                (item['price'] as num?)?.toDouble() ?? 0.0;
                            final amt = price * qty;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 5, child: Text(name)),
                                  SizedBox(
                                    width: 32,
                                    child: Text('$qty',
                                        textAlign: TextAlign.center),
                                  ),
                                  SizedBox(
                                    width: 48,
                                    child: Text(price.toStringAsFixed(0),
                                        textAlign: TextAlign.right),
                                  ),
                                  SizedBox(
                                    width: 62,
                                    child: Text(amt.toStringAsFixed(2),
                                        textAlign: TextAlign.right),
                                  ),
                                ],
                              ),
                            );
                          }),
                          const _DashedDivider(),
                          _amountRow('Subtotal', order.subtotal),
                          if (order.discountAmount > 0)
                            _amountRow(
                              order.discountLabel.isNotEmpty
                                  ? 'Discount (${order.discountLabel})'
                                  : 'Discount',
                              -order.discountAmount,
                            ),
                          _amountRow('CGST (2.5%)', order.cgst),
                          _amountRow('SGST (2.5%)', order.sgst),
                          if (order.serviceCharge > 0)
                            _amountRow(
                                'Service Charge (5%)', order.serviceCharge),
                          const Divider(color: Colors.black54, height: 10),
                          _amountRow('GRAND TOTAL', order.total, isGrand: true),
                          const _DashedDivider(),
                          _metaRow('Payment:',
                              order.isOpen ? 'Pending (${order.paymentMethod})' : 'PAID · ${order.paymentMethod}',
                              boldValue: true),
                          if (order.splitSummary.isNotEmpty &&
                              order.splitSummary != 'Full Bill')
                            _metaRow('Split:', order.splitSummary),
                          if (order.loyaltyPointsEarned > 0 ||
                              order.loyaltyPointsRedeemed > 0)
                            _metaRow(
                              'Loyalty Pts:',
                              'Earned +${order.loyaltyPointsEarned}${order.loyaltyPointsRedeemed > 0 ? " • Redeemed -${order.loyaltyPointsRedeemed}" : ""}',
                            ),
                          if (showUpiQr && order.total > 0) ...[
                            const SizedBox(height: 10),
                            Center(
                              child: Column(
                                children: [
                                  QrCodeBox(data: upiUri, size: 104, padding: const EdgeInsets.all(6)),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Scan to Pay via UPI (${settings.upiId})',
                                    style: const TextStyle(
                                        fontSize: 9.5, color: Colors.black54),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          const Text(
                            'Thank you for dining at Deyvee Hotel!',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Action Buttons: WhatsApp + Print + Save PDF
              Row(
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: StitchColors.success,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: _buildWhatsAppSummary(settings)),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                                'WhatsApp bill summary copied to clipboard!'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.share, size: 16),
                    label: const Text('WhatsApp'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () async {
                        await PdfExportService.printReceipt(
                          order,
                          settings: settings,
                          upiUri: showUpiQr ? upiUri : null,
                        );
                      },
                      icon: const Icon(Icons.print, size: 17),
                      label: const Text('Print'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () async {
                        try {
                          await PdfExportService.downloadReceiptPdf(
                            order,
                            settings: settings,
                            upiUri: showUpiQr ? upiUri : null,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text(
                                    'Saved PDF Receipt for ${order.id}!'),
                                backgroundColor: StitchColors.success,
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text('PDF save failed: $e'),
                                backgroundColor: StitchColors.primary,
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.download, size: 17),
                      label: const Text('Save PDF'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaRow(String label, String value, {bool boldValue = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.black54)),
          Text(
            value,
            style: TextStyle(
              fontWeight: boldValue ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _amountRow(String label, double amount, {bool isGrand = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: isGrand ? 15 : 12,
              fontWeight: isGrand ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            amount < 0
                ? '-₹${amount.abs().toStringAsFixed(2)}'
                : '₹${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: isGrand ? 15 : 12,
              fontWeight: isGrand ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedDivider extends StatelessWidget {
  const _DashedDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dashCount = (constraints.maxWidth / 7).floor();
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              dashCount,
              (_) => const SizedBox(
                width: 4,
                height: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Colors.black38),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Shareable Digital eBill dialog (WhatsApp / Copy Receipt without paper printing).
class DigitalEBillDialog extends StatelessWidget {
  final BillOrder order;

  const DigitalEBillDialog({super.key, required this.order});

  static Future<void> show(BuildContext context, BillOrder order) {
    return showDialog(
      context: context,
      builder: (_) => DigitalEBillDialog(order: order),
    );
  }

  String _buildEBillText(RestaurantSettings settings) {
    final buf = StringBuffer()
      ..writeln('*${settings.restaurantName} — Digital eBill*')
      ..writeln('Bill: ${order.id} • ${order.tableNumber} (${order.orderType})')
      ..writeln('Date: ${DateFormat('dd MMM yyyy, hh:mm a').format(order.createdAt)}');
    if (order.customerName.isNotEmpty || order.customerPhone.isNotEmpty) {
      buf.writeln('Guest: ${order.customerName} ${order.customerPhone}'.trim());
    }
    buf.writeln('--------------------------');
    for (final item in order.items) {
      final qty = (item['quantity'] as num?)?.toInt() ?? 1;
      final price = (item['price'] as num?)?.toDouble() ?? 0.0;
      buf.writeln('${item['name']} x$qty = ₹${(qty * price).toStringAsFixed(0)}');
    }
    buf.writeln('--------------------------');
    if (order.discountAmount > 0) {
      buf.writeln(
          'Discount (${order.discountLabel}): -₹${order.discountAmount.toStringAsFixed(2)}');
    }
    buf.writeln('GST (5%): ₹${(order.cgst + order.sgst).toStringAsFixed(2)}');
    if (order.serviceCharge > 0) {
      buf.writeln('Service Charge: ₹${order.serviceCharge.toStringAsFixed(2)}');
    }
    buf.writeln('*Total Payable: ₹${order.total.toStringAsFixed(2)}*');
    buf.writeln('Status: ${order.isDue ? "DUE (Pay Later)" : order.paymentMethod}');
    buf.writeln('Thank you for dining with us!');
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final settings = store.settings;
    final ebillText = _buildEBillText(settings);

    return Dialog(
      backgroundColor: StitchColors.surfaceWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: StitchColors.outlineVariant, width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.receipt_outlined, color: StitchColors.primary),
                      SizedBox(width: 8),
                      Text(
                        'Digital eBill Ready',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: StitchColors.successBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: StitchColors.success),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${order.id} · ${order.tableNumber}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: StitchColors.successText,
                          ),
                        ),
                        Text(
                          '${order.orderType} · ${order.paxCount} Pax · ${order.paymentMethod}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: StitchColors.successText,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '₹${order.total.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: StitchColors.successText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: StitchColors.surfaceLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: StitchColors.outlineVariant),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      ebillText,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: StitchColors.textDark,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: ebillText));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Digital eBill copied to clipboard!')),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 17),
                      label: const Text('Copy eBill'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: StitchColors.success,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: ebillText));
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(order.customerPhone.isNotEmpty
                                ? 'WhatsApp eBill copied for ${order.customerPhone}!'
                                : 'WhatsApp eBill message copied!'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.share, size: 17),
                      label: const Text('Share WhatsApp'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
